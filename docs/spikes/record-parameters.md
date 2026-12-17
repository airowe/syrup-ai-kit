# Spike: record parameters through `SiriRecordQuery`

**Spec:** `docs/superpowers/specs/2026-11-11-record-parameters-design.md`
**Probe:** `Example/SiriAIKitExample/ProbeProductEntity.swift`, `Example/SiriAIKitExampleEvals/ProbeRecordEvaluationTests.swift`. Throwaway code: Task 5 of the plan replaces it.

## 1a. Does Xcode see a query that conforms through the kit? Yes.

Xcode 27.3 beta (27C5020n), `generic/platform=iOS`, signing off.

`ProbeProductQuery` conforms only to `SiriRecordQuery`, the kit's protocol in the SiriAIKit package. In `Metadata.appintents/extract.actionsdata`:

- `ProbeProductEntity` is listed with `defaultQueryIdentifier = SiriAIKitExample.ProbeProductQuery`.
- `ProbeAddToCartIntent`'s `product` parameter has the entity type, with `dynamicOptionsSupport = 2`, and its description is recorded.
- The query's capabilities are compared below.

| Query | Conforms to | `capabilities` |
|---|---|---|
| `ProbeProductQuery` | `SiriRecordQuery` (kit) | 70 |
| control | `EntityStringQuery` directly | 70 |
| negative control | `EntityQuery` only, no string search | 66 |

The kit-conforming query matches the direct one, and the query without string search differs (bit 4). So Xcode records the string search through another module's protocol.

**One finding:** Swift can't infer `EntityQuery.Entity` through `SiriRecordQuery`. The build fails with "protocol requires nested type 'Entity'". The app's query declares `typealias Entity = ProductEntity`. That is one line, and the docs must show it.
