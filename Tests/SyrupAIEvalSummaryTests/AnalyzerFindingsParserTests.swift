import Foundation
import Testing
@testable import SyrupAIEvalSummary

struct AnalyzerFindingsParserTests {
    private func parse(_ text: String) -> [AnalyzerFinding]? { AnalyzerFindingsParser.findings(in: Data(text.utf8)) }

    @Test func readsEachFindingWithTheFixOfItsRule() throws {
        let missingDescription = "Say what value each parameter expects, with an example if the format matters."
        #expect(AnalyzerFindingsParser.findings(in: try BuildFixture.probeToolsFindings.data) == [
            AnalyzerFinding(
                rule: "SMA201", subject: "RefreshCartIntent",
                message: "'RefreshCartIntent' has no description, so Siri only has its title to decide when to use it."
                    + " Add a 'description' that says what it does and when to use it.",
                fix: "Add a 'description' that says what the tool does and when to use it."
            ),
            AnalyzerFinding(
                rule: "SMA202", subject: "RefreshCartIntent.cartId",
                message: "Parameter 'cartId' of 'RefreshCartIntent' has no description."
                    + " Say what value it expects, with an example if the format matters.",
                fix: missingDescription
            ),
            AnalyzerFinding(
                rule: "SMA202", subject: "SearchProductsIntent.limit",
                message: "Parameter 'limit' of 'SearchProductsIntent' has no description."
                    + " Say what value it expects, with an example if the format matters.",
                fix: missingDescription
            ),
        ])
    }

    @Test func readsABuildWithNothingToFix() throws {
        #expect(AnalyzerFindingsParser.findings(in: try BuildFixture.exampleAppFindings.data) == [])
    }

    @Test(arguments: [
        #"{"findings":[{"rule":"SMA1","message":"m"}]}"#,
        #"{"findings":[{"rule":"SMA1","message":"m","subject":null}],"ruleFixes":null}"#,
        #"{"findings":[{"rule":"SMA1","message":"m","subject":7,"anchor":[]}],"ruleFixes":{"SMA1":7,"SMA2":"other"}}"#,
    ])
    func aFindingNeedsOnlyItsRuleAndMessage(text: String) {
        #expect(parse(text) == [AnalyzerFinding(rule: "SMA1", subject: nil, message: "m", fix: nil)])
    }

    @Test(arguments: [
        "", "not json", "[]", "{}", #"{"findings":null}"#, #"{"findings":{}}"#, #"{"findings":["SMA1"]}"#,
        #"{"findings":[{"message":"m"}]}"#, #"{"findings":[{"rule":"SMA1"}]}"#, #"{"findings":[{"rule":1,"message":"m"}]}"#,
    ])
    func anythingElseIsNotRead(text: String) {
        #expect(parse(text) == nil)
    }
}
