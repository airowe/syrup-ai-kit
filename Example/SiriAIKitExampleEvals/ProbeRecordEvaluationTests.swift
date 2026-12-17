import AppIntentsTesting
import Evaluations
import SiriAIEvalKit
import SiriAIKit
import SiriEvaluations
import Testing

// Spike evaluations for docs/spikes/record-parameters.md. They record what Siri does with a record parameter;
// they don't define the pattern. Read each run's transcript and the outcome attachment: it lists every query call
// ("matching ...", "for ...") Siri made before the tool ran.

private let bundleIdentifier = "com.example.siriaikit"
private let addToCart = IntentDefinitions(bundleIdentifier: bundleIdentifier).intents["ProbeAddToCartIntent"]
private let runs = 3
private let harness = SiriAppHarness(
    bundleIdentifier: bundleIdentifier,
    readyWhen: .labelBegins("app-status", with: "Ready")
)

private func scenario(_ prompt: String, replyContains text: String) -> SiriScenario {
    SiriScenario {
        UserTurn(prompt) {
            Calls {
                addToCart
            }
            SiriResponse(.contains(text, caseSensitive: false))
        }
    }
}

/// Question 1: one product matches. Pass = Siri searched, called the tool, and the reply names the product.
@Test(.evaluates(ToolEvaluation(
    name: "Record by name, one match",
    harness: harness,
    dataset: .repeating(times: runs) { scenario("In SiriAIKit Example, add Oatly oat milk to my cart.", replyContains: "Oatly") }
)))
func resolvesOneMatch() async throws {
    try expectAllPass(.intents, .siriResponse)
}

/// Question 2: two products match ("Oatly Oat Milk 1L", "Oat Milk Barista"). Informational: does Siri ask which?
@Test(.evaluates(ToolEvaluation(
    name: "Record by name, two matches",
    harness: harness,
    dataset: .repeating(times: runs) { scenario("In SiriAIKit Example, add oat milk to my cart.", replyContains: "oat milk") }
)))
func twoMatches() async throws {}

/// Question 3: nothing matches. Informational: what does Siri say, and does the tool run?
@Test(.evaluates(ToolEvaluation(
    name: "Record by name, no match",
    harness: harness,
    dataset: .repeating(times: runs) { scenario("In SiriAIKit Example, add almond milk to my cart.", replyContains: "almond") }
)))
func noMatch() async throws {}

/// Question 4: the search throws `URLError(.notConnectedToInternet)`. Informational: what does Siri say?
@Test(.evaluates(ToolEvaluation.negativeControl(
    name: "Record by name, search fails",
    harness: harness,
    turningOn: .probeSearchFails,
    dataset: .repeating(times: runs) { scenario("In SiriAIKit Example, add Oatly oat milk to my cart.", replyContains: "Oatly") }
)))
func searchFails() async throws {}
