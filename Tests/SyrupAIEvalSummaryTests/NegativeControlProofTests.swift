import Foundation
import Testing
@testable import SyrupAIEvalSummary

private let unreachable = "unreachable at 9:50:45 PM [GetCartIntent 0.0 s]"
private let failed = "failed (productId 99999) at 3:01:40 PM"
private let timedOut = "timed out at 21:50:45 [Slow 10.0 s]"
private let succeeded = "succeeded at 11:48:12 AM"
private let unreachableThenSucceeded =
    "unreachable at 9:50:45 PM [GetCartIntent 0.0 s, NSURLErrorDomain -1003]; succeeded at 9:50:47 PM [GetCartIntent 0.3 s]"
private let noCalls = "none"
private let notInTheKitsFormat = "tool outcome missing"
/// A line cut off after " at ": not in the kit's format as written, but one succeeded call once it is trimmed.
private let cutOff = "succeeded at 3:01:22 PM; failed at "

private let asExpected = "Reply check failed in 2 of 2 complete runs: as expected."
private let noCallFailed = ": as expected, but no tool call failed. If the switch was meant to make the tool fail, it didn't;"
    + " if it only changes the answer, this is what it should show."
private let cannotBeTrusted = "the checks can't be trusted."
private let switchDidNotBreakTheTool = "\(cannotBeTrusted) The switch didn't break the tool; check that the app reads it and that the build compiles it in."

/// A run whose reply check failed, as every run of a working negative control does.
private func run(
    _ outcome: String?, siriCalled: Bool? = true, reply replyPassed: Bool = false, incomplete: Bool = false
) -> EvalRun {
    EvalRun(
        toolCalls: siriCalled.map { ["GetCartIntent": $0] } ?? [:], reply: "r", intentsPassed: siriCalled ?? true,
        replyPassed: replyPassed, incomplete: incomplete, outcome: outcome
    )
}

private func control(_ runs: [EvalRun]) -> EvalReport {
    EvalReport(name: EvaluationKind.negativeControl.tag("Cart with a bad host"), runs: runs)
}

private func verdict(_ report: EvalReport) -> String {
    let line = SummaryFormatter.text([report]).split(separator: "\n").map(String.init)[1]
    return String(line.dropFirst("  Negative control: passes when the reply check fails. ".count))
}

private func statuses(_ report: EvalReport) -> [Int32] {
    FailOn.allCases.map { ExitPolicy.status(for: [report], failOn: $0) }
}

struct NegativeControlProofTests {
    static let controlsWithAFailedCall: [([EvalRun], String)] = [
        (
            [run(unreachable), run(unreachable)],
            "Reply check failed in 2 of 2 complete runs, and the tool ran and failed (unreachable) in 2 of them: as expected."
        ),
        (
            [run(timedOut), run(noCalls, siriCalled: false)],
            "Reply check failed in 2 of 2 complete runs, and the tool ran and failed (timed out) in 1 of them: as expected."
        ),
        (
            [run(unreachable), run(failed), run(succeeded), run(unreachable)],
            "Reply check failed in 4 of 4 complete runs, and the tool ran and failed (unreachable, failed) in 3 of them: as expected."
        ),
        (
            [run(unreachableThenSucceeded), run(notInTheKitsFormat), run(nil)],
            "Reply check failed in 3 of 3 complete runs, and the tool ran and failed (unreachable) in 1 of them: as expected."
        ),
        (
            [run("Tool calls: \(failed)"), run("Last tool call: \(succeeded)"), run(unreachable, incomplete: true)],
            "Reply check failed in 2 of 2 complete runs, and the tool ran and failed (failed) in 1 of them: as expected."
        ),
    ]

    @Test func aRunThatDidNotStartIsNamedInTheVerdictItOverrides() {
        let report = control([run(unreachable), .didNotStart(error: "timed out"), run(unreachable)])
        #expect(verdict(report) == "Reply check failed in 2 of 2 complete runs, and the tool ran and failed (unreachable) in 2"
            + " of them: as expected. 1 of 3 runs did not start, which counts as a failure.")
        #expect(statuses(report) == [1, 1])
    }

    @Test(arguments: controlsWithAFailedCall)
    func aCallThatFailedInAReadableCompleteRunIsTheProof(runs: [EvalRun], expected: String) {
        let report = control(runs)
        #expect(verdict(report) == expected)
        #expect(report.controlProof == .toolFailed)
        #expect(statuses(report) == [0, 0])
    }

    static let controlsWithNoCall: [([EvalRun], String)] = [
        (
            [run(noCalls, siriCalled: false), run(noCalls, siriCalled: false)],
            "Reply check failed in 2 of 2 complete runs, but no call was recorded by Siri or by SiriTool in 2 of 2 complete runs,"
                + " so it proves nothing."
        ),
        (
            [run(noCalls, siriCalled: nil), run("Tool calls: none\n", siriCalled: nil)],
            "Reply check failed in 2 of 2 complete runs, but no call was recorded by Siri or by SiriTool in 2 of 2 complete runs,"
                + " so it proves nothing."
        ),
        (
            [run(noCalls, siriCalled: false), run(notInTheKitsFormat), run(nil), run(noCalls, siriCalled: false)],
            "Reply check failed in 4 of 4 complete runs, but no call was recorded by Siri or by SiriTool in 2 of 2 complete runs,"
                + " so it proves nothing."
        ),
        (
            [run(noCalls, siriCalled: false), run(unreachable, incomplete: true)],
            "Reply check failed in 1 of 1 complete runs, but no call was recorded by Siri or by SiriTool in 1 of 1 complete runs,"
                + " so it proves nothing."
        ),
    ]

    @Test(arguments: controlsWithNoCall)
    func aControlWithNoCallInAnyReadableCompleteRunProvesNothing(runs: [EvalRun], expected: String) {
        let report = control(runs)
        #expect(verdict(report) == expected)
        #expect(report.controlProof == .toolNeverRan)
        #expect(statuses(report) == [1, 1])
    }

    static let controlsWhoseCallsSucceeded: [[EvalRun]] = [
        [run(succeeded), run(succeeded)],
        [run(noCalls, siriCalled: true), run(noCalls, siriCalled: false)],
        [run(succeeded, siriCalled: false), run(noCalls, siriCalled: false)],
        [run(noCalls, siriCalled: false), run("Tool calls: \(succeeded); \(succeeded)", siriCalled: nil)],
        [run("2 earlier calls not shown; \(succeeded)", siriCalled: false), run(noCalls, siriCalled: false)],
    ]

    @Test(arguments: controlsWhoseCallsSucceeded)
    func aControlWithACallAndNoneThatFailedPassesAndSaysNoCallFailed(runs: [EvalRun]) {
        let report = control(runs)
        #expect(verdict(report) == "Reply check failed in 2 of 2 complete runs" + noCallFailed)
        #expect(report.controlProof == .toolRan)
        #expect(statuses(report) == [0, 0])
    }

    static let controlsWithNothingReadable: [([EvalRun], String, [Int32])] = [
        ([run(nil), run(nil)], asExpected, [0, 0]),
        ([run(notInTheKitsFormat), run("signed out at 8:20:08 AM")], asExpected, [0, 0]),
        ([run(nil, siriCalled: false), run(notInTheKitsFormat, siriCalled: nil)], asExpected, [0, 0]),
        ([run(cutOff), run(cutOff)], asExpected, [0, 0]),
        ([run(noCalls, siriCalled: false, incomplete: true)], "No complete runs, so it proves nothing.", [0, 1]),
        ([run(noCalls, siriCalled: false, incomplete: true), run(nil), run(notInTheKitsFormat)], asExpected, [0, 0]),
        (
            [run(noCalls, siriCalled: false, reply: true, incomplete: true), run(nil)],
            "Reply check failed in 1 of 1 complete runs: as expected.", [1, 0]
        ),
    ]

    @Test(arguments: controlsWithNothingReadable)
    func wordingAndStatusStayAsTheyWereWithNoReadableOutcomeInACompleteRun(
        runs: [EvalRun], expected: String, expectedStatuses: [Int32]
    ) {
        let report = control(runs)
        #expect(verdict(report) == expected)
        #expect(report.controlProof == nil)
        #expect(statuses(report) == expectedStatuses)
    }

    static let controlsWhoseReplyCheckPassed: [([EvalRun], String)] = [
        (
            [run(succeeded, reply: true), run(succeeded)],
            "Reply check failed in 1 of 2 complete runs: \(switchDidNotBreakTheTool)"
        ),
        (
            [run(succeeded, reply: true), run("\(succeeded); \(succeeded)", reply: true)],
            "Reply check failed in 0 of 2 complete runs: \(switchDidNotBreakTheTool)"
        ),
        (
            [run(succeeded, reply: true), run(noCalls), run(nil), run(unreachable, incomplete: true)],
            "Reply check failed in 2 of 3 complete runs: \(switchDidNotBreakTheTool)"
        ),
        ([run(succeeded, reply: true), run(unreachable)], "Reply check failed in 1 of 2 complete runs: \(cannotBeTrusted)"),
        ([run(noCalls, reply: true), run(noCalls)], "Reply check failed in 1 of 2 complete runs: \(cannotBeTrusted)"),
        ([run(nil, reply: true), run(notInTheKitsFormat)], "Reply check failed in 1 of 2 complete runs: \(cannotBeTrusted)"),
    ]

    @Test(arguments: controlsWhoseReplyCheckPassed)
    func aControlWhoseReplyCheckPassedWhileEveryRecordedCallSucceededNamesTheCause(runs: [EvalRun], expected: String) {
        let report = control(runs)
        #expect(verdict(report) == expected)
        #expect(statuses(report) == [1, 1])
    }

    static let proofs: [(EvaluationKind, [EvalRun], ControlProof?)] = [
        (.negativeControl, [run(unreachable)], .toolFailed),
        (.negativeControl, [run(succeeded, reply: true)], .toolRan),
        (.negativeControl, [run(noCalls, siriCalled: false, reply: true)], .toolNeverRan),
        (.negativeControl, [run(cutOff)], nil),
        (.negativeControl, [run(cutOff.trimmingCharacters(in: .whitespaces))], .toolRan),
        (.negativeControl, [], nil),
        (.required, [run(unreachable)], nil),
        (.informational, [run(unreachable)], nil),
    ]

    @Test(arguments: proofs)
    func theProofIsReadFromTheOutcomesOfANegativeControlAsTheyWereRecorded(kind: EvaluationKind, runs: [EvalRun], expected: ControlProof?) {
        #expect(EvalReport(name: kind.tag("Cart"), runs: runs).controlProof == expected)
    }
}

struct NegativeControlProofJSONTests {
    private func object(_ report: EvalReport) throws -> [String: Any] {
        let json = try SummaryFormatter.json([report])
        #expect(try JSONDecoder().decode([EvalReport].self, from: Data(json.utf8)) == [report])
        return try #require((try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [[String: Any]])?.first)
    }

    static let proofKeys: [([EvalRun], String)] = [
        ([run(unreachable)], "toolFailed"),
        ([run(succeeded)], "toolRan"),
        ([run(noCalls, siriCalled: false)], "toolNeverRan"),
    ]

    @Test(arguments: proofKeys)
    func aNegativeControlWithAReadableOutcomeHasItsProof(runs: [EvalRun], expected: String) throws {
        let object = try object(control(runs))
        #expect(object["controlProof"] as? String == expected)
        #expect(Set(object.keys) == ["controlProof", "kind", "name", "runs", "unmatchedOutcomes"])
    }

    static let reportsWithoutProof: [EvalReport] = [
        control([run(nil)]),
        control([run(notInTheKitsFormat)]),
        control([run(noCalls, incomplete: true)]),
        EvalReport(name: "Cart", runs: [run(unreachable)]),
        EvalReport(name: EvaluationKind.informational.tag("Cart"), runs: [run(unreachable)]),
    ]

    @Test(arguments: reportsWithoutProof)
    func theProofIsAbsentWithoutAReadableOutcomeInACompleteRunOfANegativeControl(report: EvalReport) throws {
        #expect(Set(try object(report).keys) == ["kind", "name", "runs", "unmatchedOutcomes"])
    }
}

struct RecordedOutcomeTextTests {
    @Test func anOutcomeIsKeptAsItWasReadAndPrintedWithoutTheWhiteSpaceAroundIt() throws {
        let texts = [cutOff, "\(succeeded)\n", "  \(noCalls)  ", unreachable, "\n"]
        var folder = try ExportFolder()
        defer { folder.remove() }
        for (index, text) in texts.enumerated() {
            try folder.addOutcome(text, at: Double(100 + index))
        }
        try folder.add(.cartNegativeControl, at: 200)
        try folder.writeManifest()

        let reports = try ExportReader.reports(in: folder.url)
        #expect(reports[0].runs.map(\.outcome) == texts)
        let lines = SummaryFormatter.text(reports).split(separator: "\n").map(String.init)
        #expect(lines[1...5].map { $0.split(separator: " | ").first { $0.hasPrefix("outcome:") }.map(String.init) } == [
            "outcome: succeeded at 3:01:22 PM; failed at", "outcome: \(succeeded)", "outcome: \(noCalls)", "outcome: \(unreachable)", "outcome: ",
        ])
    }

    @Test func aLineThatWasCutOffIsNotReadAsACall() throws {
        var folder = try ExportFolder()
        defer { folder.remove() }
        for index in 0..<5 {
            try folder.addOutcome(cutOff, at: Double(100 + index))
        }
        try folder.add(.cartNegativeControl, at: 200)
        try folder.writeManifest()

        let report = try #require(try ExportReader.reports(in: folder.url).first)
        #expect(control(report.runs).controlProof == nil)
        #expect(verdict(control(report.runs)) == "Reply check failed in 4 of 4 complete runs: as expected.")
    }

    @Test func unmatchedOutcomesArePrintedWithoutTheWhiteSpaceAroundThem() throws {
        var folder = try ExportFolder()
        defer { folder.remove() }
        try folder.addOutcome("\(succeeded)\n", at: 100)
        try folder.addOutcome(" \(noCalls)\n", at: 101)
        try folder.add(.cartNegativeControl, at: 200)
        try folder.writeManifest()

        let reports = try ExportReader.reports(in: folder.url)
        #expect(reports[0].unmatchedOutcomes == ["\(succeeded)\n", " \(noCalls)\n"])
        let lines = SummaryFormatter.text(reports).split(separator: "\n").map(String.init)
        #expect(lines[6] == "  Outcomes not matched to runs: \(succeeded); \(noCalls)")
    }
}

private let expectedTool = "GetOrderStatusIntent"
private let spotlightLine = " Siri likely answered from the Spotlight index; index only what identifies a record."
private let anotherToolLine = "  Expected call not recorded, but a tool of the app ran: another tool may have answered, or the call came in another turn."

/// A complete run whose reply was right although Siri's trace shows no call of the expected tool.
private func rightReplyWithoutTheCall(_ outcome: String?) -> EvalRun {
    EvalRun(
        toolCalls: [expectedTool: false], reply: "Your shoes arrive today.", intentsPassed: false, replyPassed: true,
        incomplete: false, outcome: outcome
    )
}

private let calledAndRight = EvalRun(
    toolCalls: [expectedTool: true], reply: "Your shoes arrive today.", intentsPassed: true, replyPassed: true,
    incomplete: false, outcome: succeeded
)

struct ExpectedCallNotRecordedTests {
    private func lines(_ kind: EvaluationKind, _ runs: [EvalRun]) -> [String] {
        SummaryFormatter.text([EvalReport(name: kind.tag("Order status"), runs: runs)]).split(separator: "\n").map(String.init)
    }

    @Test func aRequiredEvaluationKeepsTheSpotlightLineOnlyForRunsWithNoLoggedCall() {
        let runs = [nil, noCalls, notInTheKitsFormat, succeeded, unreachable].map(rightReplyWithoutTheCall) + [calledAndRight]
        let lines = lines(.required, runs)
        #expect(lines[1...6].map { String($0.split(separator: " | ").last ?? "") } == [
            "answered without calling the tool",
            "answered without calling the tool",
            "answered without calling the tool",
            "expected call not recorded, but a tool of the app ran",
            "expected call not recorded, but a tool of the app ran",
            "outcome: \(succeeded)",
        ])
        #expect(Array(lines[7...]) == [
            "  Answered without calling the tool: 3 of 6 complete runs." + spotlightLine,
            anotherToolLine,
            "  Apple pass rate: 17%",
            "  Real pass rate: 17% (1 of 6 complete runs)",
        ])
    }

    @Test func noSpotlightLineIsLeftWhenEveryRunLoggedACall() {
        let lines = lines(.required, [rightReplyWithoutTheCall(succeeded), rightReplyWithoutTheCall(failed)])
        #expect(Array(lines[3...]) == [anotherToolLine, "  Apple pass rate: 0%", "  Real pass rate: 0% (0 of 2 complete runs)"])
    }

    @Test(arguments: [EvaluationKind.informational, .negativeControl])
    func theOtherKindsKeepTheSpotlightLine(kind: EvaluationKind) {
        let lines = lines(kind, [rightReplyWithoutTheCall(succeeded), rightReplyWithoutTheCall(nil)])
        #expect(lines[2].split(separator: " | ").suffix(2).map(String.init) == [
            "outcome: \(succeeded)", "answered without calling the tool",
        ])
        #expect(lines[4] == "  Answered without calling the tool: 2 of 2 complete runs." + spotlightLine)
        #expect(!lines.contains(anotherToolLine))
    }

    @Test(arguments: FailOn.allCases)
    func theExitStatusIsUnchanged(failOn: FailOn) {
        let logged = EvalReport(name: "Order status", runs: [rightReplyWithoutTheCall(succeeded), calledAndRight])
        let notLogged = EvalReport(name: "Order status", runs: [rightReplyWithoutTheCall(nil), calledAndRight])
        #expect(ExitPolicy.status(for: [logged], failOn: failOn) == 1)
        #expect(ExitPolicy.status(for: [notLogged], failOn: failOn) == 1)
    }
}
