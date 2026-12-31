# Good first issues (drafts, not filed)

None of these needs an iPhone set up for Siri AI. Each would get the `good first issue` label.

## 1. `syrup-ai-eval summarize --markdown`

Print each evaluation as a Markdown table: evaluation, runs, real pass rate, and one line on what Siri did. The tables
under "Verified on a device" in the README are written by hand from `summarize` output today. Add the option to
`parseOptions` in `Sources/syrup-ai-eval/main.swift`, and a `SummaryFormatter.markdown` beside `text` and `json`,
with tests in `SyrupAIEvalSummaryTests`.

## 2. A JSON Schema for `siri-tools.json`

The plugin already accepts a `$schema` field, but there's no schema to point it at. Publish
`expo-plugin/siri-tools.schema.json` describing the format in `declaration.ts` (tool fields, parameter types, enum
`cases`, `request`, `reply`, `returns`), and add a test that every fixture under `__tests__/fixtures/siri-tools`
validates against it. Editors then autocomplete and flag mistakes before prebuild does.

## 3. `syrup-ai-eval --help`

`syrup-ai-eval --help` and `-h` currently print the usage as an error and exit 64. Print it to stdout and exit 0
instead, and list what each option does. Test `parseOptions` for both.
