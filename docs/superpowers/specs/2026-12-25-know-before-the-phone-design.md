# Know before the phone: design

Date: 2026-12-25. Branch: `feat/kit-next-level`, cut from `main` at `7df9635`. Revision 2, after a review of
revision 1 found 35 problems that held. Revision 3 records what the build changed; see "Changed while building".

## Why

Every proof the kit offers today needs an iPhone on iOS 27.3 with Siri AI, at 12 to 60 seconds a run. Most tool
bugs have nothing to do with Siri's choice of tool: a tool that compiled out, a bad description, a failing API call,
a wrong reply sentence. This work adds three places to catch those before the phone (prebuild, the built app, the
Simulator), makes the phone summary harder to misread, and records enough about each call to say what happened.

## Goals

1. An Expo prebuild that stops on wrong options and warns when tools will not compile.
2. Discovery's `siri-tools.json` is accepted by the plugin as written: tools that read and answer are generated,
   tools marked hand-written are skipped.
3. A command that reads a built app and says what Siri will see.
4. A tool can be run on the Simulator without Siri, from a test.
5. The summary never exits 0 when a test produced no result, and a negative control that proved nothing says so.
6. Each tool call records its tool, its duration and the kind of error, and the app can observe it.
7. The README's first tool compiles as pasted.

## Non-goals

- A one-command device run (`run`, `doctor`), generated evaluations, keeping the app's deployment target, built-in
  fault switches, a `confirm` field. Each needs a phone run or an owner decision first.
- A failure that carries its own sentence (`ToolFailure.saying`). The owner removed `ToolFailure.signedOut` on
  purpose in 0.3.0, so a free-text failure is the owner's call, and whether Siri speaks it needs a phone.
- `os.Logger` output, `check --json`, `check --const-values`, and a warning for deferred entity properties (it
  rests on two sample values of an undocumented integer).
- Any change to what a Siri evaluation asserts.
- A new dependency, a version bump, a tag, or a change to the plugin's `DEFAULT_VERSION`.

## Anti-goals

- A check that reports a pass rate without Siri. A Simulator tool check proves the tool, not Siri's choice of it.
- Error text, a URL or an associated value stored on disk, in any build.
- A changed outcome line that breaks `hasPrefix("succeeded")` in anyone's evaluation.
- A generated tool that changes something without asking Siri to confirm.

## Constraints

- No iPhone is used in this work. What needs one is listed under "Not verifiable here".
- Apple's 27.3 APIs post-date the builders' training. The installed SDK's `.swiftinterface` files and the tools'
  own `--help` are the ground truth, not memory.
- Fixtures cut from real builds or bundles hold no home-folder path, user name, team ID, device name or UDID. A
  test enforces it (section 4).
- TDD: a failing test first, for every behaviour.
- Generated Swift uses only API that exists in SyrupAIKit 0.4.0, because an Expo app can still pin the kit to 0.4.x. The plugin's default is 0.5.x from 0.5.0.

## Approaches considered

1. **One rung at a time, each its own release.** Lowest risk, but the rungs share the outcome line and the docs
   story, so the shared parts would be designed three times.
2. **All rungs in one change, built in parallel on separate file sets (chosen).** The shared reader lands first;
   four builders then work on disjoint files; one review pass covers the whole diff.
3. **Only the two top-scored ideas (Simulator check and build check).** Leaves the false green in the summary and
   the discovery-to-plugin dead end in place, both of which were reproduced.

## Shared contract: the outcome line

```
label   = "Tool calls: " summary            ; readers also accept "Last tool call: " and no prefix
summary = "none" | [dropped "; "] call *("; " call)
dropped = "1 earlier call not shown" | N " earlier calls not shown"
call    = outcome [" (" notes ")"] " at " time [" [" tool " " seconds " s" [", " kind] "]"]
outcome = "succeeded" | "timed out" | "unreachable" | "failed"
notes   = note *("; " note)
time    = locale-dependent text. Readers never parse it.
tool    = the tool's name; any Character other than a letter, a digit, "_", "." or "-" is written as "_"
          (letter and digit are Swift's Character.isLetter and Character.isNumber; writer and reader use the same test)
seconds = one fraction digit, "." as the separator whatever the locale: "0.4"
kind    = debug builds only. The error's kind, never its values. At most 60 characters; ";", "[" and "]" removed
```

`0.4.x` lines have no bracket. Every reader accepts both.

**Writer rules** (`SyrupAIKit`). The outcome word stays first and the bracket is appended after the time. A line
break in a note becomes a space. A parenthesis in a note that has no partner in the same note is written as a
square bracket (`(` as `[`, `)` as `]`), so the parentheses of the notes always pair and a reader can find where
the notes end. Notes are otherwise unchanged. (`0.4.x` kits write an unpaired parenthesis as it is; such a line
reads as unknown or, rarely, as other calls, and no reader can prevent that.) `kind` is the Swift type name, then the case name
for an enum (`DecodingError keyNotFound`, `APIError rejected`), or the domain and code for an `NSError` or a
bridged error such as `URLError` (`NSURLErrorDomain -1003`). It never holds an associated value, a message or any
part of a URL. "Debug build" means the kit itself compiled with `DEBUG`; an Expo evaluation build is a Release
build and shows no kind.

**One reader.** `ToolOutcomeLine` in `SyrupAIEvalCore`, `package` access, used by the Simulator check and by the
summary:

```swift
package enum ToolOutcomeLine {
    package struct Call: Equatable, Sendable {
        package let outcome: String     // one of the four words
        package let notes: String?      // the text between the parentheses
        package let tool: String?       // nil for a 0.4.x line
        package let seconds: Double?
        package let text: String        // the whole call as written
    }
    package struct Parsed: Equatable, Sendable { package let dropped: Int; package let calls: [Call] }

    /// nil when the text is not in the kit's format ("unknown").
    package static func parse(_ text: String) -> Parsed?
    /// The calls `now` has that `before` did not, oldest first. nil when either text is unknown.
    package static func gained(from before: String, to now: String) -> [Call]?
}
```

**Reader rule.** Strip the label prefix if present. `none` is no calls. Remove the dropped part if present. A call
is an outcome word; then, if `" ("` follows, the notes, which end at the parenthesis that closes that one
(parentheses nest); then `" at "`. The call runs to the next `"; "` after its notes that is followed by an outcome
word and then `" ("` or `" at "`, or to the end. The bracket is the text from the last `" ["` after the call's
`" at "` when the call ends with `"]"`; a bracket of any other shape than the grammar's leaves the call readable
with no tool and no seconds. The time is what lies between `" at "` and the bracket, or the end of the call: it
is never empty and never holds a line break. White space around the whole text is ignored. Text that does not
start with a call, whose parenthesis never closes, whose time is empty or holds a line break, or in which any
call does not read, is unknown. Every caller treats unknown as "not in the kit's format" and keeps today's
behaviour. Callers pass the text as they read it, untrimmed.

`gained` counts: with `total = dropped + calls.count` on each side, the gain is the last `total(now) -
total(before)` calls of `now`; all of them when the total went down (the log was cleared). Before counting it
compares the calls at the positions both texts show (position = dropped + index): if any pair differs in its
text, the log was cleared or its last call replaced (kits up to 0.3.1 keep one call), and every call `now` shows
is gained. A log cleared and refilled with calls of the same text cannot be told from one that did not change.

**Test vectors**, used verbatim by the reader's tests and, where they apply, by the writer's:

| Text | Reads as |
|---|---|
| `none` | no calls |
| `succeeded at 11:48:12 AM` | 1 call: succeeded, no tool |
| `failed (productId 99999) at 3:01:40 PM; succeeded at 3:01:50 PM` | 2 calls: failed, succeeded |
| `2 earlier calls not shown; succeeded (served from cache; retried once) at 3:01:22 PM [GetCartIntent 0.4 s]` | dropped 2; 1 call: succeeded, notes `served from cache; retried once`, tool `GetCartIntent`, 0.4 |
| `failed (retried once; timed out at gateway) at 3:01:22 PM` | 1 call: failed |
| `succeeded (attempt 1; failed (401)) at 3:01:22 PM [A 0.1 s]` | 1 call: succeeded |
| `unreachable at 9:50:45 PM [GetCartIntent 0.0 s, NSURLErrorDomain -1003]; succeeded at 9:50:47 PM [GetCartIntent 0.3 s]` | 2 calls: unreachable, succeeded |
| `timed out at 21:50:45 [Slow 10.0 s]` | 1 call: timed out, tool `Slow`, 10.0 |
| `failed (status :( at 3:01:22 PM; succeeded at 3:01:30 PM` (0.4.x; newer kits write `failed (status :[) at …`) | unknown |
| `read from disk at 9:00:05 AM` | unknown |
| `tool outcome missing` | unknown |

A contract test in `SyrupAIEvalCoreTests` has a real `SiriTool` record a success, a thrown error, a `URLError`, a
timeout and a success with two notes, and `ToolOutcomeLine` reads all five.

## 1. Runtime: a record for each call (`Sources/SyrupAIKit`)

```swift
public struct ToolCall: Sendable {
    public let tool: String           // "GetCartIntent"
    public let outcome: String        // one of the four outcome words
    public let failure: ToolFailure?  // nil when the call succeeded
    public let seconds: Double
    public let notes: [String]
    public let error: String?         // String(describing:) of the thrown error. May hold private data.
                                      // nil on success and on a deadline timeout.
    public init(tool:outcome:failure:seconds:notes:error:)
}

SiriTool(appName:timeout:replies:outcomes:classify:onCall:)   // onCall: (@Sendable (ToolCall) -> Void)? = nil, last
tool.answer(named: String? = nil, fileID: String = #fileID) { … }
tool.run(named: String? = nil, fileID: String = #fileID) { … }
```

- The tool's name is `named` when given, else the last path component of `fileID` without `.swift`.
- `SiriTool(appName: "x") { error in … }` must still bind its trailing closure to `classify`. A test proves the
  binding by behaviour, not only by compiling.
- Time the call with `ContinuousClock`. On a deadline timeout `seconds` is about the timeout; the operation keeps
  running and its late result is dropped, as today.
- `onCall` is called once per call, synchronously, after the outcome is recorded and before `run` returns. Its doc
  comment says it must return at once and hand slow work to a `Task`.
- `ToolCall.error` goes only to `onCall`. The stored line carries the kind, and only when the formatter's internal
  debug parameter is true. That parameter is set from `#if DEBUG` and is never public API. Both forms are tested,
  and one test proves that a `URLError` whose failing URL carries a token leaves no part of the URL in the line,
  and that an enum error's payload is left out.
- `ToolFailure` is unchanged.
- Every existing test passes unedited. This is the compatibility gate.

## 2. Simulator tool check (`Sources/SyrupAIEvalKit`, `Package.swift`, `Example`)

```swift
#if (os(iOS) || os(macOS)) && canImport(AppIntentsTesting) && canImport(XCTest)
@available(iOS 27.3, macOS 27.3, *)
extension SiriAppHarness {
    @MainActor public func runTool(
        _ identifier: String,
        _ parameters: KeyValuePairs<String, (any IntentValueExpressing)?> = [:]
    ) async throws -> ToolRun
}
@available(iOS 27.3, macOS 27.3, *)
public struct ToolRun {
    public let result: ResolvedIntentResult
    public let value: String?    // nil when the tool returns no value or one that is not a String.
                                 // A direct run exposes no dialog.
    public let outcome: String?  // see below
}
public enum ToolCheckError: Error, LocalizedError { case switchesDiffer(launched: [EvalSwitch], requested: [EvalSwitch]) }
```

- `Package.swift`: delete only `"SiriEvaluations"` from the explicit linker list. The framework is still linked on
  a device through its import. Before and after, `otool -L` on a device test bundle must list the same frameworks.
- `SiriAppHarness`, `ReadySignal` and `HarnessError` compile wherever XCTest does. `ToolEvaluation`,
  `ExpectAllPass` and `Repeating` stay behind `canImport(SiriEvaluations)`.
- `HarnessError` conforms to `LocalizedError`: "The app never showed its ready signal; the element showed
  <label>." Today its text in a result file is "The operation couldn't be completed."
- **Launch state** is process-wide, `@MainActor`, private to the kit and keyed by bundle identifier: the switches
  of the last launch, compared as a set, and whether the app shows the outcome label (decided once per launch, so
  the 10-second wait for a missing label is paid once). `launchAndWaitUntilReady()` updates it.
- The first `runTool` launches the app. Later calls with the same switches reuse that launch.
- **On the Simulator a test process launches the app with one set of switches only.** A call with other switches
  does not relaunch. It throws `ToolCheckError.switchesDiffer`, whose description says to run that suite in its
  own `xcodebuild test -only-testing:` call. Reason: the second launch in a test process failed in 9 of 9 logged
  processes on the iOS 27.3 Simulator, more launches in the same test did not recover, and 24 of 24 runs after one
  launch passed. On a device a call with other switches relaunches, as every Siri run does.
- `runTool` calls for one app run one at a time: a second caller waits until the first has read its outcome.
- **Outcome.** `runTool` reads the label just before the run; that reading is the baseline. After the run it polls
  every 250 ms, for at most 3 s, until `ToolOutcomeLine.gained` returns a call. `outcome` is nil when the app
  shows no label, `"none"` when nothing was gained in that time, and the gained calls' text joined with `"; "`
  otherwise.
- A direct run accepts `requestConfirmation` by itself, so a tool that writes really writes. The docs say so, and
  say never to write a tool check for a tool that changes something unless it runs against test data.
- **Example.** Its Siri evaluations go inside `#if canImport(SiriEvaluations)`. Its tool checks sit under one
  parent `@Suite(.serialized)`, because two top-level serialized suites interleave. The bad-host control is a
  nested suite enabled only when the test process has `TOOL_CHECK_SWITCHES=bad-host` in its environment, set with
  `TEST_RUNNER_TOOL_CHECK_SWITCHES=bad-host xcodebuild test … -only-testing:<that suite>`, so a run of everything
  stays green and shows the suite as skipped with the reason. If that variable does not reach the test process on
  this Xcode, leave the suite ungated and document the two commands. No tool is added to the Example, because it
  would change what Siri sees on a phone; a tool with parameters is proven on a scratch copy and the log is kept.
  If a new test file is not picked up by the project as it is, regenerate it with
  `Example/scripts/generate-project.rb`.

Proof: `xcodebuild build-for-testing` of the Example's test scheme for the Simulator (fails today) and for a
device; on an iOS 27.3 Simulator the passing checks pass in one call and the bad-host suite in a second; the
bad-host check fails when the switch is not passed; a call that needs a second switch set in the same process
reports `switchesDiffer`, not a launch failure; a run that gains nothing returns `"none"`; two runs in a row each
get only their own call. Five consecutive runs, with the pass count reported.

## 3. Build check (`Sources/SyrupAIEvalSummary`, `Sources/syrup-ai-eval`)

```
syrup-ai-eval check <App.app> [--expect A,B] [--tools siri-tools.json] [--strict]
```

It prints, for the app: the tools Siri will see (identifier, title, description, each parameter and whether it
has a description, whether the tool speaks its answer, and whether it returns a value); the problems the kit
found; Apple's findings from `xcrun sirimetadataanalyzer <App.app> --format json` with rule, subject, message and
fix text; and a closing line on what a build cannot show (Siri settings, language, region, the usage limit) and
that the kit's own rules do not read extensions, App Clips or watch apps.

- Metadata is read from `<App>/Metadata.appintents/extract.actionsdata`, then
  `<App>/Contents/Resources/Metadata.appintents/extract.actionsdata` (a Mac app).
- A tool is an action whose `systemProtocols` contains `com.apple.link.systemProtocol.ToolIntent`. "Speaks" is
  `outputFlags & 4 != 0`; "returns a value" is a non-null `outputType`. Both are printed for every tool, and
  "Siri will not chain it" follows "speaks" alone. Any other `outputFlags` bit is ignored.
- `--tools` reads only `tools[].name` from the declaration, hand-written entries included, and expects
  `<name>Intent` for each. `--expect` takes intent identifiers.

| Exit | Meaning |
|---|---|
| 0 | Checked, no problem |
| 1 | Checked, problems: the app has no App Intents metadata; no intent is a tool; an expected or declared intent is missing or is not a tool; with `--strict`, any Apple finding |
| 2 | Could not check: the path is missing or is not an `.app` (for an `.xcarchive`, say where the app is inside it); the metadata cannot be read or its layout is not recognised; with `--strict`, Apple's analyzer could not be run or its output could not be parsed |
| 64 | Usage |

- An app with no metadata prints "This build has no App Intents metadata: Siri will see no tools." With `--tools`
  it adds that the build was probably made without `SIRI_AI_PREVIEW=1`; so does metadata that holds none of the
  declared tools.
- It decides from parsed output and never from the analyzer's exit status. If the analyzer is not installed,
  fails or prints something that cannot be parsed, the kit's own rules still run and the output says Apple's
  findings were skipped and why.
- Parsers are pure and lenient: only the keys they need, everything else ignored. Fixtures are JSON reduced by
  hand to those keys, plus one whole file from the Example; a note in the fixtures folder says which build each
  came from.

## 4. Summary: a test with no result is a failure

- After exporting attachments, read `xcresulttool get test-results tests`. A failed test with no `.xcevalresult`
  (absent from the manifest, or present with other attachments only) prints
  `<test>: failed with no evaluation result (a tool check, or an evaluation that stopped before Siri answered).
  <failure text>. Counts as a failure.` and the exit status is 1 under both `--fail-on` modes.
- Match a test node to a manifest entry by identifier URL when both have one, otherwise by test identifier.
  Collect failure messages at any depth. Only a `Failed` result counts. Repetitions are not told apart; say so in
  the output when the manifest shows a repetition above 1.
- **Did not start.** A row with a null `Response` or a `SubjectInferenceError` is a third state, neither complete
  nor cut short. `ignore` never counts as a pass in it. It prints `Run N: did not start: <error text>` and none of
  the check fields, and the test's distinct failure messages are printed once under that evaluation. It is left
  out of the real pass rate and of the complete-run count, shown as
  `Real pass rate: 100% (4 of 4 complete runs; 1 did not start)`. It never counts as a failed reply check.
  Today such a file stops the whole summary with exit 2.
- A required or negative-control evaluation with any run that did not start fails under both modes. A negative
  control with no complete run among its started runs prints "N of M runs did not start, so it proves nothing."
  An informational evaluation stays uncounted; but if the exit status would be 0 and no run in the bundle
  started, it is 2.
- Outcomes are paired, in time order, with the rows that started. They are unmatched only when their count
  differs from the number of started rows.
- `--json` stays a top-level array. A test without a result is a report whose `name` is the test identifier,
  whose `kind` is `required`, with `runs: []` and one new optional key, `failure`. A run that did not start has
  one new optional key, `error`, and `incomplete: false`. Each key is absent when nil; a round-trip test proves
  both.
- When nothing has a result the exit status stays 2 and each failed test's text is printed.
- When test results cannot be read, say so on stderr and behave as today.
- A test in `SyrupAIEvalSummaryTests` fails when any file under `Fixtures` contains `/Users/`, `/private/var/`,
  a UDID-shaped string, or a `deviceName` other than `Test iPhone`.

## 5. Summary: negative controls use the recorded outcome

An outcome is readable when `ToolOutcomeLine.parse` returns a value. "No call in Siri's trace" means no entry of
`toolCalls` is true; an empty `toolCalls` counts as no call.

For a negative control that passes today's rule and has at least one complete run with a readable outcome:

| Case | Line | Exit |
|---|---|---|
| A call failed in at least one readable complete run | "…and the tool ran and failed (unreachable) in 2 of them: as expected." | 0 |
| Every readable complete run has no call in the outcome and none in Siri's trace | "…but no call was recorded by Siri or by SiriTool in N of N complete runs, so it proves nothing." | 1, both modes |
| Everything else | "as expected, but no tool call failed. If the switch was meant to make the tool fail, it didn't; if it only changes the answer, this is what it should show." | 0 |

- With no complete run, or no readable outcome in any complete run, wording and exit status stay as today under
  both modes. A complete run whose outcome is missing or unknown is left out of the counts.
- A negative control's report gains one optional JSON key, `controlProof`: `toolFailed`, `toolRan` or
  `toolNeverRan`; absent when no complete run has a readable outcome.
- A negative control whose reply check passed while every recorded call succeeded adds the cause: the switch
  didn't break the tool; check that the app reads it and that the build compiles it in.
- A required evaluation with the expected call missing and the reply right keeps the Spotlight line only when the
  outcome has no call or is unknown. When a call was logged it says "Expected call not recorded, but a tool of
  the app ran: another tool may have answered, or the call came in another turn." The exit status is unchanged.

## 6. Expo: interface-only entries (`expo-plugin/plugin/src/siriTools`, `withSiriTools.ts`)

An entry answers one way:

| Entry has | Kind | Prebuild writes |
|---|---|---|
| `request` and `reply` | request tool, as today | the tool and its request code |
| neither | interface-only | the tool; its `perform()` calls a function the developer writes |
| `"handWritten": true`, no `request` or `reply` | hand-written | nothing; the developer writes the whole tool in Swift |

`request` without `reply`, or the reverse, stays an error. `handWritten` must be a boolean; `false` is the same
as absent. `javascript` is a reserved, non-empty string that the plugin ignores; with `request` or `reply` it is
a problem (`tools[0]: has "javascript" and "request"; an entry answers one way`).

```json
{ "tools": [
  { "name": "GetUnreadNotifications", "title": "Get Unread Notifications", "description": "…", "parameters": [] },
  { "name": "AddToCart", "title": "Add To Cart", "description": "…", "parameters": [], "handWritten": true }
] }
```

For an interface-only entry prebuild generates the same `@AppIntent(.tool)` type as for a request tool, with this
`perform()`:

```swift
let answer = await SiriToolsGenerated.tool.answer {
    #if DEBUG || SIRI_AI_EVAL_SWITCHES
    if SiriToolsGenerated.badHost.isOn() { throw ToolFailure.unreachable }
    #endif
    return try await SiriToolAnswers.getUnreadNotifications()
}
return .result(value: answer, dialog: "\(answer)")   // .result(value: answer) for "returns": "value"
```

and the developer writes, in their own Swift folder:

```swift
enum SiriToolAnswers {
    static func getUnreadNotifications() async throws -> String { … }
}
```

- The function is the tool's name with its first character lowercased and nothing else changed: `GetURL` gives
  `getURL`, `A` gives `a`. Arguments use the declared parameter names as labels, in declaration order; an enum is
  passed as `<name>.rawValue`, a `String`.
- For an interface-only entry, a name whose function is a word Swift does not accept as a function name
  (`import`, `class`, `init` and the rest of the validator's reserved set, without `open`, `await`, `title`,
  `description` and `perform`, which compile) is a problem.
- Tool names that differ only by case are a problem for every kind: the two would share one file.
- Names whose generated types would clash are problems, for every kind unless stated: a tool named `App` (its
  type would be `AppIntent`); an enum parameter of a generated tool whose type `<Tool><Parameter>` is the type of
  a tool (hand-written ones included), of an earlier enum, a module-level name the generated Swift uses
  (`SiriToolAnswers`, `URLSession`, and so on) or the name of a literal's default type (`StringLiteralType` and
  five like it); an enum case named `allCases`, `typeDisplayRepresentation`, `caseDisplayRepresentations` or
  `defaultResolverSpecification`. A test scans the generated Swift of both samples and fails when it uses a
  module-level name the validator does not refuse.
- A control character in a title, description, reply or URL is written as a Swift escape (`\u{C}`).
- The developer's file needs no `#if`: the generated tool reads `bad-host` itself. Each generated file carries a
  comment with the exact signature to write, followed by two lines: `// The function only reads. A tool that
  changes something is written by hand, asks Siri to confirm with requestConfirmation,` / `// and has
  "handWritten": true in the declaration.` A missing function is a compile error that names it; with no
  `SiriToolAnswers` at all the error is `cannot find 'SiriToolAnswers' in scope`.
- The validator skips the unused-parameter rule and the request defaults for interface-only and hand-written
  entries, and checks everything else.
- These entries are for tools that read something and answer. A tool that changes something, opens the app or
  takes an entity is marked `"handWritten": true` and written in Swift with `requestConfirmation`. The validator
  cannot tell them apart, so the docs and the discover skill carry the rule.
- A pure `declarationNotes(input)` returns at most two lines: how many entries name a `javascript` handler that
  the plugin ignores, and which entries are hand-written and were not generated. The dangerous mod in
  `withSiriTools.ts` prints them once per prebuild with `WarningAggregator.addWarningIOS('expo-syrup-ai-kit',
  note)`; `scripts/generate-siri-tools.js` prints them to stderr. Evaluating the plugin body alone warns zero
  times.
- The fixture lives in its own folder, `plugin/src/__tests__/fixtures/siri-tools-interface/` (declaration,
  approved Swift, a `SiriToolAnswers.swift` that imports only Foundation), so the approved sample and its tests
  stay unedited. `scripts/typecheck-siri-tools.sh` checks it in all four modes. Negative control, in the three
  preview-on modes: with the enum kept and one function removed, `swiftc` must fail and print
  `type 'SiriToolAnswers' has no member '<function>'`; with no `SiriToolAnswers.swift` it must fail and print
  `cannot find 'SiriToolAnswers' in scope`. In the preview-off mode both inputs must pass.
- A Jest test reads the JSON block under `### siri-tools.json` in
  `expo-plugin/skills/siri-ai-discover/SKILL.md` and expects no problems, so the skill and the validator cannot
  drift. Track E changes that one block to the whole-file shape; track D leaves the block alone and edits the
  prose around it.

## 7. Expo: prebuild diagnostics (`expo-plugin/plugin/src/options.ts`, `index.ts`)

- `optionProblems(props)` is pure. Its problems throw from the plugin body, as today's checks do, with every
  problem listed:
  - options that are not a plain object: `the plugin options must be an object`;
  - an unknown name, at the top level or inside `evals` and `skills`, with a suggestion when exactly one known
    name is close: within edit distance 2, or 1 when the name written has four letters or fewer;
  - `tools` set and not a string; `branch` set and not a string (`branch: must be the name of a branch, not 5`);
    `preview` not `true`, `false`, `null` or absent; `version` not like `0.4`, `0.4.2` or `0.5.0-beta.1` (a
    number that prints as two parts is accepted).
  - For `tools`, `evals`, `skills`, `version` and `branch`, the values `undefined`, `null` and `false` mean not
    set and are not problems; so does an empty string for `tools` or `branch`. No other value is ignored: `evals`
    of `0` or `""` reaches the existing `evals.sourceDir` check.
  - `preview` is different: `undefined` and `null` mean not set, and `false` is an explicit off that
    `SIRI_AI_PREVIEW` does not override, as today.
- `previewProblem(props, env)` is pure. `SIRI_AI_PREVIEW` is trimmed and read without case: `1`, `true`, `yes`
  turn the preview on; unset, empty, `0`, `false`, `no` leave it off; any other value is a problem. It is checked
  only when `preview` is not `true` or `false` in the options, and its problem throws inside the Xcode project
  mod, so only an iOS prebuild stops.
- **Listed twice.** `index.ts` stops exporting `createRunOncePlugin`'s result. The default export is a wrapper
  that reads `config._internal?.pluginHistory?.[pkg.name]` and then calls `withRunOnce`. If the plugin already
  ran and this entry has at least one option, it stops with `expo-syrup-ai-kit is listed twice in plugins, and
  the second entry's options would be ignored; keep one entry`. A second entry with no options or `{}` passes.
- **Preview off.** Inside the Xcode project mod, `WarningAggregator.addWarningIOS('expo-syrup-ai-kit', text)`.
  With `tools`, when the declaration generates at least one tool: `the Siri tools in <path> were generated but
  are compiled out, because the preview is off. Expected for an App Store build; to test them, prebuild with
  SIRI_AI_PREVIEW=1`. With `evals` or `skills`, and no tool generated: `the preview is off, so the app's tools
  are compiled out and the evaluations and skills have nothing to call`. When the options set `preview` to
  `false`, the variable would not help, so the two texts are: `the Siri tools in <path> were generated but are
  compiled out, because the plugin options set "preview" to false. Expected for an App Store build; to test
  them, remove "preview" from the options and prebuild with SIRI_AI_PREVIEW=1` and `the plugin options set
  "preview" to false, so the app's tools are compiled out and the evaluations and skills have nothing to call`.
  Not a failure.
- Declaration messages gain a suggestion under the same edit-distance rule, with a small alias table for types
  (`number`, `num`, `integer`, `boolean`, `float`, `text`). `desciption` suggests `description`; `icon` gets
  none, so existing exact strings stay; `any` and `list` get none (they are two changes from `int`).

## 8. Docs: the first tool compiles (`docs/snippets`, `scripts`, `README.md`, CI)

- The README snippet imports `AppIntents` and `SyrupAIKit`, carries
  `@available(iOS 27.3, macOS 27.3, visionOS 27.3, *)` before `@AppIntent(.tool)`, and has a description. The
  wording: the tool compiles in an app that targets iOS 17 or later; Siri calling it from such an app has not
  been run on a phone.
- The checked files are `docs/snippets/FirstTool.swift` and `docs/snippets/FirstToolStubs.swift`. The README
  block is found by a marker comment that names the file, and the script fails when the two differ.
- `scripts/typecheck-readme.sh` type-checks the snippet at iOS 17.0, iOS 27.3 and macOS 15.0. Two controls run
  every time: without `@available` it must fail at iOS 17.0, and with `@available(iOS 27.3, *)` alone it must
  fail at macOS 15.0. If the iOS or macOS SDK is missing or below 27.3 it prints what it found and exits 1; it
  never skips.
- CI: two steps after `swift test` in the swift job, this script and
  `expo-plugin/scripts/typecheck-siri-tools.sh`. The runner had Xcode 27.3 (27C47) on 2026-12-18.
- `#if SIRI_AI_PREVIEW` is marked as Expo-only in `INSTALL.md` and `docs/implementing-tools.md`.

## Docs and skills (track D)

Written after the code is merged, in the order they teach: prebuild, build check, Simulator tool check, phone.
The review listed every line that describes old behaviour; that list is the checklist. Both READMEs gain an
"Upgrading from 0.4" section made from "Behaviour changes" below, which also says an Expo app sets `"version"`
to the new release to get the bracket. The "No" confirmation case is reworded everywhere as a required
evaluation with reply-only checks, not a negative control. `CONTRIBUTING.md` gains one line: read the tool
outcome before pasting it.

Skill edits each need a baseline run on the unedited skill that fails and a run with the edit that passes:

| Skill | Task |
|---|---|
| `siri-ai-eval` | "Check the cart tool answers before I get my phone." |
| `siri-ai-tool` | "Add a tool to an app that targets iOS 17." |
| `expo-syrup-ai-kit` | "Prebuild with discovery's file." |
| `siri-ai-discover` (with `native-swift.md`) | "Write the file for an app with one action tool and one read tool." |
| `siri-ai` | "I want proof before I get my phone." |

## Build plan

| Track | Features | Owns |
|---|---|---|
| 0 | the outcome line reader | `Sources/SyrupAIEvalCore/ToolOutcomeLine.swift`, its tests, the contract test, the `Package.swift` dependency lines (`SyrupAIEvalSummary` on `SyrupAIEvalCore`; `SyrupAIEvalCoreTests` on `SyrupAIKit`) |
| R | 1 | `Sources/SyrupAIKit`, `Tests/SyrupAIKitTests` |
| K | 2 | `Package.swift` (linker list), `Sources/SyrupAIEvalKit`, `Example` (not its README) |
| S | 4, 5, 3 | `Sources/SyrupAIEvalSummary`, `Sources/syrup-ai-eval`, `Tests/SyrupAIEvalSummaryTests` |
| E | 6, 7 | `expo-plugin/plugin`, `expo-plugin/scripts`, the one JSON block in the discover skill |
| D | 8, docs, skills | every `.md`, `docs/snippets`, `scripts/`, `.github/workflows/ci.yml` |

Track 0 lands first. R, K, S and E then run in parallel and do not touch each other's files. After they are
merged, one step re-runs `swift build`, `swift test`, `npm test`, `npx tsc`, the type-check script and the
Example's Simulator build, and tightens the contract test to require the tool name and the seconds. Track D
runs last. Nobody edits a version number.

## Behaviour changes for the release notes

- Outcome lines gain a bracket after the time. In debug builds, lines in test logs and result bundles carry the
  error's kind.
- `summarize`: some bundles that exit 0 today exit 1 (a failed test with no result; a negative control in which
  no call was recorded). Some that exit 2 today (a run that never started) now print a summary and exit 1.
- The plugin stops prebuild on options it used to ignore. `SIRI_AI_PREVIEW=true` or `yes`, in any case, now
  turns the preview on, so a build profile that sets either starts producing an iOS 27.3-only build; other
  unrecognised values stop an iOS prebuild. Listing the plugin twice with options on the second entry stops
  prebuild, even when both entries are the same.
- An app that already has hand-written tools must mark those entries `"handWritten": true` before passing
  discovery's file to `tools`, or the build fails with "invalid redeclaration".
- `SIRI_AI_PREVIEW` is trimmed first, so `1` with a space or a line ending around it, which left the preview
  off, now turns it on.
- Two tools whose names differ only by case, such as `GetURL` and `GetUrl`, now stop prebuild: their files would
  be one file on a Mac's disk.
- The declaration check stops prebuild, with the preview on or off, on names it used to accept: a tool named
  `App`; an enum parameter whose type (`<Tool><Parameter>`) is the type of a tool or of another enum, a name the
  generated Swift uses, or the name of a literal's default type; an enum case named `allCases`,
  `typeDisplayRepresentation`, `caseDisplayRepresentations` or `defaultResolverSpecification`. Control characters
  in a title, description, reply or URL are now written as Swift escapes instead of stopping the build.
- A `branch` that is not a string now stops prebuild.

## Changed while building

- **Kind.** The domain is kept only for a `CustomNSError` type's own static `errorDomain` and for the system domains
  `NSURLErrorDomain`, `NSCocoaErrorDomain`, `NSPOSIXErrorDomain`, `NSOSStatusErrorDomain`, `NSMachErrorDomain` and
  `kCFErrorDomainCFNetwork`. Any other `NSError` is its type name and code, because an app can put anything in a
  domain. An enum that describes itself is its type name and code, not its case, because its description could hold
  the payload.
- **Reader.** The space that ends `" at "` may also be the one that opens the bracket.
- **Runtime.** `SiriTool` keeps 0.4's initialiser as a second declaration, so that in Swift 5 mode a trailing closure
  still binds to `classify`. `run(_:)` and `answer(_:)` stay as disfavoured overloads for code that passes them on as
  values.
- **Tool check.** `runTool` retries for up to 10 seconds while the system has not indexed the app's intents.
- **Linker.** Removing `"SiriEvaluations"` from the linker list leaves the device test bundle's frameworks as they
  were. The tool-check code adds one, `AppIntentsTypeSupport`.
- **Expo.** `any` gets no suggestion because it is two changes from `int` and has four letters or fewer.
- **Failed tests.** A failed test is listed when no evaluation result explains it, not only when it left none: a
  parameterized test can leave a passing result for one argument and stop on another. Failures are matched by
  argument. An evaluation explains its test's failure when it fails under `--fail-on any`; an informational one, when
  any of its runs failed. The line now reads "failed, and no evaluation result shows why (…)". Devices and test-plan
  configurations are not told apart.
- **Check.** An intent without a title is read, because schema intents declare none. A text is its `defaultValue`, or
  else its `key`. `--expect` can be repeated; `--tools` can't.
- **Summary.** A negative control with a run that did not start says so after its verdict, because "as expected" on
  its own contradicted the exit status.

## Not verifiable here

- A Siri evaluation on an iPhone after the `Package.swift` change, and a tool check with a second switch set on
  a device.
- Which shape a real automation-mode timeout produces.
- A real `expo prebuild`, where and how often it prints the warnings, and an Expo app built with an
  interface-only tool.
- Siri calling an `@available`-gated tool in an app whose deployment target is below 27.3.
- Whether a clean build check means Siri calls the tool. It does not; only a phone shows that.
- A released iOS 27.3 Simulator runtime: only the beta `24C5037i` is installed.
