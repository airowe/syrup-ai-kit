---
name: siri-ai
description: Use when asked to make an iOS, Expo or React Native app work with Siri, Siri AI, the new Siri or Apple Intelligence in Siri, to let people talk to or ask Siri about the app, or to set up App Intents so Siri can use it. Start here before the other Siri AI skills.
license: MIT
---

# Making an app work with Siri AI

## Overview

Siri AI is Apple's Siri AI Developer Preview (iOS 27.3 SDK). An app joins it through **tools**: App Intents marked `@AppIntent(.tool)` that Siri calls to answer a question ("where's my order?") or do one action ("add milk to my list"). SyrupAIKit (`https://github.com/airowe/syrup-ai-kit`) and its Expo plugin, `expo-syrup-ai-kit`, cover the parts that are easy to get wrong. This skill picks the next skill to read.

## 1. Find the app's stack

| What the repo has | Stack |
|---|---|
| `expo` or `react-native` in `package.json`, an `app.json` or `app.config.*` | Expo / React Native |
| An `.xcodeproj` or `Package.swift`, Swift sources, no React Native | Native iOS |

## 2. Read the skill for the job

| The person wants | Expo / React Native | Native iOS |
|---|---|---|
| Siri in their app, and no tools are chosen yet | `siri-ai-discover` | `siri-ai-discover`, which sends native apps to its `native-swift.md` |
| To set up the kit or write a tool | `expo-syrup-ai-kit` | `siri-ai-tool` |
| Proof that Siri calls the tool, or to read an evaluation | `siri-ai-eval` | `siri-ai-eval` |
| Proof before there's a phone, or on a Simulator | `siri-ai-eval`, "Before you have a phone" | The same |
| Siri to chain several tools for one request (App Skills) | `siri-ai-discover`, then the plugin's `skills` option | Add a Skills Bundle to the app target in Xcode |

A vague request ("add Siri", "make it work with Siri AI") starts with discovery: which questions and actions people would ask Siri for.

### What can be proven where

| Without a phone | Only on a phone |
|---|---|
| `syrup-ai-eval check <App.app> --expect <Name>Intent` reads the built app: is the tool in it, and what will Siri read about it? | Does Siri pick the tool for what the person says? |
| `harness.runTool("<Name>Intent")` on an iOS 27.3 Simulator runs the tool without Siri: does it answer, and fail as it should? | Does its answer reach the person, in Siri's words? |

Both need the kit release after 0.4.2. Do both before asking for the phone, and never report either as proof that Siri works.

## 3. Tell the person what the preview allows

Say this before writing code, so they don't expect more than Siri can do yet:

- It needs Xcode 27.3 or later, and an iPhone that supports Apple Intelligence on iOS 27.3 or later.
- Tools reach only the developer's own builds and internal TestFlight testers; not external testers or the App Store. Builds for those can still include the tool code, which the system ignores there.
- Siri runs it only in the languages Siri AI supports (English, French, Japanese, Korean, Portuguese and Spanish, with more being added), not in the EU on iOS, and not for people under 13.

## Not covered here

- **Other Apple Intelligence features** (Writing Tools, Image Playground, the Foundation Models framework): they aren't Siri tools. Say so instead of using these skills.
- **Older Siri paths** (SiriKit intents, `AppShortcutsProvider` phrases): they aren't Siri AI tools. If the person wants those, say this kit is for the Siri AI preview.

## If the other skills are missing

Install them before going on. In Claude Code:

```
/plugin marketplace add airowe/syrup-ai-kit
/plugin install syrup-ai-kit@syrup-ai-kit
```

For other agents, see the kit's `INSTALL.md`.
