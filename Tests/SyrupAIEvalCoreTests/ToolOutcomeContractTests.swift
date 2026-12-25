import Foundation
import SyrupAIEvalCore
import SyrupAIKit
import Testing
import TestSupport

private enum StubError: Error { case any }

/// The reader reads what the writer writes: a real `SiriTool` records its calls, and `ToolOutcomeLine` reads them
/// from the label `ToolOutcomeView` shows.
struct ToolOutcomeContractTests {
    static let appName = "Siri Spike"
    /// Keeps the test quick. The operation it cuts short waits until the test lets it go, so it can't finish first.
    static let shortTimeout: Duration = .milliseconds(50)

    let log = ToolOutcomeLog(defaults: MemoryDefaults())

    func tool(timeout: Duration = .seconds(10)) -> SiriTool {
        SiriTool(appName: Self.appName, timeout: timeout, outcomes: log)
    }

    @Test func readsEachKindOfCallARealToolRecords() async throws {
        let log = log
        let tool = tool()
        let impatient = self.tool(timeout: Self.shortTimeout)
        let (released, release) = AsyncStream.makeStream(of: Void.self)

        _ = try await tool.run { 1 }
        await #expect(throws: ToolFailure.failed) {
            try await tool.run { () async throws -> Int in throw StubError.any }
        }
        await #expect(throws: ToolFailure.unreachable) {
            try await tool.run { () async throws -> Int in throw URLError(.cannotFindHost) }
        }
        await #expect(throws: ToolFailure.timedOut) {
            try await impatient.run { () async throws -> Int in
                for await _ in released {}
                return 1
            }
        }
        release.finish()
        _ = try await tool.run { () async throws -> Int in
            log.note("served from cache")
            log.note("retried once")
            return 1
        }

        let read = try #require(ToolOutcomeLine.parse(ToolOutcomeLog.label(for: log)))
        #expect(read.dropped == 0)
        #expect(read.calls.map(\.outcome) == ["succeeded", "failed", "unreachable", "timed out", "succeeded"])
        #expect(read.calls.map(\.notes) == [nil, nil, nil, nil, "served from cache; retried once"])
        #expect(read.calls.map(\.text) == log.calls)
        #expect(read.calls.map(\.tool) == Array(repeating: "ToolOutcomeContractTests", count: 5))
        #expect(read.calls.allSatisfy { ($0.seconds ?? -1) >= 0 })
    }

    @Test(arguments: [
        ("Get Cart", "Get_Cart"), ("Cafe\u{301} \u{1F6D2}", "Cafe\u{301}__"), ("a.\u{301}b", "a_b"), ("", "_"),
    ])
    func readsTheToolNameARealToolWrites(name: String, written: String) async throws {
        _ = try await tool().run(named: name) { 1 }
        let read = try #require(ToolOutcomeLine.parse(ToolOutcomeLog.label(for: log)))
        #expect(read.calls.map(\.tool) == [written])
    }

    @Test(arguments: ["status :)", "status :(", "x) at 1:00 PM; failed (y", "a) at 1:00 PM [Forged 9.9 s]; failed (b"])
    func aNoteWithAnUnpairedParenthesisStaysInItsCall(note: String) async throws {
        let log = log
        _ = try await tool().run { () async throws -> Int in
            log.note(note)
            return 1
        }
        let read = try #require(ToolOutcomeLine.parse(ToolOutcomeLog.label(for: log)))
        #expect(read.calls.map(\.outcome) == ["succeeded"])
        #expect(read.calls.map(\.tool) == ["ToolOutcomeContractTests"])
    }

    /// Kit 0.4.x writes a note's line break as it is. Only a time must hold none.
    @Test func readsACallWhoseNoteHoldsALineBreak() async throws {
        let log = log
        _ = try await tool().run { () async throws -> Int in
            log.note("line one\nline two")
            return 1
        }

        let read = try #require(ToolOutcomeLine.parse(ToolOutcomeLog.label(for: log)))
        #expect(read.calls.map(\.outcome) == ["succeeded"])
        #expect(read.calls.map(\.text) == log.calls)
    }

    /// The cleared log holds as many calls as it did, so only the call itself shows that it is another one.
    @Test func gainsTheCallOfARealLogThatWasClearedAndRefilled() async throws {
        let tool = tool()
        _ = try await tool.run { 1 }
        let before = ToolOutcomeLog.label(for: log)
        log.clear()
        await #expect(throws: ToolFailure.failed) {
            try await tool.run { () async throws -> Int in throw StubError.any }
        }
        let now = ToolOutcomeLog.label(for: log)

        #expect(ToolOutcomeLine.gained(from: before, to: now)?.map(\.outcome) == ["failed"])
        #expect(ToolOutcomeLine.gained(from: before, to: now)?.map(\.text) == log.calls)
    }

    @Test func readsHowManyCallsARealLogDropped() async throws {
        let tool = tool()
        for _ in 1...ToolOutcomeLog.callLimit {
            _ = try await tool.run { 1 }
        }
        let full = ToolOutcomeLog.label(for: log)
        await #expect(throws: ToolFailure.failed) {
            try await tool.run { () async throws -> Int in throw StubError.any }
        }
        let oneOver = ToolOutcomeLog.label(for: log)
        _ = try await tool.run { 1 }
        let twoOver = ToolOutcomeLog.label(for: log)

        #expect(ToolOutcomeLine.parse(full)?.dropped == 0)
        #expect(ToolOutcomeLine.parse(oneOver)?.dropped == 1)
        let read = try #require(ToolOutcomeLine.parse(twoOver))
        #expect(read.dropped == 2)
        #expect(read.calls.map(\.text) == log.calls)
        #expect(ToolOutcomeLine.gained(from: full, to: oneOver)?.map(\.outcome) == ["failed"])
        #expect(ToolOutcomeLine.gained(from: full, to: twoOver)?.map(\.outcome) == ["failed", "succeeded"])
        #expect(ToolOutcomeLine.gained(from: oneOver, to: twoOver)?.map(\.outcome) == ["succeeded"])
    }
}
