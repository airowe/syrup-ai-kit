import Testing
@testable import SyrupAIEvalCore

struct StaticTextContentTests {
    @Test func readsTheLabelWhenItHasText() {
        #expect(StaticTextContent.text(label: "Tool calls: none", value: nil) == "Tool calls: none")
    }

    @Test func prefersTheLabelOverTheValue() {
        #expect(StaticTextContent.text(label: "Ready", value: "Something else") == "Ready")
    }

    /// On macOS a static text's string is in its value, and its label is usually empty.
    @Test func fallsBackToTheValueWhenTheLabelIsEmpty() {
        #expect(StaticTextContent.text(label: "", value: "Tool calls: succeeded at 9:00:00 AM") == "Tool calls: succeeded at 9:00:00 AM")
    }

    @Test func isEmptyWhenNeitherHoldsText() {
        #expect(StaticTextContent.text(label: "", value: nil) == "")
        #expect(StaticTextContent.text(label: "", value: 1) == "")
    }
}
