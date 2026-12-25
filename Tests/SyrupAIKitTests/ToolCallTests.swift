import Foundation
import os
import Testing
@testable import SyrupAIKit
import TestSupport

private enum StubError: Error { case any }
private enum OrderError: Error { case rejected(body: String) }

private actor Flag {
    var isSet = false
    func set() { isSet = true }
}

private func waitUntil(_ flag: Flag, within limit: Duration = .seconds(3)) async -> Bool {
    let end = ContinuousClock.now + limit
    while ContinuousClock.now < end {
        if await flag.isSet { return true }
        try? await Task.sleep(for: .milliseconds(20))
    }
    return await flag.isSet
}

/// An error that counts how often it is asked to describe itself.
private final class CountedError: Error, CustomStringConvertible {
    private let count = OSAllocatedUnfairLock(initialState: 0)

    var timesDescribed: Int { count.withLock { $0 } }

    var description: String {
        count.withLock { $0 += 1 }
        return "offline"
    }
}

/// What `onCall` was given. `onCall` is synchronous, so this is a lock and not an actor.
private final class Calls: Sendable {
    private let seen = OSAllocatedUnfairLock(initialState: [ToolCall]())

    func add(_ call: ToolCall) { seen.withLock { $0.append(call) } }
    var all: [ToolCall] { seen.withLock { $0 } }
}

struct ToolCallTests {
    static let appName = "Siri Spike"
    let log = ToolOutcomeLog(defaults: MemoryDefaults())
    private let calls = Calls()

    private func tool(timeout: Duration = .seconds(10)) -> SiriTool {
        let calls = calls
        return SiriTool(appName: Self.appName, timeout: timeout, outcomes: log, onCall: { calls.add($0) })
    }

    @Test func aSuccessIsReportedOnce() async throws {
        #expect(try await tool().run { 42 } == 42)
        #expect(calls.all.count == 1)
        let call = try #require(calls.all.first)
        #expect(call.outcome == "succeeded")
        #expect(call.failure == nil)
        #expect(call.error == nil)
        #expect(call.notes.isEmpty)
    }

    @Test(arguments: [
        (StubError.any as any Error, ToolFailure.failed, "failed"),
        (ToolFailure.unreachable, .unreachable, "unreachable"),
        (CancellationError(), .timedOut, "timed out"),
        (URLError(.timedOut), .timedOut, "timed out"),
        (URLError(.cannotFindHost), .unreachable, "unreachable"),
    ])
    func aThrownErrorIsReportedOnce(thrown: any Error, expected: ToolFailure, word: String) async throws {
        await #expect(throws: expected) {
            try await tool().run { () async throws -> Int in throw thrown }
        }
        #expect(calls.all.count == 1)
        let call = try #require(calls.all.first)
        #expect(call.outcome == word)
        #expect(call.failure == expected)
        #expect(call.error == String(describing: thrown))
    }

    @Test func theErrorIsTheThrownErrorDescribedInFull() async throws {
        _ = try? await tool().run { () async throws -> Int in throw OrderError.rejected(body: "sold out") }
        #expect(calls.all.first?.error == #"rejected(body: "sold out")"#)
    }

    /// Describing an error runs the error's own code and can take long: only `onCall` reads the text.
    @Test func theErrorIsDescribedOnceForOnCallAndNeverWithoutOne() async {
        let unheard = CountedError()
        let silent = SiriTool(appName: Self.appName, outcomes: log)
        _ = try? await silent.run { () async throws -> Int in throw unheard }
        #expect(await silent.answer { throw unheard } == "Siri Spike couldn't do that right now.")
        #expect(unheard.timesDescribed == 0)
        #expect(log.calls.count == 2)

        let heard = CountedError()
        _ = try? await tool().run { () async throws -> Int in throw heard }
        #expect(heard.timesDescribed == 1)
        #expect(calls.all.map(\.error) == ["offline"])
    }

    @Test func aDeadlineTimeoutIsReportedOnceWithNoErrorAndTheLateResultIsDropped() async throws {
        let finished = Flag()
        await #expect(throws: ToolFailure.timedOut) {
            try await tool(timeout: .milliseconds(200)).run { () async throws -> Int in
                try await Task.sleep(for: .seconds(1))
                await finished.set()
                return 1
            }
        }
        #expect(calls.all.count == 1)
        let call = try #require(calls.all.first)
        #expect(call.outcome == "timed out")
        #expect(call.failure == .timedOut)
        #expect(call.error == nil)
        #expect(call.seconds >= 0.2)
        #expect(call.seconds < 0.7)

        #expect(await waitUntil(finished))
        try await Task.sleep(for: .milliseconds(50))
        #expect(calls.all.count == 1)
        #expect(log.calls.count == 1)
    }

    @Test func aCallSiriCancelsIsReportedOnceAsTimedOutWithNoError() async throws {
        let t = tool()
        let task = Task {
            try await t.run { () async throws -> Int in
                try await Task.sleep(for: .seconds(2))
                return 1
            }
        }
        try await Task.sleep(for: .milliseconds(50))
        task.cancel()
        _ = await task.result
        #expect(calls.all.map(\.outcome) == ["timed out"])
        #expect(calls.all.first?.failure == .timedOut)
        #expect(calls.all.first?.error == nil)
    }

    @Test func answerReportsTheCallToo() async {
        #expect(await tool().answer { "Your cart has 3 products." } == "Your cart has 3 products.")
        #expect(await tool().answer { throw ToolFailure.unreachable } == "Couldn't reach Siri Spike right now.")
        #expect(calls.all.map(\.outcome) == ["succeeded", "unreachable"])
    }

    @Test func theLogHoldsTheCallWhenOnCallRuns() async throws {
        let log = log
        let logged = OSAllocatedUnfairLock(initialState: [[String]]())
        let tool = SiriTool(appName: Self.appName, outcomes: log, onCall: { _ in
            logged.withLock { $0.append(log.calls) }
        })
        _ = try await tool.run { 1 }
        _ = try? await tool.run { () async throws -> Int in throw StubError.any }
        let snapshots = logged.withLock { $0 }
        #expect(snapshots.map(\.count) == [1, 2])
        #expect(snapshots.first?.last?.hasPrefix("succeeded at ") == true)
        #expect(snapshots.last?.last?.hasPrefix("failed at ") == true)
    }

    @Test func runReturnsOnlyAfterOnCallHasFinished() async {
        let finished = OSAllocatedUnfairLock(initialState: 0)
        let tool = SiriTool(appName: Self.appName, timeout: .milliseconds(100), outcomes: log, onCall: { _ in
            Thread.sleep(forTimeInterval: 0.05)
            finished.withLock { $0 += 1 }
        })
        _ = try? await tool.run { 1 }
        #expect(finished.withLock { $0 } == 1)
        _ = try? await tool.run { () async throws -> Int in throw StubError.any }
        #expect(finished.withLock { $0 } == 2)
        _ = try? await tool.run { () async throws -> Int in
            try await Task.sleep(for: .milliseconds(400))
            return 1
        }
        #expect(finished.withLock { $0 } == 3)
    }

    @Test func theToolIsNamedAfterTheFileThatCallsIt() async throws {
        _ = try await tool().run { 1 }
        _ = await tool().answer { "ok" }
        #expect(calls.all.map(\.tool) == ["ToolCallTests", "ToolCallTests"])
    }

    @Test func aGivenNameWinsOverTheFile() async throws {
        _ = try await tool().run(named: "GetCart") { 1 }
        _ = await tool().answer(named: "Get Cart") { "ok" }
        #expect(calls.all.map(\.tool) == ["GetCart", "Get Cart"])
    }

    @Test(arguments: [
        ("ShopApp/GetCartIntent.swift", "GetCartIntent"),
        ("ShopApp/Intents/GetCartIntent.swift", "GetCartIntent"),
        ("GetCartIntent.swift", "GetCartIntent"),
        ("ShopApp/GetCartIntent", "GetCartIntent"),
        ("ShopApp/Cart+Tools.swift", "Cart+Tools"),
        ("ShopApp/Cart.generated.swift", "Cart.generated"),
    ])
    func theFileNameIsTheLastPathComponentWithoutSwift(fileID: String, expected: String) async throws {
        _ = try await tool().run(fileID: fileID) { 1 }
        _ = await tool().answer(fileID: fileID) { "ok" }
        #expect(calls.all.map(\.tool) == [expected, expected])
    }

    @Test func secondsIsHowLongTheCallTook() async throws {
        _ = try await tool().run { () async throws -> Int in
            try await Task.sleep(for: .milliseconds(150))
            return 1
        }
        let seconds = try #require(calls.all.first?.seconds)
        #expect(seconds >= 0.15)
        #expect(seconds < 2)
    }

    @Test func notesAreInTheCallAsTheyWereWritten() async throws {
        let log = log
        _ = try await tool().run { () async throws -> Int in
            log.note("served from cache")
            log.note("retried\nonce")
            return 1
        }
        #expect(calls.all.first?.notes == ["served from cache", "retried\nonce"])
    }
}

/// `SiriTool(appName: "x") { error in … }` is in the README and in apps: the closure has to stay `classify`.
struct TrailingClosureTests {
    let log = ToolOutcomeLog(defaults: MemoryDefaults())

    @Test func aTrailingClosureIsStoredAsClassify() {
        let tool = SiriTool(appName: "x") { error in error is StubError ? .unreachable : nil }
        #expect(tool.classify(StubError.any) == .unreachable)
        #expect(tool.classify(CancellationError()) == nil)
        #expect(tool.onCall == nil)
    }

    @Test func aTrailingClosureDecidesTheOutcome() async {
        let plain = SiriTool(appName: "Siri Spike", outcomes: log)
        #expect(await plain.answer { throw StubError.any } == "Siri Spike couldn't do that right now.")
        #expect(log.last.hasPrefix("failed at "))

        let tool = SiriTool(appName: "Siri Spike", outcomes: log) { error in error is StubError ? .unreachable : nil }
        await #expect(throws: ToolFailure.unreachable) {
            try await tool.run { () async throws -> Int in throw StubError.any }
        }
        #expect(log.last.hasPrefix("unreachable at "))
        #expect(await tool.answer { throw StubError.any } == "Couldn't reach Siri Spike right now.")
    }

    @Test func aTrailingClosureAfterClassifyIsOnCall() async throws {
        let outcomes = OSAllocatedUnfairLock(initialState: [String]())
        let tool = SiriTool(appName: "Siri Spike", outcomes: log, classify: { _ in .unreachable }) { call in
            outcomes.withLock { $0.append(call.outcome) }
        }
        _ = try? await tool.run { () async throws -> Int in throw StubError.any }
        #expect(outcomes.withLock { $0 } == ["unreachable"])
    }
}
