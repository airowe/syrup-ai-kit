# Syrup AI Kit example

A native iOS app with one Siri AI tool, `GetCartIntent`, which reads a public cart from [DummyJSON](https://dummyjson.com), plus Siri Evaluations tests that check it.

## Run it

You need Xcode 27.3 or later and an iPhone on iOS 27.3 or later with Siri AI on, Developer Mode on, and Settings > Developer > Enable UI Automation on. Siri Evaluations doesn't run on the Simulator.

1. Open `SyrupAIKitExample.xcodeproj`, choose your team for both targets, and run the app on your iPhone.
2. When the app shows "Ready", ask Siri: "In SyrupAIKit Example, what's in my cart?"

To regenerate the project after adding files: `ruby scripts/generate-project.rb`.

## Check the tool on the Simulator

These run the tool itself, without Siri, so they need no phone. They show that the tool answers, not that Siri picks it.

```bash
xcodebuild test -project Example/SyrupAIKitExample.xcodeproj -scheme SyrupAIKitExampleEvals \
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro,OS=27.3'
```

The bad-host check is skipped there, because a test process on the Simulator can launch the app with one set of switches only. Run it in a call of its own:

```bash
TEST_RUNNER_TOOL_CHECK_SWITCHES=bad-host xcodebuild test -project Example/SyrupAIKitExample.xcodeproj \
  -scheme SyrupAIKitExampleEvals -destination 'platform=iOS Simulator,name=iPhone 18 Pro,OS=27.3' \
  -only-testing:SyrupAIKitExampleEvals/CartToolChecks/WithABadHost
```

To see what a build tells Siri: `swift run syrup-ai-eval check <path to SyrupAIKitExample.app>`.

## Run the evaluations

Keep the phone unlocked, on power and quiet: Siri speaks each reply.

```bash
xcodebuild test -project Example/SyrupAIKitExample.xcodeproj -scheme SyrupAIKitExampleEvals \
  -destination 'id=<device UDID>' -allowProvisioningUpdates DEVELOPMENT_TEAM=<team ID> \
  -only-testing:'SyrupAIKitExampleEvals/callsCartToolEveryTime()' -resultBundlePath cart.xcresult
swift run syrup-ai-eval summarize cart.xcresult --fail-on real
```

`replyCheckFailsWithBadHost()` is the negative control. It launches the app with `EvalSwitch.badHost` (defined in `Shared/EvalSwitches.swift`), which points the API at a host that can't be reached. Every reply should say "Couldn't reach SyrupAIKit Example right now.", and the reply check must fail. No code edit is needed.

`cartToolWithoutTheAppName()` asks "What's in my cart?" without naming the app. It's informational: the summary reports its pass rate and never fails on it.

Run everything, the tool checks included, and summarize it:

```bash
xcodebuild test -project Example/SyrupAIKitExample.xcodeproj -scheme SyrupAIKitExampleEvals \
  -destination 'id=<device UDID>' -allowProvisioningUpdates DEVELOPMENT_TEAM=<team ID> -resultBundlePath all.xcresult
swift run syrup-ai-eval summarize all.xcresult --fail-on real
```
