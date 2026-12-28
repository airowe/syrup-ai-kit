# Discovery in a native Swift app

For an iOS app written in Swift (SwiftUI or UIKit), with no React Native. Steps 1 to 3 in `SKILL.md` apply as written, with the Swift notes below in place of the JavaScript ones. Steps 4 and 5 are here, in place of the ones in `SKILL.md`.

## Before you start

Check these and put them at the top of the report. None of them stops discovery; they decide what step 5 can offer.

| Check | Where | If it fails |
|---|---|---|
| The app has an iOS target | the `.xcodeproj` targets, or `Package.swift` platforms | Say so: Siri tools are iOS-only, so the owner decides whether to continue. |
| Xcode with the 27.3 SDK | `xcrun --sdk iphoneos --show-sdk-version` | Step 5 can't build the tools. Ask the owner to install Xcode 27.3 or later. |
| A unit-test target that imports the app | a test target with `@testable import <App>` | The answer tests have nowhere to run. Say so; adding a test target is a project change, so offer it in step 5. |
| Tokens are readable on a locked phone | where the app saves tokens to the Keychain | Run the siri-ai-tool skill's Keychain check now, and report the result with its `file:line`. |
| Answers aren't in Spotlight | `CSSearchableItem`, `IndexedEntity`, `@Property(indexingKey:)` | Run the siri-ai-tool skill's Spotlight check now, and report it. |
| Existing App Intents | `AppIntent`, `AppShortcutsProvider`, `openAppWhenRun` | List them. A plain `AppIntent` is the older Shortcuts path, not a Siri AI tool. Leave them alone; their `perform()` code is a candidate source in step 1. |

Also report the app's deployment target. The tools need the iOS 27.3 SDK, but not a 27.3 deployment target: an app that targets iOS 17 or later puts `@available` on each tool, as the siri-ai-tool skill shows. Don't change the target.

## Step 1: where Swift apps keep their reads and writes

Sweep the screens (SwiftUI views and their actions, UIKit view controllers, the tab bar or sidebar) and the data layer. Reads are candidate questions, and writes are candidate actions.

| Kind | Reads | Writes | Search for |
|---|---|---|---|
| Hand-written clients on `URLSession` | GET requests, endpoint enums' read cases | POST, PUT, PATCH, DELETE | `URLSession`, `URLRequest`, `httpMethod`, `enum .*Endpoint`, `func get(` |
| Alamofire, Moya or AFNetworking | `.get` requests, `TargetType` read cases | other methods | `AF.request`, `Session(`, `TargetType`, `AFHTTPSessionManager` |
| Apollo iOS or another GraphQL client | `query` operations | `mutation` operations | `.graphql` files, `ApolloClient`, `fetch(query:` |
| Swift OpenAPI Generator | GET operations | other operations | `openapi.yaml`, the generated `Client` |
| Supabase, Firebase or Amplify | `.select()`, `getDocument`, `getDocuments`, `addSnapshotListener`, `Amplify.API.query` | `.insert(`, `.update(`, `setData`, `updateData`, `httpsCallable`, `Amplify.API.mutate` | `SupabaseClient`, `Firestore.firestore()`, `Amplify` |
| gRPC or Connect | unary calls that read | unary calls that write | `.proto` files, `GRPCClient`, `ProtocolClient` |
| SwiftData | `FetchDescriptor`, `@Query` | `insert`, `delete`, setting a model's properties | `@Model`, `ModelContainer` |
| Core Data | `NSFetchRequest`, `@FetchRequest` | changes saved with `save()` | `.xcdatamodeld`, `NSPersistentContainer` |
| GRDB, SQLite or Realm | queries | writes | `DatabaseQueue`, `DatabasePool`, `Realm(` |
| The Composable Architecture | dependency clients' reads | dependency clients' writes | `@DependencyClient`, `DependencyKey` |
| Persisted values | `UserDefaults` and `@AppStorage` values a person would ask about | | `UserDefaults`, `@AppStorage` |
| Code that already runs without a screen | widget timeline providers, background tasks, existing intents' `perform()` | existing intents' `perform()` | `TimelineProvider`, `BGTaskScheduler`, `func perform()` |

Code in the last row is the best evidence a candidate can run without a screen: the system already runs it with no screen. Code in local Swift packages counts as the app's own code.

A tool may take something the person can say: a feed, list, playlist or account by its name ("headlines from Daring Fireball"). Look for those parameters when a read can be narrowed by name.

## Step 2: can it run without a screen?

Siri can launch the app in the background. The `App` struct's `init` and `application(_:didFinishLaunchingWithOptions:)` run then; code started from a scene or a view doesn't (`SceneDelegate`, `onAppear`, `.task`). Give each candidate one status:

| Status | When | What goes in the report |
|---|---|---|
| **Callable** | A function the tool can call with what it has: a shared client, store or service (`.shared`, a static function), or a type it can build from saved state such as the signed-in account or the database file. | The call and its `file:line`. If it needs something set up first, such as accounts loaded or the database opened, say what and where that happens. |
| **Needs extraction** | The logic lives only in a view (`body`, a button action, `.task`), in a view model that needs a view's environment or bindings, or in a view controller. | The view's `file:line`, and the function to pull out of it, by name. |

## Step 4: write the outputs

Each tool's spoken answer is a plain Swift function, written test-first. The intent that Siri calls comes in step 5, because it needs the SyrupAIKit package, which step 4 doesn't add.

### Where the files go

- `SiriTools/` in the app target's source folder, next to the code the tools call. Never in a folder that an extension also compiles (a widget or share extension), which wouldn't link SyrupAIKit.
- The tests in the unit-test target's folder, under `SiriToolsTests/`.

If the target's folder is a synchronized group (`PBXFileSystemSynchronizedRootGroup` in the `.pbxproj`), a file in the folder is in the target. Otherwise, adding files to a target is a project change: write them anyway, say in the report that they aren't in a target yet, and offer to add them in step 5.

### One answer file per tool, and its test

```swift
// IceCubesApp/SiriTools/SiriToolStub.swift, once for all tools
enum SiriToolStub: Error {
    case notImplemented(String)
}
```

```swift
// IceCubesApp/SiriTools/UnreadNotificationsAnswer.swift
import Models

enum UnreadNotificationsAnswer {
    /// What Siri says, from what the app's own code returned.
    static func sentence(for notifications: [Models.Notification]) throws -> String {
        throw SiriToolStub.notImplemented("GetUnreadNotifications")
    }
}
```

```swift
// IceCubesAppTests/SiriToolsTests/UnreadNotificationsAnswerTests.swift
import Testing
@testable import IceCubesApp

@Test func saysTheUnreadCountAndWhoFrom() throws {
    let notifications = [Fixtures.mention(from: "Ana"), Fixtures.follow(from: "Ben"), Fixtures.favorite(from: "Ana")]
    #expect(try UnreadNotificationsAnswer.sentence(for: notifications) == "You have 3 unread notifications, the latest from Ana and Ben.")
}
```

- `sentence` takes what the report's function returns, and nothing else. It does no fetching, so the test needs no network and no mocks.
- The test builds that input from the app's own models, with their initializers or the app's existing fixtures. If a model can't be built in a test, say so in the report.
- An action's answer takes what the action returned ("Posted to Mastodon.").
- For **needs extraction**, the answer still takes the data, so it compiles; the report says what to extract.
- **Dates in a test:** build every date in the local time zone (`Calendar.current.date(from:)`), never from a UTC string. An answer that says a weekday or a time is read in the phone's time zone, so a UTC fixture names a different day east or west of UTC.
- Use the test framework the app's tests use: Swift Testing as above, or XCTest with `XCTAssertEqual(try ...)`.
- Don't edit the app's existing code. Extraction is the owners' change.

### App Skills

Write them as in `SKILL.md`, in `siri-skills/` at the project root. In a native app, Siri gets them from a Skills Bundle in the app target, which is a project change: the report says it's needed, and step 5 offers it.

### `siri-tools-report.md`

The parts in `SKILL.md`, in the same order, with these columns for each tool: the tool's name, what a person says (naming the app), what Siri answers, the answer file under `SiriTools/`, the function it calls with its `file:line`, its status, and where it was found. Add the checks from "Before you start" at the top.

## Check before handing over

- The owner answered, or the report says "not done" and no other files were written.
- Every tool has an answer file, a test, and a function with a `file:line`.
- Every parameter appears in the spoken prompt, and has a one-line description with an example value.
- No file imports SyrupAIKit yet, and none is wrapped in `#if canImport`.
- No existing app file changed, the `.pbxproj` included.
- You ran the new tests (`xcodebuild test -scheme <scheme> -only-testing:<test target>/<suite>`), and each fails on `SiriToolStub.notImplemented`, not on building. If they can't run (no Xcode 27.3, files not in a target, signing), say so in the report.

## Step 5: offer to implement them

Offer each job and wait for the owner's yes. If no owner can answer, don't offer: the report already lists the work. Do them in this order, and only after step 4's stubs and failing tests exist, even when the owner said yes to everything in advance.

### A. Extract the functions

As in `SKILL.md`: move the logic into the function the report names, make the view call it, and run the app's existing tests.

### B. Write the answers

Write each `sentence` until its test passes. If the tests can't run, write the answers anyway, say in your summary that they're unverified, and don't call them done. Never change what the answer must be to make a test pass, unless the owner decides how something is said; then update it and say so.

### C. Add SyrupAIKit, and anything else the project needs

These change the project file, so list them together and ask once:

- the package `https://github.com/airowe/syrup-ai-kit`, Up to Next Minor from the latest release, linked to the app target only;
- files the report says aren't in a target yet, and a unit-test target if the app has none;
- a Skills Bundle for `siri-skills/`, if App Skills were kept;
- the deployment target, only if the owner decided to raise it.

The owner can do them in Xcode, or say yes to you editing the project. Until the package is in the project, stop before D: an intent file imports SyrupAIKit, so writing one breaks the app's build. Never wrap tool code in `#if canImport(SyrupAIKit)` to avoid this step: the app then builds with no tool in it, and nothing says why Siri never calls the app.

### D. Write the intents

For each tool, `SiriTools/<Name>Intent.swift`, following the siri-ai-tool skill: `@AppIntent(.tool)`, the report's `title` and `description`, one `@Parameter(title:description:)` per parameter, and a `perform()` that calls the app's function and the answer:

```swift
let answer = await tool.answer { try UnreadNotificationsAnswer.sentence(for: try await client.unreadNotifications()) }
```

An action confirms first, as the siri-ai-tool skill shows. Offer to add `ToolOutcomeView()` under `#if DEBUG` to a view that's always on screen; that edits an existing view, so ask. Build the app target to check it compiles, then run `syrup-ai-eval check <App.app> --expect <Name>Intent,…` on it to check Siri will see every tool.

### E. Write the evaluations

First, for each tool that only reads, a tool check on the Simulator, from the siri-ai-eval skill's "Before you have a phone". It needs no phone, so run it now.

Then one evaluation per prompt in the report, following the same skill. Running those needs the owner's phone, so stop and ask for it.

## Common mistakes

| Mistake | Fix |
|---|---|
| Writing the whole tool in step 4, with no test | Step 4 writes the answer stub and a failing test; the intent comes in step 5 |
| Writing intents before SyrupAIKit is in the project | Do 5C first; without the package, the app no longer builds |
| Dropping a candidate because it needs extraction | Extraction is a status, not a reason to reject; keep it and name the function to pull out |
| `#if canImport(SyrupAIKit)` around a tool | Add the package in step 5C; a hidden tool fails silently |
| Fetching inside `sentence`, so the test needs the network | `sentence` takes the data; the intent fetches it |
| A tool file in a folder an extension compiles | Put tools in the app target only |
| Reading state a view or scene sets up | Use what the `App` init or the app delegate sets up, or mark it needs extraction |
| No parameter for something the person names ("headlines from Daring Fireball") | Offer the read narrowed by a name the person can say |
| Turning an existing Shortcuts intent into a tool by editing it | Leave it; write the tool next to it, calling the same code |

**REQUIRED NEXT STEP:** prove each tool on a device with the siri-ai-eval skill.
