# Record parameters: design

**Status:** draft for review.
**Scope:** SiriAIKit (Swift), the Example app, and the agent skills. The Expo generator comes later, in its own spec.

## Goal

A Siri tool can take one of the app's own records by its spoken name:

- "In Basket, reorder my oat milk."
- "In Courtside, cancel the Riverside booking."

Siri turns the name into a record by calling the app's own search, then calls the tool with that record.

Today a tool can only take scalars and enums. The siri-ai-discover skill rejects any candidate that "needs an id the person can't say", and that rejects most actions on a specific record.

### What success looks like

1. On a phone, a tool with a record parameter passes a Siri evaluation. The person names the record, and the tool receives it.
2. An app gets that by writing two functions, `search` and `records(ids:)`, plus its entity struct. It doesn't write Apple's query methods itself.
3. siri-ai-discover keeps a candidate that acts on a named record when the app has a way to search those records.

### Decided with the owner

- **First job:** records as parameters. Records as results, transient entities and Spotlight indexing are separate specs.
- **First layer:** SiriAIKit Swift. Generator support comes later and will build on this.
- **Form:** a protocol with default implementations, not a macro and not guidance only.

## Constraints

From the iOS 27.3 SDK (Xcode 27.3 beta, 27C5020n):

- `EntityStringQuery` refines `EntityQuery`. It requires `init()`, `entities(for:)` and `entities(matching:)`. `suggestedEntities()` has a default.
- Xcode reads entities and queries from the app's concrete types at build time. It writes them to `Metadata.appintents/extract.actionsdata`. So the kit can't ship a generic entity type, and the app declares its own entity struct.
- `EntityQuery` is `Sendable` and needs `init()`. So the query can't hold state passed in from outside, and the kit's settings are `static` requirements.
- SiriAIKit doesn't import AppIntents today. This adds `import AppIntents` to SiriAIKit. AppIntents is available on iOS 16 and macOS 13, inside the package's iOS 17 / macOS 15 floor.
- Siri can't run on the 27.3 Simulator (`docs/spikes/simulator-siri.md`). Anything about Siri's behaviour needs a phone.

## Step 1: two checks before any kit code

Throwaway code in the Example app, labelled as a probe like `OrderProbe.swift`.

### 1a. Build check (no phone)

Write a `ProbeProductEntity` and a `ProbeProductQuery`. The query conforms to a draft `SiriRecordQuery` in the kit, so it conforms to `EntityStringQuery` only through the kit's protocol. Then build the Example app.

- **Pass:** `extract.actionsdata` lists the entity and its query as a string query.
- **Fail:** the conformance through another module's protocol is invisible to Xcode's metadata processor. Then the app has to write `EntityStringQuery` itself, with the kit giving helper functions instead. Stop, report, and revise this spec before going on.

### 1b. Phone check

An `AddToCart(product: ProbeProductEntity)` tool, and a Siri evaluation: "In SiriAIKit Example, add oat milk to my cart." The owner runs it once on their phone. The probe logs every call to `entities(matching:)` and `entities(for:)` with its argument.

The run answers:

1. Does Siri call `entities(matching:)` with the spoken name, and pass the chosen record to the tool?
2. With several matches, does Siri ask which one?
3. With no match, what does Siri say, and does the tool run?
4. When the search throws, what does Siri say?

**If Siri never searches** (question 1 is no), stop. Report the finding and add nothing to the kit. Questions 2 to 4 decide the defaults below. Any default the run contradicts is revised in this spec before step 2.

## Step 2: the kit API

New file `Sources/SiriAIKit/SiriRecordQuery.swift`:

```swift
import AppIntents

/// A query that lets Siri find one of your records by what the person said.
/// Write `search` and `records(ids:)`; SiriAIKit writes the methods Siri calls.
public protocol SiriRecordQuery: EntityStringQuery where Result == [Entity] {
    /// Gives the lookup its time budget and failure handling, like a tool.
    static var tool: SiriTool { get }
    /// How many matches Siri gets for one search. Default 5.
    static var maxMatches: Int { get }
    /// Your records whose names match what the person said, best match first.
    func search(_ text: String) async throws -> [Entity]
    /// Your records with these ids, in any order. Leave out ids that no longer exist.
    func records(ids: [Entity.ID]) async throws -> [Entity]
}
```

Default implementations:

| Method | Behaviour |
|---|---|
| `maxMatches` | `5` |
| `entities(matching:)` | Runs `search(text)` within `tool.timeout`, and returns at most the first `maxMatches` records. |
| `entities(for:)` | Runs `records(ids:)` within `tool.timeout`. Returns records in the order of `identifiers`, dropping missing ids and duplicates. |
| `suggestedEntities()` | `[]`. Siri never lists the whole catalog. |

### Failures

- Both lookups go through a new internal `SiriTool.lookup`, which shares `run`'s deadline and error classification. A throw, or running past `timeout`, becomes a `ToolFailure` (`.timedOut`, `.unreachable`, `.failed`), and that is what the query throws.
- A lookup records only failures in `ToolOutcomeLog`, as `lookup timed out`, `lookup unreachable` or `lookup failed`. A successful lookup records nothing, because the tool's own outcome is what evaluations check. If the lookup fails and the tool never runs, the evaluation sees why.
- What Siri says for a thrown `ToolFailure` comes from the phone check (1b, question 4). If Siri says nothing useful, the spec is revised: for example, the query returns `[]` and the tool reports the failure instead.

### What the app writes

```swift
struct ProductEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Product"
    static let defaultQuery = ProductQuery()
    let id: String
    let name: String
    var displayRepresentation: DisplayRepresentation { "\(name)" }
}

struct ProductQuery: SiriRecordQuery {
    static let tool = SiriTool(appName: "Basket")
    func search(_ text: String) async throws -> [ProductEntity] {
        try await Catalog.shared.search(text).map { ProductEntity(id: $0.id, name: $0.name) }
    }
    func records(ids: [String]) async throws -> [ProductEntity] {
        try await Catalog.shared.products(ids: ids).map { ProductEntity(id: $0.id, name: $0.name) }
    }
}
```

The tool declares `@Parameter(title: "Product", description: "…") var product: ProductEntity`.

## Step 3: docs and skills

- **`skills/siri-ai-tool`:** a "Records as parameters" section, built around the example above. It covers:
  - the entity holds identity only: id and name, never the answer the tool gives;
  - `search` returns the best match first;
  - don't make the entity `IndexedEntity` (the deferred-property spike's rule).
- **`expo-plugin/skills/siri-ai-discover`:**
  - The rejection "needs an id the person can't say" becomes "needs an id the person can't say, and the app has no search for those records".
  - A kept candidate gets a record parameter. Its status also names the search function and its `file:line`.
  - Such tools are Swift-only for now, so `siri-tools.json` notes the parameter's type as a record, and step 5C writes the Swift.
  - The `siri-tools.json` format for record parameters is decided in the generator spec. Until then, the report lists these tools, and they stay out of `tools`.
- **`expo-plugin/skills/expo-siri-ai-kit`:** a line saying record parameters need a Swift tool.
- **`README.md`:** a short section with the example.

## Testing

`swift test`, on macOS:

| Test | Asserts |
|---|---|
| matching caps results | `search` returns 8 records and `maxMatches` is 5, so the first 5 come back in order |
| matching keeps an override | `maxMatches = 2` returns 2 |
| matching times out | a `search` that sleeps past `timeout` throws `.timedOut` and records `lookup timed out` |
| matching maps errors | `URLError(.notConnectedToInternet)` throws `.unreachable`. The app's `classify` is honoured. |
| ids keep the order asked | `records` returns `[c, a]` for ids `[a, b, c]`, so the result is `[a, c]` |
| ids drop duplicates | ids `[a, a]` give `[a]` |
| suggestions are empty | `suggestedEntities()` is `[]` |
| success records nothing | after a successful lookup, `ToolOutcomeLog.last` is unchanged |

The Example app keeps a real (non-probe) `ProductEntity`, its query and an `AddToCart` tool, with an evaluation in `SiriAIKitExampleEvals`. The owner runs it on the phone before release.

## Not in this spec

- Records as results, snippets, and passing records to other apps.
- Transient entities filled from speech.
- Spotlight indexing of records.
- Record parameters in `siri-tools.json` and the Expo generator.
- Several records in one parameter (`[ProductEntity]`).
