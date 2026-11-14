# Answer links: Siri answers, then the app opens at the answer

Status: draft for review, Nov 13, 2026.

## Intent

A person asks Siri something "in <app>". Siri answers out loud from the app's tool. Then the app comes forward on the item the answer came from, scrolled to the answer, with the answer highlighted, the way a web link with a text fragment (`#:~:text=`) opens a page at the highlighted text.

Why: this is a reason for developers to adopt SyrupAIKit that they can't easily build themselves, and the launch demo. Wikipedia ("In Wikipedia, how tall is the Eiffel Tower?") is the first app to show it, with an Expo app second.

A throwaway spike in the local Wikipedia fork proved it on an iPhone (iOS 27.3 beta): the tool answered, Wikipedia came forward from the home screen 3 of 3 times without a confirmation prompt, and the highlight landed in the answer sentence.

## Goals

- The kit lets a Swift tool return its spoken answer and an **answer link**: the item's URL plus the text to highlight.
- After Siri has the answer, the kit brings the app forward and hands it the link.
- The kit finds the answer sentence in an item's plain text, and gives the app fallback pieces of that sentence to try when the whole sentence doesn't match on screen.
- Swift apps and Expo apps both use it. Swift first, then Expo.
- Evaluations can check that the app came forward and showed the answer, including when Siri is asked from the home screen.

## Non-goals

- The kit does not open screens or draw highlights. Each app routes the link and highlights with its own code (Wikipedia: its article view and find-in-page; Expo: Expo Router and its own text views).
- No Apple "open this item" intent result (`OpenIntent` and friends). Considered and set aside; see Approaches.
- No answering from JavaScript. Expo tools stay in Swift (`app-intents/`), as in 0.4.0; Expo's JS task runner isn't in a released SDK.
- No upstream contribution to Wikipedia. The Wikipedia fork stays local-only and is never pushed or forked publicly.

## Anti-goals

- Siri asks "Open <app>?" or otherwise interrupts before the answer is spoken. The answer comes first, always; opening the app is extra.
- A failure to find, open or highlight changes or delays what Siri says. If the sentence isn't found, Siri still answers and the app still opens the item, just without a highlight.
- The highlight lands somewhere other than the answer (the spike's first version highlighted "tall" in a note at the top of the article). Better no highlight than a wrong one.

## Constraints

- iOS 27.3 (Siri AI Developer Preview), App Intents tools (`@AppIntent(.tool)`), Swift 6 strict concurrency. The kit's package floor stays iOS 17; the new API is `@available(iOS 27.3, *)`.
- Bringing the app forward uses `supportedModes = [.background, .foreground(.dynamic)]` and `continueInForeground(nil, alwaysConfirm: false)`, called after the answer is computed. Verified in the spike.
- The tool runs inside the app's process, so the kit can hand the link over in-process after `continueInForeground`.
- `expo-syrup-ai-kit` is today a config plugin plus agent skills, with no JavaScript. Expo support adds its first JavaScript export.
- TDD, `*.spec`-style colocated tests on the JS side, Swift Testing on the Swift side, as the repo does today.

## Approaches

1. **Answer link (picked).** The tool returns the answer plus a link to the item, with the highlight carried in the link. The kit opens the link in the app; apps route it the way they already route links. Wikipedia already opens article links; Expo Router turns links into screens with no extra code. Matches the web behavior developers know. Cost: apps without link handling must add it, and apps that drop links during onboarding must queue them (the app's job; the guide says so).
2. **Kit-held request plus an app-registered handler.** The kit stores `{item, highlight}` and calls an `onSiriShow` handler when the app says it's ready. Gives the kit control over timing, but it's a new pattern every app must wire up, and Expo needs its own bridge. Kept in reserve for apps that can't take links.
3. **Apple's built-in open-item result.** Most native, but has no place for the highlight and its iOS 27.3 behavior is unverified.

Picked 1 for reusing routing both demo apps already have and adding the least new surface.

## How it works (decided)

### Link format

- The link is the app's own URL for the item, chosen by the tool: a custom scheme (`myapp://article/Eiffel_Tower`) or the app's https URL.
- The highlight travels as the full answer sentence, in one of two encodings the tool picks:
  - **text fragment** (default): `#:~:text=<percent-encoded sentence>`, the web standard;
  - **query item**: `?<name>=<percent-encoded sentence>`, for routers that drop fragments. Expo apps use this; Expo Router exposes it through `useLocalSearchParams`.
- One highlight per link. The sentence is carried whole; the app's side splits it into pieces (below).

### Kit, Swift (`SyrupAIKit`)

- **Answer link value**: item URL plus highlight sentence; makes the final URL in either encoding, and parses a URL back into `(url without highlight, highlight?)` for apps that receive one.
- **Finding the sentence**: given an item's plain text and a phrase, returns the first sentence containing the phrase (sentence splitting with `NLTokenizer`), or nil.
- **Fallback pieces**: given a sentence, returns the strings to try in order: the whole sentence, then every word window of 8, 5, 3 or 2 words that contains a number, then the other windows, each group longest first; no duplicates. (Changed after the device run on Nov 14: ordering by length first let "about the same height as" win over "330 metres (1,083", because Wikipedia's unit template puts the number in its own text node, so no longer window holding it can match.) The phrase is not needed on the app side, so the link carries only the sentence. The spike found number-first ordering is what puts the highlight on the fact ("330 metres (1,083") rather than a nearby word, because on-page matching stops at footnotes, links and non-breaking spaces.
- **Accept rule** (my call, from the reviewer's question on wrong highlights): the app accepts a piece only if it matches **exactly once** on the page. A piece with no match or several matches is skipped; if no piece is unique, the app shows no highlight. This is what stops the spike's bug, where "tall" matched a note at the top of the article first. The kit documents the rule and the Swift and JS helpers take a "count matches" function so apps follow it without writing the loop.
- **Opening**: an async call the tool makes after `SiriTool.answer` has returned, outside the run and its timeout (my call). It is skipped when the tool failed or timed out. It calls `continueInForeground(nil, alwaysConfirm: false)` and then, on the main actor, opens the link with a closure the app supplies; the default opens it with `UIApplication.shared.open` (right for custom schemes). Wikipedia passes its own opener, because its https article links route through `NSUserActivity`, not `open`. If anything here throws, the spoken answer is unaffected.
- **Recording** (my call): the app calls a kit function when it has shown a highlight or given up, which appends a separate log entry, `showed "330 metres (1,083"` or `showed no highlight`. It does not amend the tool's entry, whose notes are closed by then. The summary pairs it with the preceding tool entry.

### Kit, evaluations (`SyrupAIEvalKit`)

- A `BeforeRun` option that sends the app to the home screen after launch and before Siri is asked, so an evaluation can ask from the home screen.
- After the run, and before the harness reads the outcome (which brings the app forward itself), record whether the app is in the foreground, as an attachment.
- The outcome label must be readable on whatever screen the link opened, so apps show it in a window-level overlay rather than on one screen (my call; the Wikipedia fork already does this).
- `syrup-ai-eval summarize` shows "came forward" and the shown highlight per run. **Decided: both are reported only.** Pass and fail stay on the tool call and the reply; `ExitPolicy` and `expectAllPass` don't change. Whether Siri brings the app forward is Apple's behavior, not the app's bug.

### Kit, Expo (`expo-syrup-ai-kit`)

- A JavaScript export that splits the highlight sentence into the same fallback pieces as the Swift version, with tests that pin both to the same cases.
- A JavaScript call that records the shown highlight in the outcome log, so evaluations work the same. **Decided: paste-in, not a packaged module.** The package stays a config plugin; the README gives the few lines to add to the app's own `AppIntentsSetup` inline module (as the outcome readout works today), and the JS export calls that function by a documented name.
- The skill and README gain a section: write the tool in Swift with an answer link using the query-item encoding, route it with Expo Router, highlight on the screen.

### Wikipedia demo (local fork)

- The spike's tool, rewritten on the kit API, plus a highlight handler that reads the sentence from the article link, tries the kit's pieces with find-in-page, and records the result.
- Links that arrive during onboarding are queued and opened when onboarding ends, instead of being dropped (the spike skipped onboarding instead).
- Evaluations: asked inside the app and from the home screen, each checking the tool was called and the reply contains "330 metres", and reporting whether the app came forward and which highlight was shown.

### Expo demo

- An Expo app with one item screen that renders text and highlights the answer, a Swift tool returning an answer link, and the same evaluations.

## Order

1. Swift kit: link value, sentence finding, pieces, opening, recording. Released as 0.5.0 only after the Wikipedia demo passes on device.
2. Evaluation support: home-screen option, came-forward check, summary.
3. Wikipedia demo on the kit API.
4. Expo: JS pieces and recording, docs, then the Expo demo.

## Left to the builder

- Type and function names, and how the opener closure is injected.
- The query item's default name.
- Which repository hosts the Expo demo app (the existing `siri-ai-expo` example is the obvious candidate).
- The exact wording of outcome notes.
