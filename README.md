# Syrup AI Kit

<img src="docs/demo.gif" width="540" alt="Siri answers three requests using Bluesky's own tools: it gives a live follower count, finds astronomy accounts, then asks to confirm before opening a profile.">

*Siri's replies and the app are from an iPhone recording, edited for length; the captions are added. The demo is built on Bluesky's open-source app and isn't affiliated with or endorsed by Bluesky.*

[![npm: expo-syrup-ai-kit](https://img.shields.io/npm/v/expo-syrup-ai-kit?label=expo-syrup-ai-kit)](https://www.npmjs.com/package/expo-syrup-ai-kit)

Find what Siri should do in your app, let Siri AI call your app's API, and prove on a real iPhone that it does.

Apple's Siri AI Developer Preview (iOS 27.3) lets people ask Siri about their orders, bookings or balances, or ask it to act, and Siri calls your app's tools. Syrup AI Kit is for iOS, Expo and React Native apps, and for native Mac apps on macOS 27.3. Its discovery skill reads your app and proposes the tools people would ask Siri for. The kit turns your existing API calls into those tools, and tests them with Siri Evaluations on a device, telling real failures apart from runs that were cut short.

Syrup AI Kit is not affiliated with or endorsed by Apple. Formerly SiriAIKit.

## Find your app's Siri tools

Not sure what Siri should do in your app? Ask your coding agent. The `siri-ai-discover` skill reads your app's screens and its data layer, and proposes the three to five things people would ask Siri for without opening the app: their own live state ("how many unread notifications do I have?") and single actions ("post this"). It works on Expo, React Native and native Swift apps.

```
/plugin marketplace add airowe/syrup-ai-kit
/plugin install syrup-ai-kit@syrup-ai-kit
```

Then ask: "Find the Siri AI tools my app should have." Other agents: `npx skills add airowe/syrup-ai-kit`.

It shows you a shortlist and waits for your answers before it writes anything. For each tool you keep, you get:

- **The code it calls**, with its `file:line`, and whether that code can run without a screen, since Siri may launch your app in the background. If the logic lives only in a view, it names the function to pull out.
- **The tool's interface:** name, description and parameters, worded for how Siri chooses a tool.
- **A failing test for the spoken answer**, and a stub that throws until you write it.
- **An evaluation prompt** and what the reply must contain, to prove the tool on a phone with Siri Evaluations.
- **App Skills** for requests that need several tools in a row.

Then it offers to write the tools, one job at a time.

### Flavors

A flavor is the list of things people ask of one kind of app. Discovery drafts your shortlist from your code first, then checks the draft against the flavor that fits and tells you what your app covers, what was left out, and what it can't do yet.

| Flavor | What people ask |
|---|---|
| [Shopping](expo-plugin/skills/siri-ai-discover/flavors/shopping.md) | Where's my order, what's in my cart, do you have this, add this, reorder, any deals |
| [Social](expo-plugin/skills/siri-ai-discover/flavors/social.md) | Unread notifications and messages, post this, someone's latest post, find people, follower count |

A flavor is a checklist, not a tool pack: every tool still points at your own code, and the two best tools that only your app has keep their places. If no flavor fits your app, discovery says so and carries on. The names and descriptions in a flavor are starting wording; they haven't been run against Siri on a phone.

**It picks what people want, not what's easy to call.** On Bluesky's open-source app, an agent without the skill proposed profile counts, a post lookup and trending topics, and one of its tools read a field the API doesn't return. With the skill, it put unread notifications and posting first, each pointing at the code that already does it. The method and results are in [docs/spikes/discovery.md](docs/spikes/discovery.md).

Discovery is a proposal: a tool counts once a Siri Evaluation passes on a phone.

## Expo in three steps

1. Install the plugins:
   ```bash
   npx expo install expo-syrup-ai-kit expo-app-intents
   npx expo-app-intents init --examples minimal
   ```
2. Describe a tool that calls your API in `siri-tools.json` ([discovery](#find-your-apps-siri-tools) can propose the tools for you), and add `["expo-syrup-ai-kit", { "tools": "./siri-tools.json" }]` after `"expo-app-intents"` in your `app.json` plugins:
   ```json
   {
     "tools": [
       {
         "name": "GetProductDetails",
         "title": "Get Product Details",
         "description": "Says one product's name, price in dollars and how many are in stock, by its product id.",
         "parameters": [
           { "name": "productId", "type": "int", "title": "Product ID", "description": "The product id number, like 101." }
         ],
         "request": { "method": "GET", "url": "https://dummyjson.com/products/{productId}" },
         "reply": "{title} costs {price} dollars, with {stock} in stock."
       }
     ]
   }
   ```
3. Prebuild with the preview on, and run on a phone set up for Siri AI ([INSTALL.md](INSTALL.md)):
   ```bash
   SIRI_AI_PREVIEW=1 CP_CACHE_DIR="$PWD/.cp-cache" LANG=en_US.UTF-8 npx expo prebuild -p ios
   npx expo run:ios --device
   ```

Then ask Siri "In Sample App, how much is product 1?". Generating tools from JSON is experimental; Swift tools work in Expo apps too. Everything else is in the [plugin's README](expo-plugin/).

## Measured on a phone

Each evaluation asks Siri the same thing several times on an iPhone 16 Pro, and checks both the tool Siri called and what it said:

| Evaluation | Result |
|---|---|
| A tool that reads a live API | 5 of 5 |
| A tool with an enum parameter, filled from "what laptops do you sell?" | 5 of 5 |
| A write action that asks to confirm, answered "Yes" | 5 of 5 |
| The same tool pointed at a host that doesn't resolve (a negative control, which must fail) | Failed every complete run, as it should |

The full tables, including what didn't work, are under [Verified on a device](#verified-on-a-device).

## Swift apps and coding agents

Keep your own networking. Syrup AI Kit adds what Siri needs on top:

- **`SyrupAIKit`:** wraps the API code you already have in a Siri tool. It keeps to Siri's time budget, turns failures into sentences Siri can say, and records what each call did.
- **`SyrupAIEvalKit`:** less setup for Siri Evaluations tests. It launches your app, waits until it's ready, runs a scenario several times, and records what your tool did in each run.
- **`syrup-ai-eval`:** a command-line tool that summarizes evaluation results, separates runs that were cut short from real failures, and lists the tools Siri will see in a built app.

Using a coding agent? Install the skills and ask it to "make my app work with Siri AI":

```
/plugin marketplace add airowe/syrup-ai-kit
/plugin install syrup-ai-kit@syrup-ai-kit
```

Other agents: `npx skills add airowe/syrup-ai-kit`.

## Requirements

Step-by-step setup for the Mac, the iPhone, native and Expo apps, and the agent skills, with a checklist for coding agents: [INSTALL.md](INSTALL.md).

- Xcode 27.3 or later, Swift 6.
- `SyrupAIKit`: iOS 17 or later, or macOS 15 or later. Tool code needs iOS 27.3 or macOS 27.3.
- `SyrupAIEvalKit`: iOS 27.3 on a device, or macOS 27.3. On the iOS 27.3 Simulator only [tool checks](#run-a-tool-on-the-simulator) work, because Apple's Siri Evaluations framework doesn't ship for it.
  Mac support starts in 0.4.1 and hasn't been run against Siri yet; see [A native Mac app](INSTALL.md#2c-a-native-mac-app).
- `syrup-ai-eval`: macOS 15 or later.

Add `https://github.com/airowe/syrup-ai-kit` in Xcode (File > Add Package Dependencies), or in `Package.swift`:

```swift
.package(url: "https://github.com/airowe/syrup-ai-kit", from: "0.6.0")
```

Until 1.0, minor versions may change the API, since Apple may still change its Siri AI APIs during the preview. Pin with `.upToNextMinor(from: "0.6.0")` if you need stability.

### Who can use your tools today

Apple's Siri AI Developer Preview limits who can try what you build. This is as of Apple's [announcement](https://developer.apple.com/news/?id=gdk2umrf) of November 3, 2026 and its [preview guide](https://developer.apple.com/documentation/appintents/siri-ai-developer-preview):

- **Your own builds and internal TestFlight testers only.** Siri doesn't call your tools for external TestFlight testers or App Store users yet. Apple's announcement says the preview reaches customers "in a few months", with App Store submission opening "in the spring".
- **You can still ship the tool code.** Apple's preview guide says the Siri AI tool API is additive: builds for external testers and the App Store can include `@AppIntent(.tool)` code, and the system ignores it there. From Xcode 27.3 the API no longer has a Beta label in Xcode or in Apple's documentation.
- **Devices that support Apple Intelligence**, on 27.3 or later. This kit targets iOS and macOS; Apple also lists iPadOS and visionOS.
- **The device's language must be one Siri AI supports:** English, French, Japanese, Korean, Portuguese or Spanish. Apple's announcement says Traditional Chinese, Norwegian, Turkish and Vietnamese are coming soon, and 9to5Mac [reports](https://9to5mac.com/2026/12/08/ios-27-3-makes-siri-better-in-three-ways-heres-whats-new/) that iOS 27.3 adds them. This kit has only been tested in English.
- **Not in the EU on iOS and iPadOS, and not for people under 13.**
- **Siri AI has daily usage limits**, because it uses server-side models.
- **Apple may change the App Intents API and Siri behaviour during the preview.**

Link `SyrupAIKit` to your app target and `SyrupAIEvalKit` to your UI test target.

**Expo apps:** the [`expo-syrup-ai-kit`](expo-plugin/) config plugin adds SyrupAIKit to your app target during prebuild, so Swift tools in `app-intents/` can import it.

## Wrapping your API code in a tool

<!-- docs/snippets/FirstTool.swift -->
```swift
import AppIntents
import SyrupAIKit

private let tool = SiriTool(appName: "Sample App") { error in
    (error as? MyAPIError) == .serverDown ? .unreachable : nil
}

@available(iOS 27.3, macOS 27.3, visionOS 27.3, *)
@AppIntent(.tool)
struct GetCartIntent: AppIntent {
    static let title: LocalizedStringResource = "Get Cart"
    static let description = IntentDescription("Says what is in the person's cart and what it costs.")

    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let answer = await tool.answer { describe(try await MyAPI.shared.cart()) }
        return .result(value: answer, dialog: "\(answer)")
    }
}
```

The `@available` line lets the tool compile in an app that targets iOS 17 or later. If your app targets 27.3, leave it out. Siri calling the tool from an app with an older deployment target hasn't been run on a phone yet.

`answer` returns your string, or the sentence Siri should say instead. Use `run` when you need the value itself. It throws a `ToolFailure`, and `failure.reply(appName:)` gives the sentence.

**How failures are classified:**
1. The `classify` closure you pass. Return `nil` to fall through to the rules below.
2. A `ToolFailure` you throw yourself.
3. `CancellationError`, `URLError.timedOut` or `URLError.cancelled`: `.timedOut`.
4. Any other `URLError`: `.unreachable`.
5. An error that wraps one of those: the same as what it wraps. This covers Alamofire, Moya, Apollo iOS and Swift OpenAPI Generator, which put `URLError` inside an error of their own.
6. Anything else, such as a server's error status: `.failed`.

The kit doesn't depend on any of those libraries: it looks at the errors an error stores or declares as its cause. `classify` still sees the library's own error first. Before 0.6.0, wrapped errors counted as `.failed` unless you unwrapped them in `classify`.

| Failure | What Siri says |
|---|---|
| `.timedOut`, `.unreachable` | "Couldn't reach Sample App right now." |
| `.failed` | "Sample App couldn't do that right now." |

Pass `replies: ToolReplies` to use your own wording.

**Speaking the answer, or handing it to Siri.** `.result(value:dialog:)` makes Siri say your sentence word for word and end its turn. That suits a tool that answers a question on its own. For a tool Siri should use inside a bigger request, such as "what's in my cart, and is the first item in stock?", return only the value:

```swift
func perform() async throws -> some IntentResult & ReturnsValue<String> {
    .result(value: await tool.answer { describe(try await MyAPI.shared.cart()) })
}
```

Siri then words the reply itself and can call another tool first. On a phone, Siri chained two value-only tools in 5 of 5 runs and two dialog tools in 0 of 5 ([docs/spikes/app-skills-bundle.md](docs/spikes/app-skills-bundle.md#device-runs)). Because Siri picks the wording, evaluations of a value-only tool should check for the value, not a fixed sentence.

**Time budget:**
- Siri waits for `perform()`, so `SiriTool` gives up after 10 seconds by default (`timeout:`), or as soon as Siri cancels the call, and reports `.timedOut`.
- It stops waiting but doesn't cancel your code, so work like saving to a cache still finishes. Your code may keep running briefly after Siri has moved on.

### Showing what the tool did

<img src="docs/tool-outcome.png" width="402" alt="The example app's screen: Ready, then Tool calls: none, then a suggested question to ask Siri.">

*The example app on the Simulator, before any tool call. The "Tool calls" line is `ToolOutcomeView()`; each call's outcome replaces "none".*

Each call reads like this: "succeeded (served from cache) at 3:01:22 PM [GetCartIntent 0.4 s]". The bracket holds the tool's name and how long it took. In debug builds it also holds the kind of error, as in "[GetCartIntent 0.0 s, NSURLErrorDomain -1003]", and never the error's message or a URL. The name is the file the call was made from. Pass `named:` to `answer` or `run` to choose another.

`SiriTool` records each call's outcome: "succeeded", "timed out", "unreachable" or "failed". Add details from your own code with `ToolOutcomeLog.standard.note("served from cache")`. They appear with the outcome, as in "succeeded (served from cache)". A note belongs to the `SiriTool` call whose code made it. Notes made outside a call, or after a call has timed out, are dropped.

The log keeps every call since it was last cleared, oldest first, so a run where Siri chains tools shows each one: "failed (productId 99999) at 3:01:40 PM; succeeded at 3:01:50 PM". SyrupAIEvalKit launches the app with `ToolOutcomeLog.clearArgument` before every run, which empties the log, so each run shows only its own calls. Outside evaluations the log keeps the newest 20 calls and says how many older ones it dropped.

Add `ToolOutcomeView()` (debug builds only) to your app so evaluations can read it. If you build your own view, show `ToolOutcomeLog.label()` with the accessibility identifier `ToolOutcomeLog.accessibilityIdentifier`. To show the calls some other way, use `ToolOutcomeLog.standard.summary`; `last` holds only the newest call, so a run that chains tools would report only its final call.

### Getting every call in your own code

Pass `onCall` to send each call to your own logs or analytics:

```swift
private let tool = SiriTool(appName: "Sample App", onCall: { call in
    logger.info("\(call.tool) \(call.outcome) in \(call.seconds) s")
})
```

`SiriTool` gives it a `ToolCall` once per call, before Siri gets the answer, so it must return at once. Hand slow work to a `Task`. `ToolCall.error` is the whole error as text, so it may hold private data such as a URL with a token in it. The outcome log never stores it.

## Tools that need the person to be signed in

SyrupAIKit has no sign-in code. Your tool calls your app's own API client, with the auth it already uses.

- **Save tokens a locked phone can read.** See [Rules learned on a device](#rules-learned-on-a-device).
- **Refresh an expired token at most once per call, and never loop.** Do it in your app's own auth code, through the path the rest of the app uses. A second refresh path can race the app's networking, and APIs that issue a new refresh token on every refresh reject the second use of the old one.
- **Only a rejected refresh (400, 401 or 403) means signed out.** A server error or a network failure doesn't.
- **Say what to do when the person is signed out.** SyrupAIKit has no signed-out failure. Today you can:
  - throw your own error. The rules above count it as `.failed` (or map it in `classify`), and Siri says "Sample App couldn't do that right now.";
  - also pass `replies:` with a `failed` sentence such as "Open Sample App to sign in again." That sentence then covers every `.failed` error, not only sign-out;
  - or return that sentence from your own code inside `answer`, with `ToolOutcomeLog.standard.note("signed out")`. The outcome then reads "succeeded (signed out)".

The example app uses a public API with no sign-in, so none of this has been tested through Siri on a device.

## Rules learned on a device

- **Answer within a few seconds.** Siri waits for your tool, and `SiriTool` enforces the budget.
- **A tool that returns a dialog ends Siri's turn.** Siri won't chain it with another tool. Return only the value from any tool that Siri should combine with others, including every tool an App Skill names.
- **Save tokens a locked phone can read.** Siri can run your tool while the phone is locked. A Keychain item saved with `kSecAttrAccessibleWhenUnlocked`, the default in some secure-storage libraries, can't be read then, and the tool fails. Only `kSecAttrAccessibleAfterFirstUnlock` and `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly` can be read while the phone is locked.
- **Index what identifies a record (id, name, synonyms), never the answer the tool exists to give.** Otherwise Siri answers from the Spotlight index instead of calling your tool.
- **Siri asks once before it sends unnamed requests to your app.** The first time a request doesn't name the app, Siri replies "I can help you with requests like that in <App> from now on. Is that OK?" and calls no tool. After one yes, that device sends such requests straight to your tool, without asking again. Name the app in required evaluations so they don't depend on whether the phone has said yes.

## Check before you need a phone

Most tool bugs have nothing to do with which tool Siri picks. Two checks find them on the Mac. Both need 0.5.0 or later.

| Check | What it finds | What it can't show |
|---|---|---|
| `syrup-ai-eval check` on a built app | A tool that compiled out, a missing description, a tool Siri won't chain | Whether the tool works |
| A tool check on the Simulator | A failing API call, a wrong answer | Whether Siri picks the tool, or what Siri says |
| A Siri evaluation on a phone | Whether Siri calls the tool and says its answer | |

### Read the built app

```bash
xcodebuild build -project MyApp.xcodeproj -scheme MyApp \
  -destination 'generic/platform=iOS Simulator' -derivedDataPath build
swift run --package-path <syrup-ai-kit checkout> syrup-ai-eval check \
  build/Build/Products/Debug-iphonesimulator/MyApp.app --expect GetCartIntent
```

It lists each tool with its description, its parameters, whether it speaks its answer and whether it returns a value. Then it lists the problems it found and the findings of Apple's `sirimetadataanalyzer`, which comes with Xcode 27.3:

```text
1 tool for Siri in SyrupAIKitExample.app

GetCartIntent: Get Cart
  Description: Tells the person what is in their shopping cart and what it costs.
  Parameters: none
  Speaks its answer: yes, so Siri will not chain it
  Returns a value: yes

Problems: none

Apple's findings: none
```

- `--expect A,B`: fails when one of these intents is missing or isn't a tool.
- `--tools siri-tools.json`: expects the intent of every entry in an Expo app's declaration.
- `--strict`: also fails on any of Apple's findings.

A text that only a string catalog holds shows as its key, such as `cart.title`.

**Exit codes:** 0 no problem; 1 problems; 2 the app couldn't be checked, or `--strict` was set and Apple's analyzer gave no findings to read; 64 bad usage.

### Run a tool on the Simulator

`runTool` runs one tool in your app directly, without Siri:

```swift
import SyrupAIEvalKit
import Testing

private let harness = SiriAppHarness(
  bundleIdentifier: "com.example.myapp",
  readyWhen: .labelBegins("app-status", with: "Ready")
)

@Suite(.serialized)
struct ToolChecks {
  @Test func cartToolAnswers() async throws {
    let run = try await harness.runTool("GetCartIntent")
    #expect(run.value?.contains("Motorcycle") == true)
    #expect(run.outcome?.hasPrefix("succeeded") == true)
  }
}
```

Put it in your UI test target and run `xcodebuild test` on an iOS 27.3 Simulator. Pass parameters by name: `harness.runTool("SearchProductsIntent", ["query": "milk"])`. `run.value` is the string the tool returned. `run.outcome` is what `ToolOutcomeView()` showed for this run.

- **It really performs the tool.** A direct run accepts `requestConfirmation` by itself, so a tool that writes really writes. Don't check a tool that changes something unless the app is using test data.
- **Put Siri evaluations in the same target behind `#if canImport(SiriEvaluations)`.** Apple doesn't ship that framework for the Simulator.
- **One set of switches per test process on the Simulator.** A check that turns on an `EvalSwitch` after another launch throws `ToolCheckError.switchesDiffer`. Run that suite in its own `xcodebuild test -only-testing:` call. The [example](Example/README.md#check-the-tool-on-the-simulator) shows how.

## Testing with Siri Evaluations

```swift
import AppIntentsTesting
import SyrupAIEvalKit
import SiriEvaluations
import Testing

private let getCartIntent = IntentDefinitions(bundleIdentifier: "com.example.myapp").intents["GetCartIntent"]
private let harness = SiriAppHarness(
  bundleIdentifier: "com.example.myapp",
  readyWhen: .labelBegins("app-status", with: "Ready")
)

@Test(.evaluates(ToolEvaluation(
  name: "Cart, repeated",
  harness: harness,
  dataset: .repeating(times: 5) {
    SiriScenario {
      UserTurn("In Sample App, what's in my cart?") {
        Calls { getCartIntent }
        SiriResponse(.contains("motorcycle", caseSensitive: false))
      }
    }
  }
)))
func callsCartToolEveryTime() async throws {
  try expectAllPass(.intents, .siriResponse)
}
```

Before each run, `ToolEvaluation` launches the app and waits for the ready signal, up to 90 seconds. It then applies `before:` (for example, `.waitFor(.seconds(70))` until a cache expires), runs the scenario, and saves the tool's outcome as an attachment named `siri-ai-eval-outcome`.

### Prove the checks can fail, and measure without the app's name

A pass rate is only worth trusting when the same checks fail once the tool is broken. Break the app at launch with an `EvalSwitch`, never with a code edit you have to remember to revert:

```swift
// Shared by the app and the UI test target.
extension EvalSwitch {
  static let badHost: EvalSwitch = "bad-host"
}

// In the app's own code. Builds without either condition, such as an App Store archive, compile the check out.
static var baseURL: URL {
  #if DEBUG || SIRI_AI_EVAL_SWITCHES
  if EvalSwitch.badHost.isOn() { return URL(string: "https://unreachable.invalid")! }
  #endif
  return URL(string: "https://api.example.com")!
}

// In the UI test target: same scenario, app launched with the switch on.
@Test(.evaluates(ToolEvaluation.negativeControl(
  name: "Cart, bad host",
  harness: harness,
  turningOn: .badHost,
  dataset: .repeating(times: 2, cartScenario)
)))
func replyCheckFailsWithBadHost() async throws {
  try expectAllFail(.siriResponse)
}
```

`expectAllFail` passes only when the metric failed in every run. The harness launches the app with `--siri-ai-eval-switch=bad-host`, and relaunches it before every run, so the switch never leaks into other evaluations.

An Expo app's evaluations run a Release build, where `DEBUG` is off, so a `#if DEBUG` check never reads the switch and the negative control can't fail. The Expo plugin lets the evaluation build, and only that build, compile the check: pass `SIRI_AI_EVAL_SWITCHES=YES` to `xcodebuild test`. Tools generated by the plugin's `tools` option already honour `bad-host`. See [Negative controls in an Expo app](expo-plugin/README.md#negative-controls-in-an-expo-app).

To measure whether Siri picks your tool when the person doesn't name your app, ask the same question both ways with `ToolQuestion`:

```swift
private let cartQuestion = ToolQuestion("What's in my cart?", appName: "Sample App")
// cartQuestion.namingApp      == "In Sample App, what's in my cart?"
// cartQuestion.withoutAppName == "What's in my cart?"

@Test(.evaluates(ToolEvaluation.appNotNamed(
  name: "Cart without the app's name",
  harness: harness,
  question: cartQuestion,
  times: 5,
  scenario: cartScenario  // (String) -> SiriScenario
)))
func cartToolWithoutTheAppName() async throws {}
```

It's a separate, informational evaluation, not runs mixed into the required one. Siri may fairly ask which app you mean, so a low rate here is a finding, not a regression, and mixing it in would drag down the required pass rate. Don't assert it.

The rate depends on the phone. Until someone says yes to Siri's "from now on" prompt, it's 0%: Siri asks and calls nothing. After one yes, the same phone sends the question to your tool every time. Say which state the phone was in when you report it.

Both helpers tag the evaluation's name (`[negative control]`, `[informational]`), so the tag reaches the result bundle and Xcode's report too.

Summarize the results:

```bash
swift run syrup-ai-eval summarize cart.xcresult [--json] [--fail-on any|real]
```

It prints each run's tool calls, reply, intents check, reply check, recorded outcome, and whether the run was cut short ("the run ended before all of its results arrived").

Here is the example app's report from an iPhone 16 Pro on Dec 5, 2026, cut down to one run per evaluation:

```text
Cart contents from the demo API, repeated
  Run 1: GetCartIntent: yes | reply: "From SyrupAIKit Example: Your cart has 4 products, $13,037.88: Blue Frock, Generic Motorcycle, iPhone 6, Baseball Ball." | intents check: pass | reply check: pass | outcome: succeeded at 11:48:12 AM
  Apple pass rate: 100%
  Real pass rate: 100% (5 of 5 complete runs)

Cart contents with a bad host [negative control]
  Negative control: passes when the reply check fails. Reply check failed in 2 of 2 complete runs: as expected.
  Run 1: GetCartIntent: yes | reply: "From SyrupAIKit Example: Couldn't reach SyrupAIKit Example right now." | intents check: pass | reply check: fail | outcome: unreachable at 11:49:28 AM
  Apple pass rate: 0%
  Real pass rate: 0% (0 of 2 complete runs)

Cart contents without the app's name, repeated [informational]
  Informational: not counted toward the exit status.
  Run 1: GetCartIntent: yes | reply: "From SyrupAIKit Example: Your cart has 4 products, $13,037.88: Blue Frock, Generic Motorcycle, iPhone 6, Baseball Ball." | intents check: pass | reply check: pass | outcome: succeeded at 11:49:57 AM
  Apple pass rate: 100%
  Real pass rate: 100% (5 of 5 complete runs)
```

This report is from 0.4. Newer versions also say in the control's line whether the tool ran and failed.

The negative control's 0% is the pass: its reply check failed in every run, as it should with a bad host. The informational evaluation scored 100% because someone had already said yes to Siri's "from now on" prompt on this phone.

It also flags complete runs where the reply check passed but an expected tool wasn't called: "answered without calling the tool". Siri most likely answered from what your app indexed in Spotlight, so your tool's code never ran. Index only what identifies a record. If the app logged a call in that run, the line says "expected call not recorded, but a tool of the app ran" instead.

Two more lines point at runs that prove nothing:

- **"did not start":** the app crashed or never showed its ready signal, so Siri was never asked. The run is left out of the real pass rate, and the evaluation fails.
- **"failed, and no evaluation result shows why":** a failed tool check, a test that stopped before Siri answered, or a test whose evaluations all pass but something else in it failed. It counts as a failure. For a parameterized test, the line names the argument.

Under a tagged evaluation's name it adds a line. An informational evaluation is never counted toward the exit status. A negative control passes only when the reply check failed in every run it counts. Under `--fail-on real`, that means every complete run, and at least one run must be complete. When the outcomes were recorded, its line also says whether the tool ran and failed. If neither Siri nor `SiriTool` recorded a call, the control proves nothing and fails. The JSON output has a `kind` field: `required`, `informational` or `negative control`. Three optional fields appear when they apply: `controlProof` (`toolFailed`, `toolRan` or `toolNeverRan`), `failure` and, on a run that didn't start, `error`.

It prints two pass rates:

- **Apple pass rate:** Xcode's number, which counts runs that were cut short as failures.
- **Real pass rate:** runs that were cut short are left out.

**Exit codes:**
- 0: everything passed.
- 1: a run failed. With `--fail-on any` (the default), that includes runs that were cut short; with `--fail-on real`, only complete runs count. In both modes, a run that did not start, a failed test that no evaluation result explains and a negative control with no recorded call also fail.
- 2: the result bundle has no evaluations or can't be read, or its evaluations are all informational and none of their runs started.
- 64: bad usage.

The [example app](Example/) shows all of this working against a real API.

## Verified on a device

Run on Nov 12, 2026 on an iPhone 16 Pro on iOS 27.3 beta, with Xcode 27.3 beta (27C5020n), using the example app at 0.3.0 against DummyJSON's public cart:

| Evaluation | Runs | Apple pass rate | Real pass rate | What Siri did |
|---|---|---|---|---|
| Cart from the demo API | 5 | 100% | 100% (5 of 5) | Called `GetCartIntent` and read the cart in all 5 |
| Cart with a bad host (negative control) | 2 (1 complete) | 0% | Passed: the reply check failed, as expected | Called `GetCartIntent` and said "Couldn't reach SyrupAIKit Example right now." Outcome: "unreachable" |
| Cart without the app's name (informational) | 5 | 0% | 0% (0 of 5) | Asked to handle such requests in the app from now on, and waited for a yes |
| Cart without the app's name, after saying yes once (informational) | 5 | 100% | 100% (5 of 5) | Called `GetCartIntent` and read the cart without asking |

Later the same day, a two-turn run answered the prompt with "Yes". Siri called `GetCartIntent`, and in the next four runs it answered the unnamed question from the tool without asking. That yes is why the last row passes ([#27](https://github.com/airowe/syrup-ai-kit/issues/27)).

The 0.2.0 example passed the cart evaluation 5 of 5 on the same phone on Nov 11.

The same day, a fresh Expo app on `expo-syrup-ai-kit@0.3.1` tried tools that return only a value, an enum parameter and a write action with confirmation. Details are in [docs/spikes/tool-codegen.md](docs/spikes/tool-codegen.md#device-run-2-value-only-tools-an-enum-a-failure-and-a-write-action).

| Evaluation | Runs | Real pass rate | What Siri did |
|---|---|---|---|
| Two generated value-only tools, chained | 5 | 60% (3 of 5) | Chained them in 3. In 2 it picked a third tool whose enum case "Phones" matched the request. |
| One generated value-only tool | 5 | 100% (5 of 5) | Worded the answer itself |
| Generated tool with an enum parameter | 5 | 100% (5 of 5) | Filled `laptops` from "what laptops do you sell?" |
| Write tool with confirmation, answered "Yes" | 5 | 100% (5 of 5) | Asked to confirm, then added to the cart and said the new total |
| The same, answered "No" | 2 | Passed: the total was never said | "OK. I won't add that to your cart." |

## Upgrading from 0.5

Your tool code compiles unchanged. One behaviour changed:

- **Errors that wrap a `URLError` or a `ToolFailure`** now get the answer for what they wrap, such as `.unreachable`. They used to be `.failed`. What your own `classify` returns still wins.

## Upgrading from 0.4

The change above applies too. Your tool code compiles unchanged. These behaviours also changed:

- **Outcome lines** end with a bracket: "succeeded at 3:01:22 PM [GetCartIntent 0.4 s]". The first word is unchanged, so `hasPrefix("succeeded")` still works. In debug builds the bracket holds the kind of error.
- **`summarize` exits 1 for some bundles that passed.** They hold a failed test that no evaluation result explains, or a negative control in which no call was recorded. A bundle whose runs never started now prints a summary and exits 1. It used to exit 2.
- **`SyrupAIEvalKit` builds for the Simulator,** where it offers tool checks but no Siri evaluations.
- **Expo apps:** the plugin now stops prebuild on options and tool names it used to accept. See [its upgrade notes](expo-plugin/README.md#upgrading-from-04).

## Upgrading from SiriAIKit 0.2.0

SiriAIKit is now Syrup AI Kit, and 0.3.0 is the first release under the new name. The types (`SiriTool`, `ToolFailure`, `SiriToolOutcome`) keep their names.

- **Swift package:** `https://github.com/airowe/syrup-ai-kit` (the old URL redirects). Products: `SyrupAIKit`, `SyrupAIEvalKit`. Change `import SiriAIKit` to `import SyrupAIKit`, and `import SiriAIEvalKit` to `import SyrupAIEvalKit`.
- **Command-line tool:** `swift run syrup-ai-eval summarize …`, was `siri-ai-eval`.
- **Expo plugin:** the npm package is `expo-syrup-ai-kit`, was `expo-siri-ai-kit`. Change the name in `app.json` plugins and `package.json`.
- **Agent skills:** the plugin is `syrup-ai-kit@syrup-ai-kit`, and the Expo skill is `expo-syrup-ai-kit`. The `siri-ai*` skills keep their names.

- **`ToolFailure.signedOut`:** removed, along with its reply and recorded outcome. Map those errors to another `ToolFailure` in `classify`, or let them fall through to `.failed`.
- **`ToolReplies`:** takes `unreachable:` and `failed:` only.
- **`KeychainLockCheck`:** removed.

## Upgrading from 0.1.0

0.2.0 removed SiriAIKit's networking layer. Your app's own networking handles requests now.

- **`ToolHTTPClient`, `TokenAuthenticator`, `HTTPMethod`:** wrap your existing API call with `SiriTool.answer` or `SiriTool.run`.
- **`KeychainTokenStore`, `TokenStore`, `Tokens`, `KeychainAccessibility`:** removed. Keep what they stored in your app's own code.
- **`ToolError`:** replaced by `ToolFailure`. `.rejected` and `.invalidResponse` became `.failed`, and `.keychain` is gone.
- **Outcomes:** details are no longer recorded automatically. Use `ToolOutcomeLog.standard.note(_:)` from your code.

## Agent skills

Syrup AI Kit ships skills that teach coding agents to find, build and test Siri AI tools: `siri-ai-discover`, `siri-ai-tool`, `siri-ai-eval` and `expo-syrup-ai-kit`. `siri-ai-discover` chooses which tools an app should have, in Expo, React Native and native Swift apps (see [Find your app's Siri tools](#find-your-apps-siri-tools)). The others cover the checks agents miss without them, such as answers left in the Spotlight index.

In Claude Code:

```
/plugin marketplace add airowe/syrup-ai-kit
/plugin install syrup-ai-kit@syrup-ai-kit
```

For other agents, copy the folders in [`skills/`](skills/) and [`expo-plugin/skills/`](expo-plugin/skills/) into the agent's skills directory. The `expo-syrup-ai-kit` npm package also includes the Expo skills, under `node_modules/expo-syrup-ai-kit/skills/`.

## Development

See [CONTRIBUTING.md](CONTRIBUTING.md) for how to send a change.

```bash
swift test                     # SyrupAIKit, SyrupAIEvalKit and summary tests, on the Mac
scripts/typecheck-readme.sh    # the first tool above compiles as pasted
xcodebuild build -scheme SyrupAIEvalKit -destination 'generic/platform=iOS'
xcodebuild build -scheme SyrupAIEvalKit -destination 'generic/platform=macOS'
```

The tests run on the Mac rather than the Simulator, because booting the iOS 27.3 beta Simulator crash-looped its `identityservicesd`. They don't need macOS 27.3: code that uses Apple's evaluation frameworks, which can't load on an older Mac, is only built, not tested.

## License

[MIT](LICENSE)
