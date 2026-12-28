import Foundation

/// Runs your app's own API code inside a Siri tool: keeps to Siri's time budget,
/// turns failures into sentences Siri can say, and records what happened for evaluations.
public struct SiriTool: Sendable {
    public let appName: String
    public let timeout: Duration
    public let replies: ToolReplies
    let outcomes: ToolOutcomeLog
    let classify: @Sendable (any Error) -> ToolFailure?
    let onCall: (@Sendable (ToolCall) -> Void)?

    /// `classify` maps your own errors (for example "server down") to a `ToolFailure`; return `nil` to use the defaults.
    ///
    /// `onCall` is given every call when it ends, once per call: after the call's outcome is in the log and
    /// before `run` or `answer` returns. The tool waits for it, and Siri waits for the tool, so it must return
    /// at once: hand slow work, such as sending the call to your server, to a `Task`. It can run on any thread.
    public init(
        appName: String,
        timeout: Duration = .seconds(10),
        replies: ToolReplies = .default,
        outcomes: ToolOutcomeLog = .standard,
        classify: @escaping @Sendable (any Error) -> ToolFailure? = { _ in nil },
        onCall: (@Sendable (ToolCall) -> Void)? = nil
    ) {
        self.appName = appName
        self.timeout = timeout
        self.replies = replies
        self.outcomes = outcomes
        self.classify = classify
        self.onCall = onCall
    }

    // This is 0.4's initialiser. It stays a declaration of its own, although the one above takes every call
    // this one does: in the Swift 5 language mode a trailing closure goes to the last parameter that can take
    // it, so with the one above alone `SiriTool(appName: "x") { error in … }` makes its closure `onCall`
    // whenever the closure's body also reads as one. Swift picks this one for that call, as the one with fewer
    // parameters, and here the closure can only be `classify`.
    /// A tool that tells no one of its calls. `classify` is as in
    /// `init(appName:timeout:replies:outcomes:classify:onCall:)`.
    public init(
        appName: String,
        timeout: Duration = .seconds(10),
        replies: ToolReplies = .default,
        outcomes: ToolOutcomeLog = .standard,
        classify: @escaping @Sendable (any Error) -> ToolFailure? = { _ in nil }
    ) {
        self.init(
            appName: appName, timeout: timeout, replies: replies, outcomes: outcomes, classify: classify, onCall: nil
        )
    }

    /// The operation's value, or a `ToolFailure` if it threw or ran past `timeout`.
    ///
    /// At the deadline, or if Siri cancels the call, this stops waiting but doesn't cancel the operation,
    /// so work like writing to a cache still finishes.
    ///
    /// - Parameters:
    ///   - name: the tool's name in the outcome log and in `onCall`. Without one, the tool is named after the
    ///     file that calls this: "GetCartIntent" in GetCartIntent.swift.
    ///   - fileID: the calling file. Pass it only from a method of your own that wraps this one, as that
    ///     method's own `fileID: String = #fileID`.
    public func run<T: Sendable>(
        named name: String? = nil,
        fileID: String = #fileID,
        _ operation: @escaping @Sendable () async throws -> T
    ) async throws(ToolFailure) -> T {
        let tool = name ?? Self.toolName(fromFileID: fileID)
        let clock = ContinuousClock()
        let start = clock.now
        let notes = RunNotes()
        let task = RunNotes.$current.withValue(notes) { Task { try await operation() } }
        let result = await Self.result(of: task, within: timeout)
        let seconds = (clock.now - start) / .seconds(1)
        switch result {
        case .success(let value):
            finish(ToolCall(
                tool: tool, outcome: "succeeded", failure: nil, seconds: seconds, notes: notes.close(), error: nil
            ))
            return value
        case .failure(let error):
            let thrown = error is DeadlinePassed ? nil : error
            let failure = thrown.map { Self.classify($0, using: classify) } ?? .timedOut
            finish(ToolCall(
                tool: tool, outcome: failure.outcome, failure: failure, seconds: seconds, notes: notes.close(),
                error: onCall == nil ? nil : thrown.map { String(describing: $0) }
            ), thrown: thrown)
            throw failure
        }
    }

    /// The operation's answer, or the sentence Siri should say instead. `name` and `fileID` are as in `run`.
    public func answer(
        named name: String? = nil,
        fileID: String = #fileID,
        _ operation: @escaping @Sendable () async throws -> String
    ) async -> String {
        do {
            return try await run(named: name, fileID: fileID, operation)
        } catch {
            return error.reply(appName: appName, overrides: replies)
        }
    }

    /// `run` as 0.4 declared it, for code that passes the method on as a value or reaches it through a protocol
    /// of its own. `tool.run { … }` calls `run(named:fileID:_:)`, not this method.
    ///
    /// The file that makes a call this way isn't known, so the call is named after the kit's own file:
    /// "SiriTool". To give it a name, call `run(named:fileID:_:)` with `named:`.
    @_disfavoredOverload
    public func run<T: Sendable>(
        _ operation: @escaping @Sendable () async throws -> T
    ) async throws(ToolFailure) -> T {
        try await run(named: nil, operation)
    }

    /// `answer` as 0.4 declared it. It is to `answer(named:fileID:_:)` what `run(_:)` is to
    /// `run(named:fileID:_:)`.
    @_disfavoredOverload
    public func answer(_ operation: @escaping @Sendable () async throws -> String) async -> String {
        await answer(named: nil, operation)
    }

    private func finish(_ call: ToolCall, thrown error: (any Error)? = nil) {
        outcomes.record(call, thrown: error)
        onCall?(call)
    }

    /// "GetCartIntent" from "ShopApp/GetCartIntent.swift".
    static func toolName(fromFileID fileID: String) -> String {
        let file = fileID.split(separator: "/").last.map(String.init) ?? fileID
        return file.hasSuffix(".swift") ? String(file.dropLast(".swift".count)) : file
    }

    static func classify(_ error: any Error, using custom: (any Error) -> ToolFailure?) -> ToolFailure {
        custom(error) ?? known(error) ?? WrappedErrors.failure(in: error, classify: known) ?? .failed
    }

    private static func known(_ error: any Error) -> ToolFailure? {
        if let failure = error as? ToolFailure { return failure }
        if error is CancellationError { return .timedOut }
        if let urlError = error as? URLError {
            return [.timedOut, .cancelled].contains(urlError.code) ? .timedOut : .unreachable
        }
        return nil
    }

    /// Waits for `task` without tying its lifetime to the caller: cancellation or the deadline end the wait only.
    private static func result<T: Sendable>(
        of task: Task<T, any Error>, within limit: Duration
    ) async -> Result<T, any Error> {
        let waiter = SingleResume<T>()
        let deadline = Task {
            try? await Task.sleep(for: limit)
            waiter.resume(with: .failure(DeadlinePassed()))
        }
        defer { deadline.cancel() }
        do {
            return .success(try await withTaskCancellationHandler {
                try await withCheckedThrowingContinuation { continuation in
                    waiter.attach(continuation)
                    Task { waiter.resume(with: await task.result) }
                }
            } onCancel: {
                waiter.resume(with: .failure(DeadlinePassed()))
            })
        } catch {
            return .failure(error)
        }
    }
}

private struct DeadlinePassed: Error {}

extension ToolFailure {
    var outcome: String {
        switch self {
        case .timedOut: "timed out"
        case .unreachable: "unreachable"
        case .failed: "failed"
        }
    }
}
