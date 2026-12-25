import Foundation
import Testing
@testable import SyrupAIEvalSummary

private let harnessError = "The operation couldn\u{2019}t be completed. (SyrupAIEvalKit.HarnessError error 0.)"
private let noErrorRecorded = "no error was recorded"
private let notStarted = EvalRun.didNotStart(error: harnessError)
private let cartReply = "From Siri Spike: Your cart has 4 products, $13,037.88: Blue Frock, Generic Motorcycle, iPhone 6, Baseball Ball."

private func started(reply replyPassed: Bool = true, intents intentsPassed: Bool = true, incomplete: Bool = false) -> EvalRun {
    EvalRun(toolCalls: ["GetCartIntent": intentsPassed], reply: "r", intentsPassed: intentsPassed, replyPassed: replyPassed, incomplete: incomplete)
}

private func report(_ kind: EvaluationKind, _ runs: [EvalRun], failure: String? = nil) -> EvalReport {
    EvalReport(name: kind.tag("Cart"), runs: runs, failure: failure)
}

private func report(_ runs: [EvalRun], failure: String? = nil) -> EvalReport {
    report(.required, runs, failure: failure)
}

private func lines(_ report: EvalReport) -> [String] {
    SummaryFormatter.text([report]).split(separator: "\n").map(String.init)
}

/// A result file whose rows are the given JSON objects.
private func parse(rows: [String]) throws -> EvalReport {
    let directory = try makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = directory.appending(path: "rows.xcevalresult")
    try Data(#"{"evaluationID":"Rows","results":[\#(rows.joined(separator: ","))]}"#.utf8).write(to: url)
    return try EvalResultParser.parse(contentsOf: url)
}

private let ignored = #"{"kind":"ignore","rationale":"No inference was produced for this sample, so the metric was not evaluated.","value":null}"#
private let startedRow = #"{"Intents":{"kind":"pass"},"Siri Response":{"kind":"pass"},"Response":{"value":"{\"Turn 1\":{\"2 · Siri Response\":\"\\\"Done.\\\"\"}}"}}"#

struct DidNotStartParserTests {
    @Test func everyRowOfARunWhoseAppNeverBecameReadyDidNotStart() throws {
        let report = try Fixture.cartDidNotStart.report()
        #expect(report.name == "Cart contents when the app never became ready, repeated")
        #expect(report.runs == Array(repeating: notStarted, count: 5))
    }

    @Test func aRowThatDidNotStartSitsAmongTheRowsThatDid() throws {
        let runs = try Fixture.cartOneDidNotStart.report().runs
        let passing = EvalRun(toolCalls: ["GetCartIntent": true], reply: cartReply, intentsPassed: true, replyPassed: true, incomplete: false)
        #expect(runs == [passing, passing, passing, notStarted, passing])
    }

    @Test(arguments: [
        (#"{"Response":null,"SubjectInferenceError":"The app crashed."}"#, "The app crashed."),
        (#"{"Response":null}"#, noErrorRecorded),
        (#"{"Response":null,"SubjectInferenceError":null}"#, noErrorRecorded),
        (#"{"Response":null,"SubjectInferenceError":"  "}"#, noErrorRecorded),
        (#"{"Response":null,"SubjectInferenceError":{"code":7}}"#, noErrorRecorded),
        (#"{"SubjectInferenceError":"Siri was not reached."}"#, "Siri was not reached."),
        (#"{"Intents":{"kind":"pass"},"Siri Response":{"kind":"pass"},"Response":{"value":"{}"},"SubjectInferenceError":"Stopped."}"#, "Stopped."),
        (#"{"Intents":{"kind":"pass"},"Siri Response":{"kind":"pass"},"Response":{"value":"{}"},"SubjectInferenceError":""}"#, noErrorRecorded),
        (#"{"Intents":{"kind":"pass"},"Siri Response":{"kind":"pass"},"Response":{"value":"{}"},"SubjectInferenceError":{"code":7}}"#, noErrorRecorded),
        (#"{"Intents":\#(ignored),"Siri Response":\#(ignored),"Response":null,"SubjectInferenceError":"Not ready."}"#, "Not ready."),
    ])
    func aRowWithANullResponseOrAnErrorDidNotStart(row: String, error: String) throws {
        #expect(try parse(rows: [row, startedRow]).runs.map(\.error) == [error, nil])
    }

    @Test func ignoreNeverCountsAsAPassInARowThatDidNotStart() throws {
        let run = try #require(try parse(rows: [#"{"Intents":\#(ignored),"Siri Response":\#(ignored),"Response":null}"#]).runs.first)
        #expect(!run.intentsPassed)
        #expect(!run.replyPassed)
        #expect(!run.passed)
    }
}

struct DidNotStartStateTests {
    @Test func isNeitherCompleteNorCutShort() {
        #expect(!notStarted.started)
        #expect(!notStarted.complete)
        #expect(!notStarted.incomplete)
        #expect(!notStarted.passed)
        #expect(!notStarted.answeredWithoutTool)
    }

    @Test func noCheckOfItCountsEvenWhenTheFileScoredItAsAPass() {
        let run = EvalRun(toolCalls: ["GetCartIntent": false], reply: nil, intentsPassed: true, replyPassed: true, incomplete: false, error: harnessError)
        #expect(!run.passed)
        #expect(!run.answeredWithoutTool)
    }

    @Test func isLeftOutOfTheRealPassRateAndOfTheCompleteRunCount() {
        let report = report([started(), started(), started(), notStarted, started()])
        #expect(report.completeRunCount == 4)
        #expect(report.didNotStartCount == 1)
        #expect(report.realPassRate == 1)
        #expect(report.applePassRate == 0.8)
    }

    @Test func leavesNoRealPassRateWhenNoRunStarted() {
        let report = report([notStarted, notStarted])
        #expect(report.completeRunCount == 0)
        #expect(report.didNotStartCount == 2)
        #expect(report.realPassRate == nil)
        #expect(report.applePassRate == 0)
    }

    @Test func neverCountsAsAFailedReplyCheck() {
        #expect(report(.negativeControl, [started(reply: false), notStarted, notStarted]).replyFailedCompleteCount == 1)
    }
}

struct DidNotStartFormatterTests {
    @Test func printsTheErrorAndNoneOfTheCheckFields() {
        #expect(lines(report([started(), notStarted])) == [
            "Cart",
            "  Run 1: GetCartIntent: yes | reply: \"r\" | intents check: pass | reply check: pass",
            "  Run 2: did not start: \(harnessError)",
            "  Apple pass rate: 50%",
            "  Real pass rate: 100% (1 of 1 complete runs; 1 did not start)",
        ])
    }

    @Test func anErrorOnSeveralLinesStaysOnTheRunsLine() {
        let run = EvalRun.didNotStart(error: "The app crashed.\n  Thread 0 crashed.\n")
        #expect(lines(report([run]))[1] == "  Run 1: did not start: The app crashed. Thread 0 crashed.")
    }

    @Test(arguments: [
        ([started(), started(), started(), notStarted, started()], "  Real pass rate: 100% (4 of 4 complete runs; 1 did not start)"),
        ([started(), started(reply: false), notStarted, notStarted], "  Real pass rate: 50% (1 of 2 complete runs; 2 did not start)"),
        ([notStarted, notStarted, notStarted, notStarted, notStarted], "  Real pass rate: n/a (no complete runs; 5 did not start)"),
        ([started(incomplete: true), notStarted], "  Real pass rate: n/a (no complete runs; 1 did not start)"),
    ])
    func realPassRateLeavesItOutAndSaysHowManyDidNotStart(runs: [EvalRun], expected: String) {
        #expect(lines(report(runs)).last == expected)
    }

    @Test func aFileWithOneRowThatDidNotStartIsSummarized() throws {
        let passing = "GetCartIntent: yes | reply: \"\(cartReply)\" | intents check: pass | reply check: pass"
        #expect(lines(try Fixture.cartOneDidNotStart.report()) == [
            "Cart contents with one run that did not start, repeated",
            "  Run 1: \(passing)",
            "  Run 2: \(passing)",
            "  Run 3: \(passing)",
            "  Run 4: did not start: \(harnessError)",
            "  Run 5: \(passing)",
            "  Apple pass rate: 80%",
            "  Real pass rate: 100% (4 of 4 complete runs; 1 did not start)",
        ])
    }

    @Test func theTestsFailureMessagesArePrintedOnceUnderTheEvaluation() {
        let failure = "Issue recorded: com.example.sirispike crashed at launch; Expectation failed: mean == 1.0"
        #expect(lines(report([notStarted, notStarted], failure: failure)) == [
            "Cart",
            "  Run 1: did not start: \(harnessError)",
            "  Run 2: did not start: \(harnessError)",
            "  Test failures: \(failure)",
            "  Apple pass rate: 0%",
            "  Real pass rate: n/a (no complete runs; 2 did not start)",
        ])
    }

    @Test(arguments: [
        ([notStarted, notStarted], "2 of 2 runs did not start, so it proves nothing."),
        (
            [notStarted, started(reply: false, incomplete: true), started(reply: false, incomplete: true)],
            "1 of 3 runs did not start, so it proves nothing."
        ),
        ([started(reply: false, incomplete: true)], "No complete runs, so it proves nothing."),
        (
            [notStarted, started(reply: false)],
            "Reply check failed in 1 of 1 complete runs: as expected. 1 of 2 runs did not start, which counts as a failure."
        ),
        (
            [notStarted, started(reply: true), started(reply: false)],
            "Reply check failed in 1 of 2 complete runs: the checks can't be trusted. 1 of 3 runs did not start, which counts as a failure."
        ),
    ])
    func aNegativeControlSaysHowManyOfItsRunsDidNotStart(runs: [EvalRun], verdict: String) {
        #expect(lines(report(.negativeControl, runs))[1] == "  Negative control: passes when the reply check fails. \(verdict)")
    }
}

struct DidNotStartExitPolicyTests {
    @Test(arguments: [
        (EvaluationKind.required, [started(), notStarted]),
        (.required, [notStarted]),
        (.negativeControl, [started(reply: false), notStarted]),
        (.negativeControl, [notStarted]),
    ], FailOn.allCases)
    func aRequiredOrNegativeControlEvaluationWithARunThatDidNotStartFails(evaluation: (EvaluationKind, [EvalRun]), failOn: FailOn) {
        let reports = [report(.required, [started()]), report(evaluation.0, evaluation.1)]
        #expect(ExitPolicy.status(for: reports, failOn: failOn) == 1)
    }

    @Test(arguments: FailOn.allCases)
    func anInformationalEvaluationStaysUncounted(failOn: FailOn) {
        let reports = [report(.required, [started()]), report(.informational, [started(), notStarted]), report(.informational, [notStarted])]
        #expect(ExitPolicy.status(for: reports, failOn: failOn) == 0)
    }

    @Test(arguments: [
        [report(.informational, [notStarted, notStarted])],
        [report(.informational, [notStarted]), report(.informational, [])],
        [report(.informational, [])],
        [],
    ], FailOn.allCases)
    func theStatusIsTwoWhenItWouldBeZeroAndNoRunInTheBundleStarted(reports: [EvalReport], failOn: FailOn) {
        #expect(ExitPolicy.status(for: reports, failOn: failOn) == 2)
    }

    @Test(arguments: FailOn.allCases)
    func aRunThatWasCutShortDidStart(failOn: FailOn) {
        let reports = [report(.informational, [notStarted]), report(.informational, [started(incomplete: true)])]
        #expect(ExitPolicy.status(for: reports, failOn: failOn) == 0)
    }

    @Test(arguments: FailOn.allCases)
    func aFailureIsStillOneWhenNoRunStarted(failOn: FailOn) {
        let reports = [report(.informational, [notStarted]), report(.required, [notStarted])]
        #expect(ExitPolicy.status(for: reports, failOn: failOn) == 1)
    }

    @Test(arguments: [
        (Fixture.cartDidNotStart, FailOn.any, Int32(1)),
        (.cartDidNotStart, .real, 1),
        (.cartOneDidNotStart, .any, 1),
        (.cartOneDidNotStart, .real, 1),
    ])
    func aFileWithRowsThatDidNotStartFails(fixture: Fixture, failOn: FailOn, expected: Int32) throws {
        #expect(ExitPolicy.status(for: [try fixture.report()], failOn: failOn) == expected)
    }
}

struct DidNotStartOutcomePairingTests {
    static let outcomes = (1...9).map { "succeeded at 9:0\($0):00 AM [GetCartIntent 0.4 s]" }

    @Test func outcomesArePairedInTimeOrderWithTheRowsThatStarted() throws {
        var folder = try ExportFolder()
        defer { folder.remove() }
        for (index, outcome) in Self.outcomes.prefix(4).enumerated().reversed() {
            try folder.addOutcome(outcome, at: Double(100 + index))
        }
        try folder.add(.cartOneDidNotStart, at: 200)
        try folder.writeManifest()

        let report = try #require(try ExportReader.reports(in: folder.url).first)
        #expect(report.runs.map(\.outcome) == [Self.outcomes[0], Self.outcomes[1], Self.outcomes[2], nil, Self.outcomes[3]])
        #expect(report.unmatchedOutcomes == [])
    }

    @Test(arguments: [3, 5])
    func outcomesAreUnmatchedWhenTheirCountDiffersFromTheRowsThatStarted(count: Int) throws {
        var folder = try ExportFolder()
        defer { folder.remove() }
        for (index, outcome) in Self.outcomes.prefix(count).enumerated() {
            try folder.addOutcome(outcome, at: Double(100 + index))
        }
        try folder.add(.cartOneDidNotStart, at: 200)
        try folder.writeManifest()

        let report = try #require(try ExportReader.reports(in: folder.url).first)
        #expect(report.runs.map(\.outcome) == [nil, nil, nil, nil, nil])
        #expect(report.unmatchedOutcomes == Array(Self.outcomes.prefix(count)))
    }

    @Test func outcomesOfATestWithTwoEvaluationsArePairedWithTheRowsOfBoth() throws {
        var folder = try ExportFolder()
        defer { folder.remove() }
        for (index, outcome) in Self.outcomes.enumerated() {
            try folder.addOutcome(outcome, at: Double(index < 4 ? 100 + index : 300 + index))
        }
        try folder.add(.cartOneDidNotStart, at: 200)
        try folder.add(.cartAllPass, at: 400)
        try folder.writeManifest()

        let reports = try ExportReader.reports(in: folder.url)
        #expect(reports.map(\.runs.count) == [5, 5])
        #expect(reports[0].runs.map(\.outcome) == [Self.outcomes[0], Self.outcomes[1], Self.outcomes[2], nil, Self.outcomes[3]])
        #expect(reports[1].runs.map(\.outcome) == Array(Self.outcomes[4...]))
        #expect(reports.map(\.unmatchedOutcomes) == [[], []])
    }

    @Test func noRunOfAFileThatDidNotStartTakesAnOutcome() throws {
        var folder = try ExportFolder()
        defer { folder.remove() }
        try folder.add(.cartDidNotStart, at: 200)
        try folder.writeManifest()

        let report = try #require(try ExportReader.reports(in: folder.url).first)
        #expect(report.runs.map(\.outcome) == [nil, nil, nil, nil, nil])
        #expect(report.unmatchedOutcomes == [])
    }
}

struct DidNotStartJSONTests {
    private func objects(_ reports: [EvalReport]) throws -> [[String: Any]] {
        try #require(try JSONSerialization.jsonObject(with: Data(try SummaryFormatter.json(reports).utf8)) as? [[String: Any]])
    }

    @Test func aRunThatDidNotStartHasItsErrorAndIsNotIncomplete() throws {
        let reports = [report([notStarted, started()])]
        let runs = try #require(try objects(reports).first?["runs"] as? [[String: Any]])
        #expect(runs[0]["error"] as? String == harnessError)
        #expect(runs[0]["incomplete"] as? Bool == false)
        #expect(Set(runs[0].keys) == ["error", "incomplete", "intentsPassed", "replyPassed", "toolCalls"])
        #expect(Set(runs[1].keys) == ["incomplete", "intentsPassed", "reply", "replyPassed", "toolCalls"])
        #expect(try JSONDecoder().decode([EvalReport].self, from: Data(try SummaryFormatter.json(reports).utf8)) == reports)
    }

    @Test func aReportHasItsFailureOnlyWhenThereIsOne() throws {
        let failure = "Issue recorded: com.example.sirispike crashed at launch"
        let reports = [report([notStarted], failure: failure), report([started()])]
        let objects = try objects(reports)
        #expect(objects[0]["failure"] as? String == failure)
        #expect(Set(objects[0].keys) == ["failure", "kind", "name", "runs", "unmatchedOutcomes"])
        #expect(Set(objects[1].keys) == ["kind", "name", "runs", "unmatchedOutcomes"])
        #expect(try JSONDecoder().decode([EvalReport].self, from: Data(try SummaryFormatter.json(reports).utf8)) == reports)
    }

    @Test func theFilesWithRowsThatDidNotStartRoundTrip() throws {
        let reports = [try Fixture.cartDidNotStart.report(), try Fixture.cartOneDidNotStart.report()]
        let json = try SummaryFormatter.json(reports)
        #expect(try JSONDecoder().decode([EvalReport].self, from: Data(json.utf8)) == reports)
        let errors = try objects(reports).map { ($0["runs"] as? [[String: Any]] ?? []).map { $0["error"] as? String } }
        #expect(errors == [Array(repeating: harnessError, count: 5), [nil, nil, nil, harnessError, nil]])
    }
}
