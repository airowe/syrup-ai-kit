import Foundation
import os
import Testing
import SyrupAIKit
import TestSupport

// This file is an app written against 0.4. It uses only the public API and nothing that needs the Swift 6
// language mode, so that a test target in the Swift 5 mode can compile it as it is. Apps are built in either
// mode, and in Swift 5 a trailing closure can match a later parameter than it does in Swift 6.

private enum ShopError: Error {
    case serverDown

    var toolFailure: ToolFailure? { .unreachable }
}

private let storedFailure: ToolFailure? = .unreachable
private func mapped(_ error: Any) -> ToolFailure? { .unreachable }
private func mappedGeneric<Value>(_ error: Value) -> ToolFailure? { .unreachable }
private func mappedToAFailure(_ error: Any) -> ToolFailure { .unreachable }

/// A tool as an app makes it, with a trailing closure that says the shop's server is unreachable.
private struct TrailingClosure: Sendable, CustomTestStringConvertible {
    let source: String
    let tool: @Sendable (ToolOutcomeLog) -> SiriTool

    var testDescription: String { source }
}

/// The README's closure, and closures whose body is an expression with a type of its own. The second kind
/// also passes for a closure that takes a call and returns nothing.
private let trailingClosures = [
    TrailingClosure(source: "{ error in (error as? ShopError) == .serverDown ? .unreachable : nil }") { log in
        SiriTool(appName: "Siri Spike", outcomes: log) { error in
            (error as? ShopError) == .serverDown ? .unreachable : nil
        }
    },
    TrailingClosure(source: "{ _ in .unreachable }") { log in
        SiriTool(appName: "Siri Spike", outcomes: log) { _ in .unreachable }
    },
    TrailingClosure(source: "{ ($0 as? ShopError)?.toolFailure }") { log in
        SiriTool(appName: "Siri Spike", outcomes: log) { ($0 as? ShopError)?.toolFailure }
    },
    TrailingClosure(source: "{ error in error is ShopError ? ToolFailure.unreachable : nil }") { log in
        SiriTool(appName: "Siri Spike", outcomes: log) { error in error is ShopError ? ToolFailure.unreachable : nil }
    },
    TrailingClosure(source: "{ _ in ToolFailure.unreachable }") { log in
        SiriTool(appName: "Siri Spike", outcomes: log) { _ in ToolFailure.unreachable }
    },
    TrailingClosure(source: "{ _ in storedFailure }") { log in
        SiriTool(appName: "Siri Spike", outcomes: log) { _ in storedFailure }
    },
    TrailingClosure(source: "{ _ in Optional(ToolFailure.unreachable) }") { log in
        SiriTool(appName: "Siri Spike", outcomes: log) { _ in Optional(ToolFailure.unreachable) }
    },
    TrailingClosure(source: "{ mapped($0) }") { log in
        SiriTool(appName: "Siri Spike", outcomes: log) { mapped($0) }
    },
    TrailingClosure(source: "{ error in mappedGeneric(error) }") { log in
        SiriTool(appName: "Siri Spike", outcomes: log) { error in mappedGeneric(error) }
    },
    TrailingClosure(source: "{ mappedToAFailure($0) }") { log in
        SiriTool(appName: "Siri Spike", outcomes: log) { mappedToAFailure($0) }
    },
    TrailingClosure(source: "{ error in error is ShopError ? ToolFailure.unreachable : ToolFailure.failed }") { log in
        SiriTool(appName: "Siri Spike", outcomes: log) { error in
            error is ShopError ? ToolFailure.unreachable : ToolFailure.failed
        }
    },
    TrailingClosure(source: "{ ($0 as? ShopError).map { _ in ToolFailure.unreachable } }") { log in
        SiriTool(appName: "Siri Spike", outcomes: log) { ($0 as? ShopError).map { _ in ToolFailure.unreachable } }
    },
    TrailingClosure(source: "timeout: and { _ in ToolFailure.unreachable }") { log in
        SiriTool(appName: "Siri Spike", timeout: .seconds(2), outcomes: log) { _ in ToolFailure.unreachable }
    },
    TrailingClosure(source: "replies: and { _ in ToolFailure.unreachable }") { log in
        SiriTool(appName: "Siri Spike", replies: .default, outcomes: log) { _ in ToolFailure.unreachable }
    },
    TrailingClosure(source: "{ error in if error is ShopError { return .unreachable }; return nil }") { log in
        SiriTool(appName: "Siri Spike", outcomes: log) { error in
            if error is ShopError { return .unreachable }
            return nil
        }
    },
    TrailingClosure(source: ".init and { _ in ToolFailure.unreachable }") { log in
        .init(appName: "Siri Spike", outcomes: log) { _ in ToolFailure.unreachable }
    },
]

/// What an app does with a tool besides calling it with a trailing closure: it puts the tool behind a protocol
/// of its own, hands the tool's methods on as values and names its initialiser. Each uses a name 0.4 declared.
private protocol Answering: Sendable {
    func answer(_ operation: @escaping @Sendable () async throws -> String) async -> String
}

private protocol Running: Sendable {
    func run<T: Sendable>(_ operation: @escaping @Sendable () async throws -> T) async throws(ToolFailure) -> T
}

extension SiriTool: Answering, Running {}

private typealias Answer = (@escaping @Sendable () async throws -> String) async -> String
private typealias Run<T> = (@escaping @Sendable () async throws -> T) async throws(ToolFailure) -> T
private typealias MakeTool = (
    String, Duration, ToolReplies, ToolOutcomeLog, @escaping @Sendable (any Error) -> ToolFailure?
) -> SiriTool

struct SourceCompatibilityTests {
    let log = ToolOutcomeLog(defaults: MemoryDefaults())
    private let seen = OSAllocatedUnfairLock(initialState: [ToolCall]())

    private var calls: [ToolCall] { seen.withLock { $0 } }

    /// A tool that keeps every call it is told of.
    private var tool: SiriTool {
        let seen = seen
        return SiriTool(appName: "Siri Spike", outcomes: log, onCall: { call in seen.withLock { $0.append(call) } })
    }

    @Test func aToolWithNoClosureSaysTheCallFailed() async {
        let tool = SiriTool(appName: "Siri Spike", outcomes: log)
        #expect(await tool.answer { throw ShopError.serverDown } == "Siri Spike couldn't do that right now.")
        #expect(log.last.hasPrefix("failed at "))
    }

    /// `SiriTool(appName: "x") { error in … }` is in the README and in apps: the closure has to stay `classify`.
    @Test(arguments: trailingClosures)
    private func aTrailingClosureAfterTheToolsArgumentsIsClassify(closure: TrailingClosure) async {
        let tool = closure.tool(log)
        #expect(await tool.answer { throw ShopError.serverDown } == "Couldn't reach Siri Spike right now.")
        #expect(log.last.hasPrefix("unreachable at "))
    }

    @Test func aToolStandsBehindAnAppsOwnProtocol() async throws {
        let answering: any Answering = tool
        let running: any Running = tool

        #expect(await answering.answer { "Your cart has 3 products." } == "Your cart has 3 products.")
        #expect(await answering.answer { throw ShopError.serverDown } == "Siri Spike couldn't do that right now.")
        #expect(try await running.run { 7 } == 7)
        await #expect(throws: ToolFailure.failed) {
            try await running.run { () async throws -> Int in throw ShopError.serverDown }
        }
        #expect(calls.map(\.outcome) == ["succeeded", "failed", "succeeded", "failed"])
        #expect(log.calls.count == 4)
    }

    @Test func aToolsMethodsAreValues() async throws {
        let answer: Answer = tool.answer
        let answerByName: Answer = tool.answer(_:)
        let run: Run<Int> = tool.run
        let runByName: Run<Int> = tool.run(_:)

        #expect(await answer { "Your cart has 3 products." } == "Your cart has 3 products.")
        #expect(await answerByName { throw ToolFailure.unreachable } == "Couldn't reach Siri Spike right now.")
        #expect(try await run { 7 } == 7)
        await #expect(throws: ToolFailure.timedOut) { try await runByName { throw CancellationError() } }
        #expect(calls.map(\.outcome) == ["succeeded", "unreachable", "succeeded", "timed out"])
        #expect(log.calls.count == 4)
    }

    /// By its full name, by the type it is asked for, and with nothing to say which initialiser is meant.
    @Test func theInitialiserOf04IsAValue() async {
        let byName: MakeTool = SiriTool.init(appName:timeout:replies:outcomes:classify:)
        let byType: MakeTool = SiriTool.init
        let bare = SiriTool.init
        let tools = [
            byName("Siri Spike", .seconds(10), .default, log) { _ in .unreachable },
            byType("Siri Spike", .seconds(10), .default, log) { _ in .unreachable },
            bare("Siri Spike", .seconds(10), .default, log) { _ in .unreachable },
        ]
        for tool in tools {
            #expect(await tool.answer { throw ShopError.serverDown } == "Couldn't reach Siri Spike right now.")
        }
        #expect(log.calls.map { $0.hasPrefix("unreachable at ") } == [true, true, true])
    }

    /// A method that is a value or a protocol's has no calling file to be named after: the call is made from
    /// the kit's own file. A call the app writes out is named after the app's file, however the operation is
    /// passed.
    @Test func aCallIsNamedAfterTheFileThatWritesIt() async throws {
        let tool = tool
        let operation: @Sendable () async throws -> String = { "ok" }
        let answer: Answer = tool.answer
        let answering: any Answering = tool
        let running: any Running = tool

        _ = await tool.answer { "ok" }
        _ = await tool.answer(operation)
        _ = try await tool.run { 7 }
        _ = try await tool.run(operation)
        #expect(calls.map(\.tool) == Array(repeating: "SourceCompatibilityTests", count: 4))

        _ = await answer(operation)
        _ = await answering.answer(operation)
        _ = try await running.run(operation)
        #expect(calls.dropFirst(4).map(\.tool) == ["SiriTool", "SiriTool", "SiriTool"])
    }
}
