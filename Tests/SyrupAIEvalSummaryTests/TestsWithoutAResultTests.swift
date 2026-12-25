import Foundation
import Testing
@testable import SyrupAIEvalSummary

private let suiteURL = "test://com.apple.xcode/Synth/SynthTests/SynthEvals/"
private let crashed = "Issue recorded: com.example.sirispike crashed in ErrorRecovery.crash()"
private let meanWasMinusOne = "Expectation failed: mean == 1.0\nmean → -1.0: intentsAllPass mean was -1.0"
private let toolAnsweredNone = "Issue recorded: The cart tool answered \"none\"."
private let timedOut = "Issue recorded: Timed out while enabling automation mode."
private let ordersDidNotAnswer = "Expectation failed: tool == \"cart\"\ntool → \"orders\": the orders tool did not answer"
private let noMessageRecorded = "No failure message was recorded"

private func failedInSuite(_ name: String, arguments: String? = nil, _ messages: [String]) -> FailedTest {
    FailedTest(identifier: "SynthEvals/\(name)", identifierURL: suiteURL + name, arguments: arguments, messages: messages)
}

private func testCase(_ name: String, result: String?, children: String = "") -> String {
    let result = result.map { #","result":"\#($0)""# } ?? ""
    return #"{"nodeType":"Test Case","name":"\#(name)","nodeIdentifier":"Evals/\#(name)"\#(result),"children":[\#(children)]}"#
}

private func failureMessage(_ text: String) -> String { #"{"nodeType":"Failure Message","name":"\#(text)"}"# }

private func failedTests(inNodes nodes: String) -> [FailedTest]? {
    TestResultsParser.failedTests(in: Data(#"{"testNodes":[\#(nodes)]}"#.utf8))
}

struct TestResultsParserTests {
    @Test func findsTheFailedTestsOfASuiteWithTheirMessages() throws {
        #expect(TestResultsParser.failedTests(in: try TestResultsFixture.suite.data) == [
            failedInSuite("b_toolCheckThatFails()", [toolAnsweredNone]),
            failedInSuite("c_evaluationThatStopped()", [timedOut]),
            failedInSuite("d_parameterizedCheck(tool:)", arguments: "\"orders\"", [ordersDidNotAnswer]),
            failedInSuite(
                "k_parameterizedEvaluation(tool:)", arguments: "\"orders\"",
                ["Issue recorded: The orders evaluation stopped before Siri answered."]
            ),
            failedInSuite("e_neverReady()", [crashed, meanWasMinusOne]),
            failedInSuite("f_oneDidNotStart()", ["Expectation failed: mean == 1.0\nmean → 0.8: intentsAllPass mean was 0.8"]),
        ])
    }

    @Test func readsEachMessageOfARepeatedTestOnce() throws {
        #expect(TestResultsParser.failedTests(in: try TestResultsFixture.repeated.data) == [
            failedInSuite("b_toolCheckThatFails()", [toolAnsweredNone]),
            failedInSuite("d_parameterizedCheck(tool:)", arguments: "\"orders\"", [ordersDidNotAnswer]),
            failedInSuite("e_neverReady()", [crashed, meanWasMinusOne]),
        ])
    }

    @Test(arguments: ["Passed", "Skipped", "Expected Failure", "unknown", nil])
    func onlyAFailedResultCounts(result: String?) {
        let nodes = [testCase("other()", result: result, children: failureMessage("It broke.")), testCase("failed()", result: "Failed")]
        #expect(failedTests(inNodes: nodes.joined(separator: ",")) == [FailedTest(identifier: "Evals/failed()")])
    }

    @Test func collectsFailureMessagesAtAnyDepth() {
        let deep = #"{"nodeType":"Device","name":"Test iPhone","children":[{"nodeType":"Arguments","name":"1","children":["#
            + #"{"nodeType":"Repetition","name":"Repetition 2","children":[\#(failureMessage("Deep."))]}]}]}"#
        let nodes = testCase("check()", result: "Failed", children: [failureMessage("Shallow."), deep, failureMessage("Shallow.")].joined(separator: ","))
        #expect(failedTests(inNodes: nodes) == [FailedTest(identifier: "Evals/check()", messages: ["Shallow.", "Deep."])])
    }

    @Test func eachArgumentATestFailedWithIsAFailureOfItsOwn() {
        func argument(_ name: String, _ result: String, _ children: String) -> String {
            #"{"nodeType":"Arguments","name":"\#(name)","result":"\#(result)","children":[\#(children)]}"#
        }
        let children = [
            argument("1", "Failed", failureMessage("One.")), argument("2", "Passed", ""),
            argument("3", "Failed", #"{"nodeType":"Repetition","name":"Repetition 2","children":[\#(failureMessage("Three."))]}"#),
            failureMessage("All."),
        ]
        #expect(failedTests(inNodes: testCase("check(id:)", result: "Failed", children: children.joined(separator: ","))) == [
            FailedTest(identifier: "Evals/check(id:)", arguments: "1", messages: ["All.", "One."]),
            FailedTest(identifier: "Evals/check(id:)", arguments: "3", messages: ["All.", "Three."]),
        ])
    }

    @Test func aTestWithoutAnIdentifierGoesByItsName() {
        let nodes = #"{"nodeType":"Test Case","name":"check()","nodeIdentifierURL":"test://com.apple.xcode/App/Evals/check()","result":"Failed"}"#
        #expect(failedTests(inNodes: nodes) == [
            FailedTest(identifier: "check()", identifierURL: "test://com.apple.xcode/App/Evals/check()"),
        ])
    }

    @Test func readsOnlyTheKeysItNeeds() {
        let nodes = #"{"nodeType":"Test Plan","name":"Plan","tags":["a"],"details":7,"children":["not a node",\#(testCase("check()", result: "Failed")),"#
            + #"{"name":"no type","children":[\#(testCase("nested()", result: "Failed"))]}]}"#
        let output = Data(#"{"devices":[{"deviceName":"Test iPhone"}],"testPlanConfigurations":7,"testNodes":[\#(nodes)]}"#.utf8)
        #expect(TestResultsParser.failedTests(in: output) == [FailedTest(identifier: "Evals/check()"), FailedTest(identifier: "Evals/nested()")])
    }

    @Test func aBundleWithNoTestsHasNoFailedTests() {
        #expect(failedTests(inNodes: "") == [])
    }

    @Test(arguments: ["not json", "[]", "{}", #"{"testNodes":{}}"#, #"{"testNodes":"none"}"#, ""])
    func textThatIsNotTheToolsOutputIsNotRead(text: String) {
        #expect(TestResultsParser.failedTests(in: Data(text.utf8)) == nil)
    }

    @Test(arguments: [
        ([timedOut], "Issue recorded: Timed out while enabling automation mode"),
        ([meanWasMinusOne], "Expectation failed: mean == 1.0 mean → -1.0: intentsAllPass mean was -1.0"),
        ([crashed, meanWasMinusOne], "\(crashed); Expectation failed: mean == 1.0 mean → -1.0: intentsAllPass mean was -1.0"),
        (["It broke.", "It broke", "  It broke...\n"], "It broke"),
        (["  \n ", "It broke."], "It broke"),
        (["  \n ", "."], nil),
        ([], nil),
    ] as [([String], String?)])
    func failureTextPutsTheDistinctMessagesOnOneLine(messages: [String], expected: String?) {
        #expect(FailedTest(identifier: "Evals/check()", messages: messages).failureText == expected)
    }
}

private let evalsURL = "test://com.apple.xcode/App/Evals/Evals/"
private let otherTargetURL = "test://com.apple.xcode/App/OtherEvals/Evals/"
private let stopped = FailedTest(identifier: "Evals/stops()", identifierURL: evalsURL + "stops()", messages: [timedOut])
private let stoppedReport = EvalReport(
    name: "Evals/stops()", runs: [], failure: "Issue recorded: Timed out while enabling automation mode"
)
private let stoppedLine = "Evals/stops(): failed, and no evaluation result shows why (a tool check, an evaluation that stopped before Siri answered, or"
    + " another check in the test)."
    + " Issue recorded: Timed out while enabling automation mode. Counts as a failure."

struct TestsWithoutAResultTests {
    @Test func aFailedTestAbsentFromTheManifestIsReported() throws {
        var export = try Export()
        defer { export.remove() }
        try export.addTest("Evals/cart()", url: evalsURL + "cart()", [.result(.cartAllPass)])
        try export.writeManifest()

        let summary = try ExportReader.summary(in: export.url, failedTests: [stopped])
        #expect(summary.reports == [try Fixture.cartAllPass.report(), stoppedReport])
    }

    @Test func aFailedTestWithOtherAttachmentsOnlyIsReported() throws {
        var export = try Export()
        defer { export.remove() }
        try export.addTest("Evals/stops()", url: evalsURL + "stops()", [.outcome("none"), .other(name: "xctest.ips")])
        try export.addTest("Evals/cart()", url: evalsURL + "cart()", [.result(.cartAllPass)])
        try export.writeManifest()

        let summary = try ExportReader.summary(in: export.url, failedTests: [stopped])
        #expect(summary.reports == [try Fixture.cartAllPass.report(), stoppedReport])
    }

    @Test func aFailedTestWithAnEvaluationResultIsNotReportedAgain() throws {
        var export = try Export()
        defer { export.remove() }
        try export.addTest("Evals/stops()", url: evalsURL + "stops()", [.outcome("none"), .result(.cartWithIncomplete)])
        try export.writeManifest()

        let summary = try ExportReader.summary(in: export.url, failedTests: [stopped])
        #expect(summary.reports.map(\.name) == ["Cart answer with incomplete runs, repeated"])
        #expect(summary.reports.map(\.failure) == [nil])
    }

    @Test(arguments: [
        (evalsURL + "stops()", evalsURL + "stops()", "Evals/stops()", true),
        (evalsURL + "stops()", evalsURL + "stops()", "Evals/renamed()", true),
        (evalsURL + "stops()", otherTargetURL + "stops()", "Evals/stops()", false),
        (evalsURL + "stops()", nil, "Evals/stops()", true),
        (evalsURL + "stops()", nil, "Evals/other()", false),
        (nil, otherTargetURL + "stops()", "Evals/stops()", true),
        (nil, otherTargetURL + "stops()", "Evals/other()", false),
        (nil, nil, "Evals/stops()", true),
    ] as [(String?, String?, String, Bool)])
    func aTestIsMatchedByItsURLWhenBothHaveOneOtherwiseByItsIdentifier(
        testURL: String?, entryURL: String?, entryIdentifier: String, matched: Bool
    ) throws {
        var export = try Export()
        defer { export.remove() }
        try export.addTest(entryIdentifier, url: entryURL, [.result(.cartWithIncomplete)])
        try export.writeManifest()

        let failed = FailedTest(identifier: "Evals/stops()", identifierURL: testURL, messages: [timedOut])
        let summary = try ExportReader.summary(in: export.url, failedTests: [failed])
        #expect(summary.reports == [try Fixture.cartWithIncomplete.report()] + (matched ? [] : [stoppedReport]))
    }

    /// Something else in the test failed, so a result that passes must not hide it.
    @Test(arguments: [
        ([.cartAllPass], true), ([.cartWithIncomplete], false), ([.cartAllPass, .cartWithIncomplete], false),
        ([.cartOneDidNotStart], false), ([.cartAllPass, .cartAllPass], true),
    ] as [([Fixture], Bool)])
    func aFailedTestIsReportedWhenAllItsResultsPass(results: [Fixture], reported: Bool) throws {
        var export = try Export()
        defer { export.remove() }
        try export.addTest("Evals/stops()", url: evalsURL + "stops()", results.map { .result($0) })
        try export.writeManifest()

        let reports = try ExportReader.summary(in: export.url, failedTests: [stopped]).reports
        #expect(reports.count == results.count + (reported ? 1 : 0))
        #expect(reports.contains(stoppedReport) == reported)
        #expect(ExitPolicy.status(for: reports, failOn: .any) == 1)
    }

    @Test(arguments: [
        (EvaluationKind.negativeControl, Fixture.cartNegativeControl, true), (.negativeControl, .cartAllPass, false),
        (.informational, .cartAllPass, true), (.informational, .cartWithIncomplete, false),
    ])
    func aResultExplainsTheFailureByItsKind(kind: EvaluationKind, fixture: Fixture, reported: Bool) throws {
        var export = try Export()
        defer { export.remove() }
        try export.addTest("Evals/stops()", url: evalsURL + "stops()", [.resultNamed(fixture, evaluation: kind.tag("Cart"))])
        try export.writeManifest()

        let reports = try ExportReader.summary(in: export.url, failedTests: [stopped]).reports
        #expect(reports.contains(stoppedReport) == reported)
    }

    @Test(arguments: [
        (["\"cart\""], "\"orders\"", true), (["\"cart\""], "\"cart\"", false),
        (["\"a\"", "1"], "\"a\", 1", false), (["\"a\"", "1"], "\"a\", 2", true),
        (nil, "\"orders\"", false), (["\"cart\""], nil, false),
    ] as [([String]?, String?, Bool)])
    func aResultSpeaksOnlyForTheArgumentsItWasRecordedWith(recorded: [String]?, failed: String?, reported: Bool) throws {
        var export = try Export()
        defer { export.remove() }
        try export.addTest("Evals/order(id:)", arguments: recorded, [.result(.cartWithIncomplete)])
        try export.writeManifest()

        let test = FailedTest(identifier: "Evals/order(id:)", arguments: failed, messages: [timedOut])
        let reports = try ExportReader.summary(in: export.url, failedTests: [test]).reports
        #expect(reports.dropFirst().map(\.name) == (reported ? ["Evals/order(id:) [\(try #require(failed))]"] : []))
        #expect(ExitPolicy.status(for: reports, failOn: .real) == (reported ? 1 : 0))
    }

    @Test func aFailedTestWithNoMessageSaysSo() throws {
        let export = try Export()
        defer { export.remove() }
        try export.writeManifest()

        let summary = try ExportReader.summary(in: export.url, failedTests: [FailedTest(identifier: "Evals/crashes()")])
        #expect(summary.reports == [EvalReport(name: "Evals/crashes()", runs: [], failure: noMessageRecorded)])
    }

    @Test func evaluationsComeFirstThenTheTestsInTheOrderOfTheTestResults() throws {
        var export = try Export()
        defer { export.remove() }
        try export.addTest("Evals/order()", [.result(.orderOneIncomplete)])
        try export.addTest("Evals/cart()", [.result(.cartAllPass)])
        try export.writeManifest()

        let failed = ["Evals/z()", "Evals/a()", "Evals/cart()", "Evals/m()"].map { FailedTest(identifier: $0, messages: ["It broke."]) }
        let summary = try ExportReader.summary(in: export.url, failedTests: failed)
        #expect(summary.reports.map(\.name) == [
            "Trail running shoes status, repeated", "Cart contents from the demo API, repeated", "Evals/z()", "Evals/a()", "Evals/cart()",
            "Evals/m()",
        ])
    }

    @Test func theSuitesTestsThatLeftNoResultAreReported() throws {
        var export = try Export()
        defer { export.remove() }
        let outcomes = (1...5).map { Export.Attachment.outcome("succeeded at 9:0\($0):00 AM [GetCartIntent 0.4 s]") }
        try export.addTest("SynthEvals/a_cartEvaluation()", url: suiteURL + "a_cartEvaluation()", outcomes + [.result(.cartAllPass)])
        try export.addTest("SynthEvals/c_evaluationThatStopped()", url: suiteURL + "c_evaluationThatStopped()", [.outcome("none")])
        try export.addTest("SynthEvals/e_neverReady()", url: suiteURL + "e_neverReady()", [.result(.cartDidNotStart)])
        try export.addTest("SynthEvals/f_oneDidNotStart()", url: suiteURL + "f_oneDidNotStart()", outcomes.dropLast() + [.result(.cartOneDidNotStart)])
        try export.addTest(
            "SynthEvals/k_parameterizedEvaluation(tool:)", url: suiteURL + "k_parameterizedEvaluation(tool:)",
            [.result(.cartAllPass), .outcome("unreachable at 9:30:00 AM")]
        )
        try export.writeManifest()

        let failed = try #require(TestResultsParser.failedTests(in: try TestResultsFixture.suite.data))
        let reports = try ExportReader.summary(in: export.url, failedTests: failed).reports
        #expect(reports.map(\.name) == [
            "Cart contents from the demo API, repeated",
            "Cart contents when the app never became ready, repeated",
            "Cart contents with one run that did not start, repeated",
            "Cart contents from the demo API, repeated",
            "SynthEvals/b_toolCheckThatFails()",
            "SynthEvals/c_evaluationThatStopped()",
            "SynthEvals/d_parameterizedCheck(tool:) [\"orders\"]",
            "SynthEvals/k_parameterizedEvaluation(tool:) [\"orders\"]",
        ])
        #expect(reports.map(\.failure) == [
            nil,
            "\(crashed); Expectation failed: mean == 1.0 mean → -1.0: intentsAllPass mean was -1.0",
            "Expectation failed: mean == 1.0 mean → 0.8: intentsAllPass mean was 0.8",
            nil,
            "Issue recorded: The cart tool answered \"none\"",
            "Issue recorded: Timed out while enabling automation mode",
            "Expectation failed: tool == \"cart\" tool → \"orders\": the orders tool did not answer",
            "Issue recorded: The orders evaluation stopped before Siri answered",
        ])
    }

    @Test func anEvaluationWhoseRunsAllStartedTakesNoFailureFromItsTest() throws {
        var export = try Export()
        defer { export.remove() }
        try export.addTest("Evals/stops()", url: evalsURL + "stops()", [.result(.cartDidNotStart), .result(.cartWithIncomplete)])
        try export.addTest("Evals/passes()", url: evalsURL + "passes()", [.result(.cartOneDidNotStart)])
        try export.writeManifest()

        let reports = try ExportReader.summary(in: export.url, failedTests: [stopped]).reports
        #expect(reports.map(\.failure) == ["Issue recorded: Timed out while enabling automation mode", nil, nil])
    }

    @Test(arguments: [(nil, false), (1, false), (2, true), (3, true)] as [(Int?, Bool)])
    func aRepetitionAboveOneIsNoticed(repetition: Int?, expected: Bool) throws {
        var export = try Export()
        defer { export.remove() }
        try export.addTest("Evals/cart()", [.result(.cartAllPass)])
        try export.addTest("Evals/order()", repetition: repetition, [.other(name: "notes.txt")])
        try export.writeManifest()

        #expect(try ExportReader.summary(in: export.url, failedTests: []).hasRepetitions == expected)
    }

    @Test func nothingIsReportedForAFolderWithoutAManifest() throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.copyItem(at: Fixture.cartAllPass.url, to: directory.appending(path: "a.xcevalresult"))

        let summary = try ExportReader.summary(in: directory, failedTests: [stopped])
        #expect(summary == ExportSummary(reports: [try Fixture.cartAllPass.report()], hasRepetitions: false))
    }

    @Test func aBundleWithNoResultAtAllStillReportsItsFailedTests() throws {
        let export = try Export()
        defer { export.remove() }
        try export.writeManifest()

        #expect(try ExportReader.summary(in: export.url, failedTests: [stopped]).reports == [stoppedReport])
        #expect(try ExportReader.summary(in: export.url, failedTests: []).reports == [])
    }
}

struct TestsWithoutAResultFormatterTests {
    @Test func printsTheTestItsFailureAndThatItCounts() {
        #expect(SummaryFormatter.text([stoppedReport]) == stoppedLine + "\n")
    }

    @Test func followsTheEvaluationsAsItsOwnBlock() throws {
        let cart = try Fixture.cartAllPass.report()
        #expect(SummaryFormatter.text([cart, stoppedReport]) == SummaryFormatter.text([cart]) + "\n" + stoppedLine + "\n")
    }
}

struct TestsWithoutAResultExitPolicyTests {
    @Test(arguments: FailOn.allCases)
    func aTestWithoutAResultFailsUnderBothModes(failOn: FailOn) throws {
        let cart = try Fixture.cartAllPass.report()
        #expect(ExitPolicy.status(for: [cart], failOn: failOn) == 0)
        #expect(ExitPolicy.status(for: [cart, stoppedReport], failOn: failOn) == 1)
    }

    @Test(arguments: FailOn.allCases)
    func theStatusStaysTwoWhenNothingHasAResult(failOn: FailOn) {
        #expect(ExitPolicy.status(for: [stoppedReport, stoppedReport], failOn: failOn) == 2)
    }

    @Test(arguments: EvaluationKind.allCases)
    func itsKindIsRequiredWhateverTheTestIsCalled(tag: EvaluationKind) {
        let named = EvalReport(name: tag.tag("Evals/cart"), runs: [], failure: noMessageRecorded)
        #expect(named.kind == .required)
        #expect(EvalReport(name: tag.tag("Evals/cart"), runs: []).kind == tag)
    }
}

struct TestsWithoutAResultJSONTests {
    @Test func isAReportNamedAfterTheTestWithNoRunsAndItsFailure() throws {
        let json = try SummaryFormatter.json([stoppedReport])
        let objects = try #require(try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [[String: Any]])
        let object = try #require(objects.first)
        #expect(objects.count == 1)
        #expect(Set(object.keys) == ["failure", "kind", "name", "runs", "unmatchedOutcomes"])
        #expect(object["name"] as? String == "Evals/stops()")
        #expect(object["kind"] as? String == "required")
        #expect((object["runs"] as? [Any])?.count == 0)
        #expect(object["failure"] as? String == "Issue recorded: Timed out while enabling automation mode")
        #expect(try JSONDecoder().decode([EvalReport].self, from: Data(json.utf8)) == [stoppedReport])
    }
}
