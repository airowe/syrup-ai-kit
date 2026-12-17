# Record Parameters Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Let a Siri tool take one of the app's records by its spoken name. The app writes `search` and `records(ids:)`, and SiriAIKit's `SiriRecordQuery` provides the `EntityStringQuery` methods.

**Architecture:**
- Two gates come first: a build check for metadata extraction, then one phone run of a throwaway probe.
- Then the kit gets `SiriTool.lookup` (deadline and classification, recording failures only) and `SiriRecordQuery` with default implementations that delegate to small internal helpers, so they can be tested without static state.
- Last, the Example app gets a real record tool, and the docs and skills are updated.

**Tech Stack:** Swift 6.2 tools, Swift 6 language mode, AppIntents (iOS 27.3 SDK), Swift Testing, Xcode 27.3 beta (27C5020n).

**Spec:** `docs/superpowers/specs/2026-11-11-record-parameters-design.md`

## Global Constraints

- Package floor stays `.iOS(.v17), .macOS(.v15)`. `import AppIntents` is added to SiriAIKit only.
- Default `maxMatches` is `5`. `suggestedEntities()` returns `[]`.
- Lookup failures are recorded as `lookup timed out`, `lookup unreachable` or `lookup failed`. A successful lookup records nothing.
- Probe code is throwaway and named `Probe…`, like `OrderProbe.swift`. It doesn't stay in the Example's pattern.
- No commit without the owner's go-ahead. Use Conventional Commits, with no AI tools named in the message apart from the `Co-Authored-By` trailer.
- Siri can't run on the 27.3 Simulator. Every Siri-behaviour question waits for the owner's phone run.
- If gate 1a or 1b fails, stop. Revise the spec with the owner before any later task.

## Review Focus

1. `search` returns duplicates of one record. Siri should get each record once. Covered by the test `matchesDropDuplicateIds` (Task 4).
2. Siri asks `entities(for:)` with an empty id list. The result should be `[]` without calling `records`. Covered by the test `noIdsSkipsRecords` (Task 4).
3. `maxMatches` set to 0 or a negative number. The result should be `[]`, never a crash from `prefix`. Covered by the test `nonPositiveMaxMatchesGivesNoMatches` (Task 4).
4. Siri cancels the lookup mid-search. The result should be `.timedOut`, recorded as `lookup timed out`, the same as `run`. Covered by the test `cancelledLookupIsTimedOut` (Task 3).
5. The app's `classify` maps an error during a lookup. That mapping should be honoured, the same as in `run`. Covered by the test `lookupHonoursClassify` (Task 3).

---

### Task 1: Gate 1a: does Xcode see a query that conforms through the kit?

**Files:**
- Create: `Sources/SiriAIKit/SiriRecordQuery.swift`. Contains the protocol from the spec's "Step 2" block. For now the default implementations are naive: they call `search` and `records` directly, with no timeout. Task 4 replaces them.
- Create: `Example/SiriAIKitExample/ProbeProductEntity.swift`. Contains `ProbeProductEntity` (`id: String`, `name: String`), `ProbeProductQuery: SiriRecordQuery` over three fixed products ("Oatly Oat Milk 1L", "Oat Milk Barista", "Whole Milk 2L"), and `ProbeAddToCartIntent` with `@Parameter(title: "Product", description: "The product to add, as the person names it, like \"oat milk\".") var product: ProbeProductEntity`. Its `perform` answers "Added <name> to your cart." and calls `ToolOutcomeLog.standard.note` with the product id.
- Modify: `Example/SiriAIKitExample.xcodeproj/project.pbxproj`. Add the probe file to the app target.

- [ ] **Step 1:** Build: `xcodebuild build -project Example/SiriAIKitExample.xcodeproj -target SiriAIKitExample -destination generic/platform=iOS CODE_SIGNING_ALLOWED=NO SYMROOT=<scratchpad>/build OBJROOT=<scratchpad>/obj`
  Expected: `** BUILD SUCCEEDED **`.
- [ ] **Step 2:** Check the metadata: `plutil -p` or `grep` on `<scratchpad>/build/Release-iphoneos/SiriAIKitExample.app/Metadata.appintents/extract.actionsdata` for `ProbeProductEntity` and `ProbeProductQuery`.
  Expected: the entity is listed, and its query is listed with string-query capability. To compare, add a copy of the query that conforms to `EntityStringQuery` directly, diff the two entries, then remove the copy.
- [ ] **Step 3:** Write the result in `docs/spikes/record-parameters.md` (section "1a").
  **Fail:** the query is missing or isn't a string query. Stop and report to the owner.
- [ ] **Step 4:** Commit only with the owner's go-ahead: `feat(spike): probe record parameters through SiriRecordQuery`.

### Task 2: Gate 1b: does Siri resolve a record by name? (owner's phone)

**Files:**
- Modify: `Example/SiriAIKitExample/ProbeProductEntity.swift`. Each of `entities(matching:)` and `entities(for:)` appends a line to `ToolOutcomeLog.standard.note`: `matching "<text>"` and `for <ids>`. Add a probe switch that makes `search` throw `URLError(.notConnectedToInternet)`, using the existing `EvalSwitch` pattern.
- Create: `Example/SiriAIKitExampleEvals/ProbeRecordEvaluationTests.swift`. Four `UserTurn`s, following `OrderProbeEvaluationTests.swift`:
  - "In SiriAIKit Example, add Oatly oat milk to my cart." One match.
  - "In SiriAIKit Example, add oat milk to my cart." Two matches.
  - "In SiriAIKit Example, add almond milk to my cart." No match.
  - The one-match prompt again, with the search-throws switch on.

- [ ] **Step 1:** Build the Evals target for `generic/platform=iOS` with signing off.
  Expected: `** BUILD SUCCEEDED **`.
- [ ] **Step 2:** Stop and ask the owner to run `ProbeRecordEvaluationTests` on their phone and share the `.xcresult`.
- [ ] **Step 3:** Answer the spec's four questions in `docs/spikes/record-parameters.md` (section "1b"), from the notes and the transcript. Then write a revised-defaults paragraph for anything the run contradicts.
  **Fail:** Siri never calls `entities(matching:)`. Stop and report; Tasks 3 to 6 don't run.
- [ ] **Step 4:** If a default changes, edit the spec first and get the owner's yes.

### Task 3: `SiriTool.lookup`

**Files:**
- Modify: `Sources/SiriAIKit/SiriTool.swift`
- Test: `Tests/SiriAIKitTests/SiriToolLookupTests.swift`

**Interfaces:**
- Produces: `func lookup<T: Sendable>(_ operation: @escaping @Sendable () async throws -> T) async throws(ToolFailure) -> T` (internal). It shares `run`'s deadline (`result(of:within:)`) and `classify`. On failure it records `"lookup " + failure.outcome`. On success it records nothing.

- [ ] **Step 1: Write the failing tests** in `SiriToolLookupTests`, built like `SiriToolTests` (fresh `ToolOutcomeLog` per test):
  - `lookupReturnsValueAndRecordsNothing`: `#expect(try await tool().lookup { 7 } == 7)` and `#expect(log.last == "none")`.
  - `lookupTimesOut`: with `timeout: .milliseconds(50)` and an operation that sleeps 2s, it throws `.timedOut` and `log.last.hasPrefix("lookup timed out at ")`.
  - `lookupMapsErrors`, parameterised over three cases:
    - `URLError(.notConnectedToInternet)` gives `.unreachable` and `"lookup unreachable"`;
    - `StubError.any` gives `.failed` and `"lookup failed"`;
    - `ToolFailure.unreachable` gives `.unreachable`.
  - `lookupHonoursClassify`: a `classify` that maps `StubError.any` to `.unreachable` gives `.unreachable`.
  - `cancelledLookupIsTimedOut`: cancelling the calling task while the operation sleeps throws `.timedOut` and records `"lookup timed out"`.
- [ ] **Step 2:** Run `swift test --filter SiriToolLookupTests`.
  Expected: FAIL to compile, "value of type 'SiriTool' has no member 'lookup'".
- [ ] **Step 3:** Implement `lookup`, factoring the shared deadline and classify path out of `run` so both use it. `run`'s recording is unchanged.
- [ ] **Step 4:** Run `swift test`.
  Expected: all pass, including the existing `SiriToolTests`.
- [ ] **Step 5:** Commit with the owner's go-ahead: `feat(siri-ai-kit): add SiriTool.lookup for record queries`.

### Task 4: `SiriRecordQuery` defaults

**Files:**
- Modify: `Sources/SiriAIKit/SiriRecordQuery.swift`. Replace Task 1's naive defaults.
- Test: `Tests/SiriAIKitTests/SiriRecordQueryTests.swift`

**Interfaces:**
- Consumes: `SiriTool.lookup` (Task 3).
- Produces:
  - internal `func recordMatches<E: AppEntity>(_ found: [E], limit: Int) -> [E]`: the first `limit` records with each `id` once, best first; `[]` when `limit <= 0`.
  - internal `func recordsInOrder<E: AppEntity>(_ found: [E], ids: [E.ID]) -> [E]`: `found` in the order of `ids`, each id once, missing ids dropped.
  - The public defaults:
    - `entities(matching:)` = `recordMatches(try await Self.tool.lookup { try await search(text) }, limit: Self.maxMatches)`;
    - `entities(for:)` returns `[]` for empty ids, otherwise `recordsInOrder(try await Self.tool.lookup { try await records(ids: ids) }, ids:)`;
    - `suggestedEntities()` = `[]`;
    - `maxMatches` = `5`.

- [ ] **Step 1: Write the failing tests.** Use a test-only `TestRecord: AppEntity` (`id: String`, `name: String`) and two fixed conforming queries: `EightRecordQuery` (default `maxMatches`) and `TwoMatchQuery` (`maxMatches = 2`). Each has a `static let tool` with its own `ToolOutcomeLog` suite.
  - `matchesCapAtMaxMatches`: `EightRecordQuery().entities(matching: "x")` gives ids `["r1","r2","r3","r4","r5"]`.
  - `maxMatchesOverrideIsHonoured`: `TwoMatchQuery` gives `["r1","r2"]`.
  - `nonPositiveMaxMatchesGivesNoMatches`: `recordMatches(records, limit: 0)` and `limit: -1` are both `[]`.
  - `matchesDropDuplicateIds`: `recordMatches([a, a, b], limit: 5)` gives `[a, b]`.
  - `idsKeepTheOrderAsked`: `recordsInOrder([c, a], ids: ["a","b","c"])` gives `[a, c]`.
  - `idsDropDuplicates`: `recordsInOrder([a], ids: ["a","a"])` gives `[a]`.
  - `noIdsSkipsRecords`: a query whose `records` records a call returns `[]` for `entities(for: [])`, and `records` is never called.
  - `suggestionsAreEmpty`: `try await EightRecordQuery().suggestedEntities()` is `[]`.
  - `searchFailureThrowsToolFailure`: a query whose `search` throws `URLError(.notConnectedToInternet)` throws `ToolFailure.unreachable`.
- [ ] **Step 2:** Run `swift test --filter SiriRecordQueryTests`.
  Expected: FAIL. `recordMatches` and `recordsInOrder` are undefined, and the naive defaults return 8 matches.
- [ ] **Step 3:** Implement the helpers and defaults in `SiriRecordQuery.swift`, with the doc comments from the spec's API block.
- [ ] **Step 4:** Run `swift test`.
  Expected: all pass.
- [ ] **Step 5:** Commit with the owner's go-ahead: `feat(siri-ai-kit): add SiriRecordQuery for record parameters`.

### Task 5: Example app: a real record tool

**Files:**
- Create: `Example/SiriAIKitExample/ProductEntity.swift` (`ProductEntity`, `ProductQuery: SiriRecordQuery` backed by `DemoAPI`) and `Example/SiriAIKitExample/AddToCartIntent.swift`.
- Modify: `Example/SiriAIKitExample/DemoAPI.swift`. Add `searchProducts(_:)` and `products(ids:)` over the existing demo catalog.
- Create: `Example/SiriAIKitExampleEvals/AddToCartEvaluationTests.swift`. The one-match and no-match prompts from Task 2, with expectations taken from the 1b findings.
- Delete: `ProbeProductEntity.swift` and `ProbeRecordEvaluationTests.swift`. Keep `docs/spikes/record-parameters.md`.
- Modify: `project.pbxproj` to match.

- [ ] **Step 1:** Build the app and Evals targets as in Task 1.
  Expected: `** BUILD SUCCEEDED **`. `extract.actionsdata` lists `ProductEntity` and no `Probe…` types.
- [ ] **Step 2:** Run `swift test`.
  Expected: all pass.
- [ ] **Step 3:** Commit with the owner's go-ahead: `feat(example): add a tool that takes a product by name`. Note in the PR that the owner runs `AddToCartEvaluationTests` on the phone before release.

### Task 6: Docs and skills

**Files:**
- Modify: `skills/siri-ai-tool/SKILL.md`. Add a "Records as parameters" section, using the spec's "What the app writes" example. It says three things:
  - The entity holds identity only: id and name, never the answer.
  - `search` returns the best match first.
  - Don't make the entity `IndexedEntity`.
- Modify: `expo-plugin/skills/siri-ai-discover/SKILL.md`:
  - The rejection bullet becomes: "Needs an id the person can't say, and the app has no search for those records".
  - The callable table gains a row: a record parameter needs the search function and its `file:line`.
  - The report's Tools row notes record parameters.
  - These tools stay out of `siri-tools.json` until generator support, and step 5C writes the Swift.
  - Add a Common mistakes row: "Rejecting 'cancel the Riverside booking' when the app can search bookings".
- Modify: `expo-plugin/skills/expo-siri-ai-kit/SKILL.md`. Add one line: record parameters need a Swift tool.
- Modify: `README.md`. Add a short "Records as parameters" section with the example and a link to the skill.

- [ ] **Step 1:** Check that every code block compiles in substance: the names match `ProductEntity.swift` and `SiriRecordQuery.swift` exactly.
- [ ] **Step 2:** Run `swift test` and `cd expo-plugin && npm test`.
  Expected: all pass. Neither changed, which confirms nothing regressed.
- [ ] **Step 3:** Commit with the owner's go-ahead: `docs: teach record parameters in the tool and discover skills`.
