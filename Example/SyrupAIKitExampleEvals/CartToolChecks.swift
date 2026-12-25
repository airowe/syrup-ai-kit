import Foundation
import SyrupAIEvalKit
import SyrupAIKit
import Testing

private let harness = SiriAppHarness(
    bundleIdentifier: "com.example.syrupaikit",
    readyWhen: .labelBegins("app-status", with: "Ready")
)
/// A product in DummyJSON's fixed cart 1, so naming it proves the API was called.
private let productOnlyTheAPIKnows = "motorcycle"
/// What the tool answers when it can't reach the API.
private let couldNotReach = "Couldn't reach SyrupAIKit Example right now."
private let runsInARow = 2
/// On the Simulator a test process launches the app with one set of switches only, so the suite that turns on
/// `badHost` runs in a call of its own, which puts this variable in the test process:
///
///     TEST_RUNNER_TOOL_CHECK_SWITCHES=bad-host xcodebuild test … \
///       -only-testing:SyrupAIKitExampleEvals/CartToolChecks/WithABadHost
private let launchesWithABadHost =
    ProcessInfo.processInfo.environment["TOOL_CHECK_SWITCHES"] == EvalSwitch.badHost.name

/// The calls in an outcome, which separates them with "; ".
private func calls(in outcome: String?) -> [String] {
    outcome?.components(separatedBy: "; ") ?? []
}

/// Runs the cart tool itself, with no Siri, so these run on the Simulator. They show that the tool answers, not
/// that Siri picks it: that takes the Siri evaluations and a phone.
///
/// Every check is under this one suite: `.serialized` orders the tests inside a suite, not two suites side by side.
@Suite(.serialized)
struct CartToolChecks {
    @Test func answersFromTheAPI() async throws {
        let run = try await harness.runTool("GetCartIntent")
        #expect(run.value?.localizedCaseInsensitiveContains(productOnlyTheAPIKnows) == true)
        #expect(run.outcome?.hasPrefix("succeeded") == true)
    }

    /// The app's log keeps every call since the launch. Each run reads only the call it made.
    @Test func eachRunReadsOnlyItsOwnCall() async throws {
        for _ in 1...runsInARow {
            let run = try await harness.runTool("GetCartIntent")
            #expect(calls(in: run.outcome).count == 1)
            #expect(run.outcome?.hasPrefix("succeeded") == true)
        }
    }

    /// The negative control: with the API pointed at a host that can't be reached, the tool must say so.
    @Suite(.enabled(
        if: launchesWithABadHost,
        "Launches the app with a switch, so it runs in its own call, with TEST_RUNNER_TOOL_CHECK_SWITCHES=bad-host"
    ))
    struct WithABadHost {
        @Test func saysItCouldNotReachTheAPI() async throws {
            let run = try await harness.turningOn([.badHost]).runTool("GetCartIntent")
            #expect(run.value == couldNotReach)
            #expect(run.outcome?.hasPrefix("unreachable") == true)
        }
    }
}
