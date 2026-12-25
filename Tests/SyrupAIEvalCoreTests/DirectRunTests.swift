import Foundation
import Testing
@testable import SyrupAIEvalCore

/// A direct run that fails as scripted before it returns, asked for against a clock that moves only while the
/// caller waits or a run is under way.
@MainActor final class ScriptedRun {
    private var failures: [any Error]
    private let runTakes: Duration
    private var now: Duration = .zero
    /// When each run was asked for.
    private(set) var askedAt: [Duration] = []
    private(set) var waits: [Duration] = []

    init(failing failures: [any Error] = [], runTakes: Duration = .zero) {
        self.failures = failures
        self.runTakes = runTakes
    }

    func value(_ value: String) async throws -> String {
        try await DirectRun.untilTheAppIsIndexed(
            {
                askedAt.append(now)
                now += runTakes
                if !failures.isEmpty { throw failures.removeFirst() }
                return value
            },
            elapsed: { now },
            wait: {
                waits.append($0)
                now += $0
            }
        )
    }
}

struct ToolThrew: Error, Equatable {}

/// The errors of a direct run, as the iOS 27.3 Simulator wrote them.
enum DirectRunError {
    static let metadataDomain = "AppIntentsServicesMetadataErrorDomain"
    /// While the system has no record of the app.
    static let notIndexed = NSError(
        domain: metadataDomain, code: 400,
        userInfo: [NSLocalizedDescriptionKey: "com.example.app is not present"]
    )
    /// For a tool the app hasn't got.
    static let noSuchTool = NSError(
        domain: metadataDomain, code: 401,
        userInfo: [NSLocalizedDescriptionKey: "com.example.app does not expose any AppIntent named NoSuchIntent"]
    )
    /// More failures than runs are asked for in ten seconds.
    static let neverIndexed = Array(repeating: notIndexed, count: 100)
}

@MainActor struct DirectRunTests {
    static let pollInterval = Duration.milliseconds(250)
    static let answer = "Your cart has 4 products."

    @Test func returnsTheFirstRunWithoutWaiting() async throws {
        let run = ScriptedRun()
        #expect(try await run.value(Self.answer) == Self.answer)
        #expect(run.askedAt == [.zero])
        #expect(run.waits == [])
    }

    @Test func asksAgainEvery250MillisecondsWhileTheAppIsNotIndexed() async throws {
        let run = ScriptedRun(failing: Array(repeating: DirectRunError.notIndexed, count: 3))
        #expect(try await run.value(Self.answer) == Self.answer)
        #expect(run.askedAt == (0...3).map { Self.pollInterval * $0 })
        #expect(run.waits == Array(repeating: Self.pollInterval, count: 3))
    }

    /// Only a missing record is waited out. A tool that threw has run, and asking again would run it twice.
    @Test(arguments: [
        DirectRunError.noSuchTool,
        NSError(domain: "LNConnectionErrorDomain", code: 400),
        NSError(domain: NSURLErrorDomain, code: NSURLErrorCannotFindHost),
        ToolThrew(),
        CancellationError(),
    ] as [any Error])
    func throwsAnyOtherErrorAtOnce(error: any Error) async {
        let run = ScriptedRun(failing: [error])
        await #expect(throws: (any Error).self) { try await run.value(Self.answer) }
        #expect(run.askedAt == [.zero])
        #expect(run.waits == [])
    }

    @Test func throwsTheErrorItWasGiven() async {
        let run = ScriptedRun(failing: [ToolThrew()])
        await #expect(throws: ToolThrew()) { try await run.value(Self.answer) }
    }

    @Test func throwsAnotherErrorThatComesOnceTheAppIsIndexed() async {
        let run = ScriptedRun(failing: [DirectRunError.notIndexed, DirectRunError.noSuchTool])
        await #expect(throws: DirectRunError.noSuchTool) { try await run.value(Self.answer) }
        #expect(run.askedAt == [.zero, Self.pollInterval])
    }

    @Test func givesUpAfterTenSecondsWithTheErrorOfTheLastRun() async {
        let run = ScriptedRun(failing: DirectRunError.neverIndexed)
        await #expect(throws: DirectRunError.notIndexed) { try await run.value(Self.answer) }
        #expect(run.askedAt == (0...40).map { Self.pollInterval * $0 })
        #expect(run.askedAt.last == .seconds(10))
    }

    /// A run that takes long leaves the limit where it is: none is asked for after ten seconds. With runs of
    /// 3.1 s the third ends at 9.8 s, and one more would be asked for at 10.05 s.
    @Test(arguments: [
        (Duration.seconds(4), [Duration.zero, .milliseconds(4250), .milliseconds(8500)]),
        (Duration.milliseconds(3100), [Duration.zero, .milliseconds(3350), .milliseconds(6700)]),
    ])
    func noRunIsAskedForAfterTenSeconds(runTakes: Duration, askedAt: [Duration]) async {
        let run = ScriptedRun(failing: DirectRunError.neverIndexed, runTakes: runTakes)
        await #expect(throws: DirectRunError.notIndexed) { try await run.value(Self.answer) }
        #expect(run.askedAt == askedAt)
    }

    @Test func stopsWhenTheWaitThrows() async {
        await #expect(throws: CancellationError.self) {
            try await DirectRun.untilTheAppIsIndexed(
                { throw DirectRunError.notIndexed }, elapsed: { .zero }, wait: { _ in throw CancellationError() }
            )
        }
    }

    @Test(arguments: [
        (DirectRunError.metadataDomain, 400, true),
        (DirectRunError.metadataDomain, 401, false),
        (DirectRunError.metadataDomain, 0, false),
        ("LNConnectionErrorDomain", 400, false),
        (NSCocoaErrorDomain, 400, false),
    ])
    func knowsTheErrorOfAnAppWithNoRecord(domain: String, code: Int, isIt: Bool) {
        #expect(DirectRun.appIsNotIndexed(NSError(domain: domain, code: code)) == isIt)
    }

    @Test func anErrorThatIsNotTheSystemsIsNotAMissingRecord() {
        #expect(!DirectRun.appIsNotIndexed(ToolThrew()))
        #expect(!DirectRun.appIsNotIndexed(CancellationError()))
    }
}
