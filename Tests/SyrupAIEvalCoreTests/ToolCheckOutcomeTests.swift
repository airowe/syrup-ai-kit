import Testing
@testable import SyrupAIEvalCore

/// A label that shows each of its readings in turn and keeps showing the last one, read against a clock that
/// moves only while the reader waits or a reading is taken.
@MainActor final class ScriptedLabel {
    private var readings: [String?]
    private let readingTakes: Duration
    private var now: Duration = .zero
    /// When each reading began.
    private(set) var readAt: [Duration] = []
    private(set) var waits: [Duration] = []

    init(_ readings: String?..., readingTakes: Duration = .zero) {
        self.readings = readings
        self.readingTakes = readingTakes
    }

    func outcome(since baseline: String?) async -> String? {
        await ToolCheckOutcome.read(
            since: baseline,
            label: {
                readAt.append(now)
                now += readingTakes
                return readings.count > 1 ? readings.removeFirst() : readings[0]
            },
            elapsed: { now },
            wait: {
                waits.append($0)
                now += $0
            }
        )
    }
}

@MainActor struct ToolCheckOutcomeTests {
    static let noCalls = "Tool calls: none"
    static let first = "succeeded at 3:01:22 PM"
    static let second = "failed (productId 99999) at 3:01:40 PM"
    static let third = "unreachable at 3:01:50 PM"
    static let pollInterval = Duration.milliseconds(250)

    static func label(_ calls: String...) -> String {
        "Tool calls: " + calls.joined(separator: "; ")
    }

    @Test func isNilWithoutAReadingWhenTheAppShowsNoLabel() async {
        let label = ScriptedLabel(Self.label(Self.first))
        #expect(await label.outcome(since: nil) == nil)
        #expect(label.readAt == [])
        #expect(label.waits == [])
    }

    @Test func isTheCallTheFirstReadingGained() async {
        let label = ScriptedLabel(Self.label(Self.first))
        #expect(await label.outcome(since: Self.noCalls) == Self.first)
        #expect(label.readAt == [.zero])
        #expect(label.waits == [])
    }

    /// The app redraws its label once a second, so the call can show up several readings after the run.
    @Test func readsAgainEvery250MillisecondsUntilACallIsGained() async {
        let before = Self.label(Self.first)
        let label = ScriptedLabel(before, before, before, Self.label(Self.first, Self.second))
        #expect(await label.outcome(since: before) == Self.second)
        #expect(label.readAt == (0...3).map { Self.pollInterval * $0 })
        #expect(label.waits == Array(repeating: Self.pollInterval, count: 3))
    }

    @Test func isNoneWhenNothingIsGainedInThreeSeconds() async {
        let label = ScriptedLabel(Self.noCalls)
        #expect(await label.outcome(since: Self.noCalls) == "none")
        #expect(label.readAt == (0...12).map { Self.pollInterval * $0 })
        #expect(label.readAt.last == .seconds(3))
        #expect(label.waits == Array(repeating: Self.pollInterval, count: 12))
    }

    /// A reading that takes long leaves the limit where it is: none begins after three seconds. With readings of
    /// 800 ms the third ends at 2.9 s, and one more would begin at 3.15 s.
    @Test(arguments: [
        (Duration.seconds(1), [Duration.zero, .milliseconds(1250), .milliseconds(2500)]),
        (Duration.milliseconds(800), [Duration.zero, .milliseconds(1050), .milliseconds(2100)]),
    ])
    func noReadingBeginsAfterThreeSeconds(readingTakes: Duration, readAt: [Duration]) async {
        let label = ScriptedLabel(Self.noCalls, readingTakes: readingTakes)
        #expect(await label.outcome(since: Self.noCalls) == "none")
        #expect(label.readAt == readAt)
    }

    @Test func joinsTheCallsOfOneRunOldestFirst() async {
        let label = ScriptedLabel(Self.label(Self.first, Self.second, Self.third))
        #expect(await label.outcome(since: Self.label(Self.first)) == "\(Self.second); \(Self.third)")
    }

    /// Past its limit the log drops its oldest calls and counts them. The count is not part of any call.
    @Test func leavesOutWhatTheLogSaysAboutTheCallsItDropped() async {
        let before = "Tool calls: 1 earlier call not shown; \(Self.first); \(Self.second)"
        let label = ScriptedLabel("Tool calls: 2 earlier calls not shown; \(Self.second); \(Self.third)")
        #expect(await label.outcome(since: before) == Self.third)
    }

    /// The reader gets the label as the app wrote it: with either prefix or none, and untrimmed.
    @Test(arguments: [
        ("Tool calls: none", "Tool calls: succeeded at 3:01:22 PM"),
        ("Last tool call: none", "Last tool call: succeeded at 3:01:22 PM"),
        ("none", "succeeded at 3:01:22 PM"),
        (" Tool calls: none\n", "\tTool calls: succeeded at 3:01:22 PM \n"),
    ])
    func readsTheLabelAsTheAppWroteIt(before: String, now: String) async {
        #expect(await ScriptedLabel(now).outcome(since: before) == "succeeded at 3:01:22 PM")
    }

    /// Text that is not in the kit's format gains nothing, whether it was read before the run or after it.
    @Test(arguments: [
        ("Tool calls: none", "Tool calls: loading"),
        ("Tool calls: loading", "Tool calls: succeeded at 3:01:22 PM"),
        ("", ""),
    ])
    func isNoneWhenTheLabelIsNotInTheKitsFormat(before: String, now: String) async {
        #expect(await ScriptedLabel(now).outcome(since: before) == "none")
    }

    @Test func aLabelThatIsGoneForAReadingIsReadAgain() async {
        let label = ScriptedLabel(nil, nil, Self.label(Self.first))
        #expect(await label.outcome(since: Self.noCalls) == Self.first)
        #expect(label.readAt == (0...2).map { Self.pollInterval * $0 })
    }

    @Test func stopsWhenTheWaitThrows() async {
        await #expect(throws: CancellationError.self) {
            try await ToolCheckOutcome.read(
                since: Self.noCalls, label: { Self.noCalls }, elapsed: { .zero },
                wait: { _ in throw CancellationError() }
            )
        }
    }
}
