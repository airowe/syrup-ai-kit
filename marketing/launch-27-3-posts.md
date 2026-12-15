# Launch posts for iOS 27.3 (drafts, not sent)

Repo: https://github.com/airowe/syrup-ai-kit
Current versions: Swift package 0.4.1, `expo-syrup-ai-kit` 0.4.2 on npm.

Before posting:
- The device results in the README are from the 27.3 beta (Nov 12 and Dec 5). Once a run on iOS 27.3 (24C69) passes, drop "on the 27.3 beta" from the Show HN text.
- iOS 27.3 shipped on Monday, Dec 14. If you post later in the week, keep the wording as "out now", not "today".

## Bluesky (under 300 characters)

iOS 27.3 is out, and its Siri AI Developer Preview lets Siri call your app's own tools.

Syrup AI Kit turns your existing API calls into Siri tools and tests them with Siri Evaluations on an iPhone. Swift, Expo and React Native, plus agent skills.

github.com/airowe/syrup-ai-kit

## X (under 280 characters)

iOS 27.3 is out with the Siri AI Developer Preview: Siri can call your app's tools.

Syrup AI Kit turns your API calls into Siri tools and tests them with Siri Evaluations on a device. Swift, Expo and React Native.

github.com/airowe/syrup-ai-kit

## Show HN

**Title:** Show HN: Syrup AI Kit – build and test Siri AI tools for iOS 27.3

**Text:**

iOS 27.3 is out with Apple's Siri AI Developer Preview, which lets Siri call tools your app defines. People can ask about their orders or bookings, or ask Siri to act.

I built Syrup AI Kit while trying it on a real app. It has three parts:

- SyrupAIKit: wraps an existing API call as a Siri tool, with consistent answers when the call fails and a log of what each call did.
- SyrupAIEvalKit and the `syrup-ai-eval` CLI: run Apple's Siri Evaluations on a device and tell real failures apart from runs that were cut short. Each tool can have a negative control, a switch that breaks it on purpose, so you know a pass means something.
- An Expo config plugin and agent skills, so Expo and React Native apps can use it, and coding agents can write and test the tools.

Limits: the preview only reaches your own development builds and internal TestFlight testers, not App Store users yet. The docs cover keeping it out of App Store builds. Siri Evaluations need a physical iPhone; Siri didn't work in the Simulator when I tried. Mac apps are supported but haven't been run against Siri yet.

The README has results from runs on an iPhone 16 Pro on the 27.3 beta. I'd like to hear from anyone trying the preview on their own app.
