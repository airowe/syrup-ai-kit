import Foundation
import Testing
@testable import SyrupAIEvalSummary

private let noTestFailed = Data(#"{"testNodes":[]}"#.utf8)
private let timedOut = "Issue recorded: Timed out while enabling automation mode."
private let stoppedLine = "Evals/stops(): failed, and no evaluation result shows why (a tool check, an evaluation that stopped before Siri"
    + " answered, or another check in the test)."
    + " Issue recorded: Timed out while enabling automation mode. Counts as a failure."
private let checkLine = "Evals/check(): failed, and no evaluation result shows why (a tool check, an evaluation that stopped before Siri"
    + " answered, or another check in the test)."
    + " No failure message was recorded. Counts as a failure."
private let repetitionNote = "Repetitions are not told apart: this bundle ran tests more than once, so a test's results and failure messages"
    + " cover all of its repetitions, and a repetition that failed for another reason is not listed when an evaluation of the test failed too."

private func testResultsNotRead(_ bundle: String) -> String {
    "Couldn't read the test results of \(bundle), so tests whose failure no evaluation result shows are not listed"
        + " and failure messages are not shown"
}

/// What `xcresulttool get test-results tests` prints for a suite in which the tests named failed.
private func testResults(failed tests: [(name: String, message: String?)]) -> Data {
    let cases = tests.map { test in
        let message = test.message.map { #"{"nodeType":"Failure Message","name":"\#($0)"}"# } ?? ""
        return #"{"nodeType":"Test Case","name":"\#(test.name)","nodeIdentifier":"Evals/\#(test.name)","result":"Failed","children":[\#(message)]}"#
    }
    return Data(#"{"testNodes":[{"nodeType":"Test Suite","name":"Evals","children":[\#(cases.joined(separator: ","))]}]}"#.utf8)
}

private let stopsFailed = testResults(failed: [("stops()", timedOut)])

/// Stands in for `xcresulttool`: "exports" what `export` holds, and answers with `testResults`, for that bundle only.
private func tool(for export: Export, exportStatus: Int32 = 0, testResults: Data?) -> ResultBundleTool {
    let exported = export.url
    return ResultBundleTool(
        exportAttachments: { bundle, folder in
            guard bundle == exported.path else { return -2 }
            guard exportStatus == 0 else { return exportStatus }
            for file in (try? FileManager.default.contentsOfDirectory(at: exported, includingPropertiesForKeys: nil)) ?? [] {
                try? FileManager.default.copyItem(at: file, to: folder.appending(path: file.lastPathComponent))
            }
            return 0
        },
        testResults: { bundle in bundle == exported.path ? testResults : nil }
    )
}

private let toolThatMustNotRun = ResultBundleTool(
    exportAttachments: { _, _ in
        Issue.record("the attachments were exported")
        return 0
    },
    testResults: { _ in
        Issue.record("the test results were read")
        return nil
    }
)

/// Runs the command on `export` as its result bundle, and checks that it leaves nothing behind.
private func run(_ arguments: [String] = [], on export: Export, with tool: ResultBundleTool) throws -> CommandResult {
    let temporary = try makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(at: temporary) }
    let command = try #require(SummarizeCommand(arguments: [export.url.path] + arguments))
    let result = command.run(with: tool, temporaryDirectory: temporary)
    #expect(try FileManager.default.contentsOfDirectory(atPath: temporary.path) == [])
    return result
}

private func cartExport() throws -> Export {
    var export = try Export()
    try export.addTest("Evals/cart()", [.outcome("succeeded at 9:01:00 AM [GetCartIntent 0.4 s]"), .result(.cartAllPass)])
    try export.addTest("Evals/order()", [.result(.orderOneIncomplete)])
    try export.writeManifest()
    return export
}

struct SummarizeCommandArgumentsTests {
    static let accepted: [([String], Bool, FailOn)] = [
        (["run.xcresult"], false, .any),
        (["run.xcresult", "--json"], true, .any),
        (["run.xcresult", "--fail-on", "real"], false, .real),
        (["run.xcresult", "--fail-on", "any", "--json"], true, .any),
        (["run.xcresult", "--fail-on", "any", "--fail-on", "real"], false, .real),
    ]

    @Test(arguments: accepted)
    func readsThePathAndTheOptions(arguments: [String], json: Bool, failOn: FailOn) throws {
        let command = try #require(SummarizeCommand(arguments: arguments))
        #expect(command.path == "run.xcresult")
        #expect(command.json == json)
        #expect(command.failOn == failOn)
    }

    @Test(arguments: [
        [],
        ["run.xcresult", "--fail-on"],
        ["run.xcresult", "--fail-on", "sometimes"],
        ["run.xcresult", "--verbose"],
        ["run.xcresult", "other.xcresult"],
    ])
    func rejectsArgumentsThatAreNotItsOwn(arguments: [String]) {
        #expect(SummarizeCommand(arguments: arguments) == nil)
    }

    @Test func saysHowItIsUsed() {
        #expect(SummarizeCommand.name == "summarize")
        #expect(SummarizeCommand.usage == "summarize <path.xcresult> [--json] [--fail-on any|real]")
    }
}

struct SummarizeCommandTests {
    @Test(arguments: FailOn.allCases)
    func aBundleWithoutFailedTestsIsSummarizedAsBefore(failOn: FailOn) throws {
        let export = try cartExport()
        defer { export.remove() }
        let reports = try ExportReader.reports(in: export.url)

        let result = try run(["--fail-on", failOn.rawValue], on: export, with: tool(for: export, testResults: noTestFailed))
        #expect(result == CommandResult(output: SummaryFormatter.text(reports), status: failOn == .any ? 1 : 0))
        #expect(reports.map(\.name) == ["Cart contents from the demo API, repeated", "Trail running shoes status, repeated"])
    }

    @Test func jsonIsTheArrayOfReportsAndALineBreak() throws {
        let export = try cartExport()
        defer { export.remove() }
        let reports = try ExportReader.reports(in: export.url)

        let result = try run(["--json"], on: export, with: tool(for: export, testResults: noTestFailed))
        #expect(result == CommandResult(output: try SummaryFormatter.json(reports) + "\n", status: 1))
        #expect(try JSONDecoder().decode([EvalReport].self, from: Data(result.output.utf8)) == reports)
    }

    @Test(arguments: FailOn.allCases)
    func aFailedTestWithNoEvaluationResultIsPrintedAndFails(failOn: FailOn) throws {
        var export = try Export()
        defer { export.remove() }
        try export.addTest("Evals/cart()", [.result(.cartAllPass)])
        try export.addTest("Evals/stops()", [.outcome("none")])
        try export.writeManifest()
        let cart = SummaryFormatter.text([try Fixture.cartAllPass.report()])

        let passing = try run(["--fail-on", failOn.rawValue], on: export, with: tool(for: export, testResults: noTestFailed))
        #expect(passing == CommandResult(output: cart, status: 0))
        let failing = try run(["--fail-on", failOn.rawValue], on: export, with: tool(for: export, testResults: stopsFailed))
        #expect(failing == CommandResult(output: cart + "\n" + stoppedLine + "\n", status: 1))
    }

    @Test(arguments: FailOn.allCases)
    func theStatusStaysTwoWhenNothingHasAResultAndEachFailedTestIsPrinted(failOn: FailOn) throws {
        var export = try Export()
        defer { export.remove() }
        try export.addTest("Evals/stops()", [.outcome("none"), .other(name: "xctest.ips")])
        try export.writeManifest()
        let failed = testResults(failed: [("stops()", timedOut), ("check()", nil)])

        let result = try run(["--fail-on", failOn.rawValue], on: export, with: tool(for: export, testResults: failed))
        #expect(result == CommandResult(
            output: stoppedLine + "\n\n" + checkLine + "\n",
            errors: ["No Siri evaluation results found in \(export.url.path)"], status: 2
        ))
    }

    @Test func jsonHoldsTheFailedTestsWhenNothingHasAResult() throws {
        let export = try Export()
        defer { export.remove() }
        try export.writeManifest()

        let result = try run(["--json"], on: export, with: tool(for: export, testResults: stopsFailed))
        #expect(result.errors == ["No Siri evaluation results found in \(export.url.path)"])
        #expect(result.status == 2)
        #expect(try JSONDecoder().decode([EvalReport].self, from: Data(result.output.utf8)) == [
            EvalReport(name: "Evals/stops()", runs: [], failure: "Issue recorded: Timed out while enabling automation mode"),
        ])
    }

    @Test(arguments: [[], ["--json"]])
    func aBundleWithNoResultAndNoFailedTestPrintsNothing(arguments: [String]) throws {
        var export = try Export()
        defer { export.remove() }
        try export.addTest("Evals/notes()", [.other(name: "notes.txt")])
        try export.writeManifest()

        let result = try run(arguments, on: export, with: tool(for: export, testResults: noTestFailed))
        #expect(result == CommandResult(errors: ["No Siri evaluation results found in \(export.url.path)"], status: 2))
    }

    @Test(arguments: [nil, Data("xcresulttool: error".utf8), Data("[]".utf8)])
    func testResultsThatCannotBeReadAreReportedAndTheSummaryIsAsBefore(testResults: Data?) throws {
        let export = try cartExport()
        defer { export.remove() }
        let reports = try ExportReader.reports(in: export.url)

        let result = try run(on: export, with: tool(for: export, testResults: testResults))
        #expect(result == CommandResult(
            output: SummaryFormatter.text(reports),
            errors: [testResultsNotRead(export.url.path)],
            status: 1
        ))
    }

    @Test func aBundleWithNoResultWhoseTestResultsCannotBeReadIsAsBefore() throws {
        let export = try Export()
        defer { export.remove() }
        try export.writeManifest()

        let result = try run(on: export, with: tool(for: export, testResults: nil))
        #expect(result == CommandResult(
            errors: [
                testResultsNotRead(export.url.path),
                "No Siri evaluation results found in \(export.url.path)",
            ],
            status: 2
        ))
    }

    @Test func aRunThatDidNotStartNoLongerStopsTheSummary() throws {
        var export = try Export()
        defer { export.remove() }
        try export.addTest("Evals/cart()", [.result(.cartAllPass)])
        try export.addTest("Evals/neverReady()", [.result(.cartDidNotStart)])
        try export.writeManifest()
        let failed = testResults(failed: [("neverReady()", "Issue recorded: The app never became ready.")])
        let reports = try ExportReader.summary(in: export.url, failedTests: try #require(TestResultsParser.failedTests(in: failed))).reports

        let result = try run(on: export, with: tool(for: export, testResults: failed))
        #expect(result == CommandResult(output: SummaryFormatter.text(reports), status: 1))
        #expect(result.output.split(separator: "\n").suffix(4).map(String.init) == [
            "  Run 5: did not start: The operation couldn’t be completed. (SyrupAIEvalKit.HarnessError error 0.)",
            "  Test failures: Issue recorded: The app never became ready",
            "  Apple pass rate: 0%",
            "  Real pass rate: n/a (no complete runs; 5 did not start)",
        ])
    }

    @Test(arguments: FailOn.allCases)
    func theStatusIsTwoWhenOnlyInformationalEvaluationsRanAndNoneStarted(failOn: FailOn) throws {
        var export = try Export()
        defer { export.remove() }
        let name = EvaluationKind.informational.tag("Cart contents when the app never became ready")
        try export.addTest("Evals/neverReady()", [.resultNamed(.cartDidNotStart, evaluation: name)])
        try export.writeManifest()
        let reports = try ExportReader.reports(in: export.url)

        let result = try run(["--fail-on", failOn.rawValue], on: export, with: tool(for: export, testResults: noTestFailed))
        #expect(result == CommandResult(
            output: SummaryFormatter.text(reports), errors: ["No evaluation run in \(export.url.path) started"], status: 2
        ))
        #expect(reports.map(\.kind) == [.informational])
    }

    @Test func aRepetitionAboveOneIsSaidAfterTheSummary() throws {
        var export = try Export()
        defer { export.remove() }
        try export.addTest("Evals/cart()", repetition: 2, [.result(.cartAllPass), .result(.cartAllPass)])
        try export.writeManifest()
        let reports = try ExportReader.reports(in: export.url)

        let result = try run(on: export, with: tool(for: export, testResults: noTestFailed))
        #expect(result == CommandResult(output: SummaryFormatter.text(reports) + "\n" + repetitionNote + "\n", status: 0))
    }

    @Test func aRepetitionAboveOneIsSaidOnStandardErrorSoThatJSONStaysAnArray() throws {
        var export = try Export()
        defer { export.remove() }
        try export.addTest("Evals/cart()", repetition: 2, [.result(.cartAllPass), .result(.cartAllPass)])
        try export.writeManifest()
        let reports = try ExportReader.reports(in: export.url)

        let result = try run(["--json"], on: export, with: tool(for: export, testResults: noTestFailed))
        #expect(result == CommandResult(output: try SummaryFormatter.json(reports) + "\n", errors: [repetitionNote], status: 0))
    }

    @Test func aRepetitionAboveOneIsSaidWithTheFailedTestsWhenNothingHasAResult() throws {
        var export = try Export()
        defer { export.remove() }
        try export.addTest("Evals/stops()", repetition: 3, [.outcome("none")])
        try export.writeManifest()

        let result = try run(on: export, with: tool(for: export, testResults: stopsFailed))
        #expect(result == CommandResult(
            output: stoppedLine + "\n\n" + repetitionNote + "\n",
            errors: ["No Siri evaluation results found in \(export.url.path)"], status: 2
        ))
    }

    @Test func aBundleThatIsNotThereStopsBeforeTheToolRuns() throws {
        let missing = try makeTemporaryDirectory().appending(path: "missing.xcresult")
        defer { try? FileManager.default.removeItem(at: missing.deletingLastPathComponent()) }
        let command = try #require(SummarizeCommand(arguments: [missing.path]))

        #expect(command.run(with: toolThatMustNotRun) == CommandResult(errors: ["No result bundle at \(missing.path)"], status: 2))
    }

    @Test func aFolderThatCannotBeCreatedStopsBeforeTheToolRuns() throws {
        let export = try cartExport()
        defer { export.remove() }
        let notAFolder = export.url.appending(path: "manifest.json")
        let command = try #require(SummarizeCommand(arguments: [export.url.path]))

        let result = command.run(with: toolThatMustNotRun, temporaryDirectory: notAFolder)
        #expect(result.output == "")
        #expect(result.status == 2)
        #expect(result.errors.count == 1)
        let message = try #require(result.errors.first)
        let beforeTheFoldersOwnName = "Couldn't create \(notAFolder.path)/syrup-ai-eval-"
        #expect(message.hasPrefix(beforeTheFoldersOwnName))
        #expect(UUID(uuidString: String(message.dropFirst(beforeTheFoldersOwnName.count))) != nil)
    }

    @Test func anExportThatFailsStopsTheSummary() throws {
        let export = try cartExport()
        defer { export.remove() }

        let result = try run(on: export, with: tool(for: export, exportStatus: 3, testResults: stopsFailed))
        #expect(result == CommandResult(
            errors: ["xcresulttool couldn't export attachments from \(export.url.path) (exit 3)"], status: 2
        ))
    }

    @Test func aResultThatCannotBeReadStopsTheSummary() throws {
        var export = try Export()
        defer { export.remove() }
        try export.addTest("Evals/cart()", [.result(.cartAllPass), .unreadableResult])
        try export.writeManifest()

        let result = try run(on: export, with: tool(for: export, testResults: stopsFailed))
        #expect(result == CommandResult(errors: ["Couldn't read evaluation result \(Export.unreadableResultName)"], status: 2))
    }
}
