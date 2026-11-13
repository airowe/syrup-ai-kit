# Answer Links Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A SyrupAIKit tool can answer Siri and then open its app at the answer, with the answer sentence highlighted; proven with the local Wikipedia fork on an iPhone.

**Architecture:** The kit gains a pure answer-link value (item URL plus highlight sentence, in text-fragment or query-item form), pure text helpers (find the sentence, split it into fallback pieces, pick the first piece that matches exactly once), a `SiriTool` entry point that returns the link only on success, an App Intents helper that brings the app forward and hands the link to an app-supplied opener, and a log entry for what was shown. Evaluations gain a "from the home screen" option and a reported-only "came forward" field. Wikipedia routes the link and highlights with its own find-in-page.

**Tech Stack:** Swift 6 (language mode 6), Swift Testing, App Intents on iOS 27.3 (Siri AI Developer Preview), NaturalLanguage, SiriEvaluations/XCTest for device evaluations, Xcode 27.3 beta.

**Spec:** `docs/superpowers/specs/2026-11-13-answer-links-design.md`

**Scope:** spec steps 1–3 (Swift kit, evaluation support, Wikipedia demo). Spec step 4 (Expo JS, docs, Expo demo) gets its own plan once this one passes on the device. Releasing 0.5.0 is not in this plan.

## Global Constraints

- Package floor stays iOS 17 / macOS 15; anything using `continueInForeground` or `IntentModes` is `@available(iOS 27.3, *)` and inside `#if canImport(AppIntents) && canImport(UIKit)`.
- Bringing the app forward: `continueInForeground(nil, alwaysConfirm: false)`, called after the answer is computed, outside `SiriTool`'s run and timeout; skipped when the tool failed or timed out.
- The tool's `supportedModes` must be `[.background, .foreground(.dynamic)]` (documented in the doc comment of the opening helper).
- The highlight travels as the whole answer sentence, one per link. Text-fragment form: `#:~:text=<percent-encoded sentence>`. Query-item form: `?<name>=<percent-encoded sentence>`, default name `highlight`.
- Accept rule: a piece is used only if it matches exactly once on the page; if none does, no highlight.
- "Came forward" and "highlight shown" are reported only. `ExitPolicy`, `expectAllPass` and pass rates don't change.
- The highlight result is a separate log entry: `showed "<piece>"` or `showed no highlight`. It does not amend the tool's entry.
- The Wikipedia fork is local only: commit on a local branch, never push, never fork publicly.
- Conventional Commits; commit messages never mention AI tools; end each commit message with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.
- No code comments explaining what code does; doc comments on public API only, in the style of the existing files.

## Review Focus

1. A sentence containing `,`, `-` or `&` ("330 metres (1,083 ft) tall, about…") in text-fragment form: `,` and `-` are text-fragment syntax, so they must be percent-encoded, and the sentence must come back byte-identical from `parse`. Tested in Task 1.
2. An item URL that already has a fragment (`#History`) or query items (`?lang=en`): the link keeps them, and `parse` gives back exactly the original URL. Tested in Task 1.
3. A phrase that isn't in the article: no sentence, so the link carries no highlight; Siri's reply is unchanged and the app still opens the item. Tested in Tasks 2 and 4.
4. A one-word or empty sentence: pieces are just the sentence (or nothing), never an empty string, which find-in-page would match everywhere. Tested in Task 2.
5. Every piece matching several times (the spike's "tall" bug): no highlight, and the app clears any highlight left by the attempts. Tested in Task 2; Wikipedia clearing checked in Task 7.

---

### Task 0: Branch and worktree

**Files:**
- Move: `docs/superpowers/specs/2026-11-13-answer-links-design.md` and this plan from the `siri-ai-kit-prep` worktree (untracked there) into the new worktree.

- [ ] **Step 1:** From `~/Projects/siri-ai-kit`, `git fetch origin` and create a worktree at `~/Projects/siri-ai-kit-answer-links` on a new branch `feat/answer-links` from `origin/main`.
- [ ] **Step 2:** Move the spec and plan into the same paths in the new worktree, and delete them from `siri-ai-kit-prep`.
- [ ] **Step 3:** Run `swift test` in the new worktree. Expected: all suites pass (baseline).
- [ ] **Step 4: Commit**

```bash
git add docs/superpowers/specs/2026-11-13-answer-links-design.md docs/superpowers/plans/2026-11-13-answer-links.md
git commit -m "docs: design and plan answer links"
```

### Task 1: Answer link value

**Files:**
- Create: `Sources/SyrupAIKit/AnswerLink.swift`
- Test: `Tests/SyrupAIKitTests/AnswerLinkTests.swift`

**Interfaces:**
- Produces:
  - `public enum HighlightEncoding: Sendable, Equatable { case textFragment; case queryItem(String) }` with `public static let highlight: HighlightEncoding = .queryItem("highlight")`.
  - `public struct AnswerLink: Sendable, Equatable` with `public let item: URL`, `public let highlight: String?`, `public let encoding: HighlightEncoding`, `public init(item: URL, highlight: String?, encoding: HighlightEncoding = .textFragment)`.
  - `public var url: URL` — `item` with the highlight added in `encoding`; equal to `item` when `highlight` is nil or empty.
  - `public static func parse(_ url: URL, encoding: HighlightEncoding = .textFragment) -> AnswerLink` — the inverse of `url`.

- [ ] **Step 1: Write the failing tests**

```swift
struct AnswerLinkTests {
    static let sentence = "The tower is 330 metres (1,083 ft) tall, about the same height as an 81-storey building."
    static let article = URL(string: "https://en.wikipedia.org/wiki/Eiffel_Tower")!

    @Test func textFragmentEncodesSyntaxCharacters() {
        let url = AnswerLink(item: Self.article, highlight: "a, b-c & d").url.absoluteString
        #expect(url == "https://en.wikipedia.org/wiki/Eiffel_Tower#:~:text=a%2C%20b%2Dc%20%26%20d")
    }

    @Test(arguments: [
        URL(string: "https://en.wikipedia.org/wiki/Eiffel_Tower")!,
        URL(string: "https://en.wikipedia.org/wiki/Eiffel_Tower#History")!,
        URL(string: "https://en.wikipedia.org/wiki/Eiffel_Tower?lang=en")!,
        URL(string: "myapp://article/Eiffel_Tower")!,
    ], [HighlightEncoding.textFragment, .highlight, .queryItem("q")])
    func roundTripsItemAndSentence(item: URL, encoding: HighlightEncoding) {
        let link = AnswerLink(item: item, highlight: Self.sentence, encoding: encoding)
        #expect(AnswerLink.parse(link.url, encoding: encoding) == link)
    }

    @Test func queryItemForm() {
        let url = AnswerLink(item: URL(string: "myapp://article/1")!, highlight: "330 metres", encoding: .highlight).url
        #expect(url.absoluteString == "myapp://article/1?highlight=330%20metres")
    }

    @Test(arguments: [nil, ""] as [String?])
    func noHighlightLeavesTheItemAlone(highlight: String?) {
        #expect(AnswerLink(item: Self.article, highlight: highlight).url == Self.article)
    }

    @Test func parsingAPlainLinkFindsNoHighlight() {
        #expect(AnswerLink.parse(Self.article) == AnswerLink(item: Self.article, highlight: nil))
    }
}
```

- [ ] **Step 2: Run** `swift test --filter AnswerLinkTests`. Expected: FAIL, `AnswerLink` not found.
- [ ] **Step 3: Implement** in `Sources/SyrupAIKit/AnswerLink.swift`. Percent-encode with `.urlQueryAllowed` minus `,-&=#+?` for both forms. A fragment becomes `<existing>:~:text=…` when the item already has one. `parse` treats an empty highlight as nil.
- [ ] **Step 4: Run** `swift test --filter AnswerLinkTests`. Expected: PASS.
- [ ] **Step 5: Commit** — `feat: add AnswerLink for opening an app at an answer`

### Task 2: Answer text helpers

**Files:**
- Create: `Sources/SyrupAIKit/AnswerText.swift`
- Test: `Tests/SyrupAIKitTests/AnswerTextTests.swift`

**Interfaces:**
- Produces, on `public enum AnswerText`:
  - `static func sentence(containing phrase: String, in text: String) -> String?` — first sentence (NLTokenizer `.sentence`) containing `phrase`, case-insensitive, trimmed; nil for an empty phrase or no match.
  - `static func pieces(of sentence: String) -> [String]` — the whole sentence, then word windows of 8, 5, 3, 2 words (split on whitespace), longest first; within each length, windows containing a digit first, then the rest, each group in sentence order; no duplicates, no empty strings.
  - `static func firstUniqueMatch(of sentence: String, count: (String) async -> Int) async -> String?` — the first piece whose `count` is exactly 1, or nil; stops calling `count` once found.

- [ ] **Step 1: Write the failing tests**

```swift
struct AnswerTextTests {
    static let text = "The Eiffel Tower is in Paris. The tower is 330 metres (1,083 ft) tall, about the same height as an 81-storey building. It opened in 1889."

    @Test(arguments: [
        ("tall", "The tower is 330 metres (1,083 ft) tall, about the same height as an 81-storey building."),
        ("OPENED", "It opened in 1889."),
        ("elevator", nil),
        ("", nil),
    ] as [(String, String?)])
    func findsTheFirstSentenceWithThePhrase(phrase: String, expected: String?) {
        #expect(AnswerText.sentence(containing: phrase, in: Self.text) == expected)
    }

    @Test func piecesPutTheSentenceThenNumberedWindowsFirst() {
        let pieces = AnswerText.pieces(of: "It is 330 metres tall")
        #expect(pieces == [
            "It is 330 metres tall",
            "It is 330", "is 330 metres", "330 metres tall",
            "is 330", "330 metres", "It is", "metres tall",
        ])
    }

    @Test(arguments: [("Paris.", ["Paris."]), ("", []), ("   ", [])])
    func shortSentencesGiveNoEmptyPieces(sentence: String, expected: [String]) {
        #expect(AnswerText.pieces(of: sentence) == expected)
    }

    @Test func picksTheFirstPieceThatMatchesExactlyOnce() async {
        let counts = ["It is 330 metres tall": 0, "is 330 metres": 2, "330 metres tall": 1]
        var asked: [String] = []
        let match = await AnswerText.firstUniqueMatch(of: "It is 330 metres tall") { piece in
            asked.append(piece)
            return counts[piece] ?? 3
        }
        #expect(match == "330 metres tall")
        #expect(asked == ["It is 330 metres tall", "It is 330", "is 330 metres", "330 metres tall"])
    }

    @Test func noHighlightWhenEveryPieceMatchesSeveralTimes() async {
        #expect(await AnswerText.firstUniqueMatch(of: "It is 330 metres tall") { _ in 4 } == nil)
    }
}
```

The 5-word window equals the sentence and is dropped as a duplicate; all three 3-word windows contain "330", so they keep sentence order.

- [ ] **Step 2: Run** `swift test --filter AnswerTextTests`. Expected: FAIL, `AnswerText` not found.
- [ ] **Step 3: Implement** in `Sources/SyrupAIKit/AnswerText.swift` with `import NaturalLanguage`.
- [ ] **Step 4: Run** `swift test --filter AnswerTextTests`. Expected: PASS.
- [ ] **Step 5: Commit** — `feat: find the answer sentence and its highlight pieces`

### Task 3: Recording what was shown

**Files:**
- Modify: `Sources/SyrupAIKit/ToolOutcomeLog.swift`
- Test: `Tests/SyrupAIKitTests/ToolOutcomeLogTests.swift`

**Interfaces:**
- Produces: `public func recordHighlight(_ shown: String?)` on `ToolOutcomeLog` — appends `showed "<shown>"`, or `showed no highlight` for nil, through the existing `record(_:notes:)`, so it gets the time and the call limit.

- [ ] **Step 1: Write the failing tests** in the existing suite, using the suite's existing per-test `UserDefaults` setup:

```swift
@Test func recordsTheShownHighlightAsItsOwnEntry() {
    let log = makeLog()
    log.record("succeeded")
    log.recordHighlight("330 metres (1,083")
    #expect(log.calls.count == 2)
    #expect(log.calls[1].hasPrefix("showed \"330 metres (1,083\" at "))
}

@Test func recordsNoHighlight() {
    let log = makeLog()
    log.recordHighlight(nil)
    #expect(log.last.hasPrefix("showed no highlight at "))
}
```

(`makeLog()` is whatever helper the suite already uses to build an isolated log; reuse it.)

- [ ] **Step 2: Run** `swift test --filter ToolOutcomeLogTests`. Expected: FAIL, no `recordHighlight`.
- [ ] **Step 3: Implement** `recordHighlight(_:)` with a doc comment saying apps call it after showing or giving up on a highlight.
- [ ] **Step 4: Run** `swift test --filter ToolOutcomeLogTests`. Expected: PASS.
- [ ] **Step 5: Commit** — `feat: record which highlight the app showed`

### Task 4: Answer with a link, then open the app

**Files:**
- Modify: `Sources/SyrupAIKit/SiriTool.swift`
- Create: `Sources/SyrupAIKit/ShowAnswer.swift`
- Test: `Tests/SyrupAIKitTests/SiriToolTests.swift`

**Interfaces:**
- Consumes: `AnswerLink` (Task 1).
- Produces:
  - On `SiriTool`: `public func answer(linking operation: @escaping @Sendable () async throws -> (answer: String, link: AnswerLink?)) async -> (reply: String, link: AnswerLink?)` — on success the operation's answer and link; on failure or timeout the failure sentence (as `answer(_:)` gives) and a nil link.
  - In `ShowAnswer.swift`, `@available(iOS 27.3, *) extension AppIntent { public func showAnswer(_ link: AnswerLink?, opening open: @MainActor @Sendable (URL) -> Void = { UIApplication.shared.open($0) }) async }` — does nothing for nil; otherwise `try? await continueInForeground(nil, alwaysConfirm: false)`, then `await MainActor.run { open(link.url) }`. Errors are swallowed. Doc comment states the `supportedModes` requirement from Global Constraints.

- [ ] **Step 1: Write the failing tests** in `SiriToolTests`, using the suite's existing tool setup (isolated log, short timeout):

```swift
@Test func answerWithLinkPassesBothThroughOnSuccess() async {
    let link = AnswerLink(item: URL(string: "myapp://item/1")!, highlight: "330 metres")
    let result = await tool.answer(linking: { ("It is 330 metres tall.", link) })
    #expect(result.reply == "It is 330 metres tall.")
    #expect(result.link == link)
}

@Test func answerWithLinkDropsTheLinkOnFailure() async {
    let result = await tool.answer(linking: { throw URLError(.notConnectedToInternet) })
    #expect(result.reply == ToolFailure.unreachable.reply(appName: tool.appName, overrides: tool.replies))
    #expect(result.link == nil)
}

@Test func answerWithLinkDropsTheLinkOnTimeout() async {
    let result = await slowTool.answer(linking: {
        try await Task.sleep(for: .seconds(5))
        return ("late", AnswerLink(item: URL(string: "myapp://item/1")!, highlight: nil))
    })
    #expect(result.link == nil)
}
```

(Match the reply assertion to how the suite already checks failure sentences; `slowTool` is a tool with a timeout well under 5 seconds.)

- [ ] **Step 2: Run** `swift test --filter SiriToolTests`. Expected: FAIL, no `answer(linking:)`.
- [ ] **Step 3: Implement** `answer(linking:)` on top of `run(_:)`, and `showAnswer` in `ShowAnswer.swift` (not unit-tested; it needs Siri; Task 7 proves it on the device).
- [ ] **Step 4: Run** `swift test`. Expected: all suites PASS. Also run `xcodebuild build -scheme SyrupAIKit -destination 'generic/platform=iOS'`. Expected: BUILD SUCCEEDED (proves the iOS-only file compiles).
- [ ] **Step 5: Commit** — `feat: answer with a link and open the app at it`

### Task 5: "Came forward" in the summary

**Files:**
- Modify: `Sources/SyrupAIEvalSummary/ExportReader.swift`, `Sources/SyrupAIEvalSummary/EvalReport.swift`, `Sources/SyrupAIEvalSummary/SummaryFormatter.swift`
- Test: `Tests/SyrupAIEvalSummaryTests/ExportReaderTests.swift`, `Tests/SyrupAIEvalSummaryTests/SummaryFormatterTests.swift`

**Interfaces:**
- Produces:
  - `public static let foregroundAttachmentPrefix = "siri-ai-eval-foreground"` on `ExportReader`.
  - `public enum ForegroundCheck { public static let cameForward = "came forward"; public static let stayedBehind = "stayed in the background" }` in `ExportReader.swift`.
  - `EvalRun.cameForward: Bool?` (Codable, default nil), set when a foreground attachment exists for the run: `true` for `cameForward`, `false` for anything else.
  - `paired(_:with:foreground:)` pairs foreground attachments by run index the same way outcomes are paired; foreground texts that don't line up are ignored (reported-only).
  - Formatter field `came forward: yes|no` after `outcome:`, only when `cameForward` is non-nil.

- [ ] **Step 1: Write the failing tests:** an `ExportReaderTests` case where `paired` gets one report with 2 runs, 2 outcomes and foreground `["came forward", "stayed in the background"]`, expecting `cameForward == [true, false]`; a case with no foreground texts expecting all nil; a `SummaryFormatterTests` case expecting `came forward: no` in the run's fields and no such field when nil; and a check that `passed`, pass rates and `ExitPolicy` results are unchanged for a run with `cameForward == false`.
- [ ] **Step 2: Run** `swift test --filter "ExportReaderTests|SummaryFormatterTests"`. Expected: FAIL.
- [ ] **Step 3: Implement.** In `reports(in:)`, collect foreground attachments the way outcome attachments are collected.
- [ ] **Step 4: Run** `swift test`. Expected: all PASS.
- [ ] **Step 5: Commit** — `feat: report whether the app came forward`

### Task 6: Asking from the home screen

**Files:**
- Modify: `Sources/SyrupAIEvalKit/ToolEvaluation.swift`

**Interfaces:**
- Consumes: `ExportReader.foregroundAttachmentPrefix`, `ForegroundCheck` (Task 5).
- Produces: `BeforeRun.goHome` — after launch, `XCUIDevice.shared.press(.home)` and wait 2 seconds. After `SiriService.run`, only for `.goHome`: wait 4 seconds, read `XCUIApplication(bundleIdentifier:).state`, and record `ForegroundCheck.cameForward` (state `.runningForeground`) or `ForegroundCheck.stayedBehind` as `"\(ExportReader.foregroundAttachmentPrefix).txt"` — **before** `harness.lastToolOutcome()`, which brings the app forward itself.

- [ ] **Step 1:** Implement (device-only code under the file's existing `#if`; no unit test possible, Task 7 runs it).
- [ ] **Step 2:** Doc comment on `.goHome`: asks Siri from the home screen; the summary reports whether the app came forward; requires the app to show the outcome label on every screen (a window-level overlay).
- [ ] **Step 3: Run** `swift test` and `xcodebuild build-for-testing -scheme SyrupAIEvalKit -destination 'generic/platform=iOS'`. Expected: PASS and BUILD SUCCEEDED.
- [ ] **Step 4: Commit** — `feat: ask Siri from the home screen in evaluations`

### Task 7: Wikipedia demo on the kit (local fork)

**Files** (in `~/Projects/wikipedia-ios-siri`, on a new local branch `demo/answer-links`; never pushed):
- Modify: `Wikipedia.xcodeproj/project.pbxproj` — replace the `syrup-ai-kit` remote package reference with a local package reference to `../siri-ai-kit-answer-links`.
- Modify: `Wikipedia/Code/SiriTools/WikipediaSiriTools.swift` — rewrite `FindInArticleIntent` on the kit.
- Modify: `Wikipedia/Code/ArticleViewController+FindInPage.swift`, `Wikipedia/Code/ArticleViewController+ArticleWebMessageHandling.swift` — replace the spike's `SiriArticleHighlight` with a pending highlight keyed by article URL, applied with `AnswerText.firstUniqueMatch`.
- Modify: `WikipediaSiriEvals/WikipediaSiriEvaluations.swift` — replace the spike's `FromHomeScreenEvaluation` with `ToolEvaluation(before: .goHome)`.

**Interfaces:**
- Consumes: everything from Tasks 1–6.

- [ ] **Step 1:** Commit the current spike state on `demo/answer-links` first (`chore: spike state before answer links`), so the rewrite is a reviewable diff. Delete the `build*.log`, `run4.log`, `spike*.log` files rather than committing them.
- [ ] **Step 2:** Rewrite `FindInArticleIntent.perform()`: `siriTool.answer(linking:)` returns `"\(title): \(sentence)"` (or the existing "doesn't mention" sentence) plus `AnswerLink(item: articleURL, highlight: sentence)`, using `AnswerText.sentence(containing:in:)` on the plain-text extract; then `await showAnswer(link) { url in … }` where the opener does `AnswerLink.parse(url)`, stores the highlight as pending for the article URL, and calls `processUserActivity(NSUserActivity.wmf_activity(for: item)!, animated: true) {}` on the `WMFAppViewController`. Remove the spike's own `sentence(containing:inArticle:)` text scanning and `highlightTerms`.
- [ ] **Step 3:** In the article view, when an article finishes its final setup and a highlight is pending for its URL: run `AnswerText.firstUniqueMatch` with a `count` that evaluates `window.wmf.findInPage.findAndHighlightAllMatchesForSearchTerm(term)` and returns the array's length; if it returns nil, clear the highlights with the same call the app uses when its find bar closes; then focus the first match if any, and call `ToolOutcomeLog.standard.recordHighlight(match)`.
- [ ] **Step 4:** Evaluations: "Find in article" (3 runs, in app) and "Find in article from the home screen" (3 runs, `before: .goHome`), each `UserTurn("In Wikipedia, how tall is the Eiffel Tower?") { Calls { findInArticle }; SiriResponse(.contains("330 metres", caseSensitive: false)) }`, asserted with `expectAllPass(.intents, .siriResponse)`.
- [ ] **Step 5:** Build for the device with the build command recorded in the spike (`-destination 'id=<device UDID>'`, `DEVELOPMENT_TEAM=<team>`, `'OTHER_SWIFT_FLAGS=$(inherited) -DSIRI_AI_PREVIEW'`). Expected: BUILD SUCCEEDED.
- [ ] **Step 6:** With the phone unlocked, run both evaluations (`test-without-building -only-testing:` each), then `syrup-ai-eval summarize <xcresult>`. Expected: every complete run passes; home-screen runs show `came forward: yes`; outcomes include `showed "330 metres (1,083"` (or another piece of the answer sentence, never a match outside it). Check the screen recording's last frames: highlight in the "The tower is 330 metres…" paragraph.
- [ ] **Step 7: Manual onboarding check.** Delete the app's onboarding key (fresh install), ask Siri from the home screen by typing to Siri, finish onboarding by hand, and confirm the article opens with the highlight. Wikipedia already queues links in `unprocessedUserActivity` during onboarding; this step confirms that, rather than adding code. If it doesn't open, stop and report.
- [ ] **Step 8: Commit** locally — `feat: open Wikipedia at Siri's answer with SyrupAIKit answer links`. Do not push.

---

After Task 7 passes: the Expo plan (spec step 4), then a 0.5.0 release decision.
