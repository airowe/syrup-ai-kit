# Marketing research, Nov 12 2026

## The market right now
- Apple opened the Siri AI Developer Preview to all developers on Nov 3, 2026 (iOS 27.3 betas). App Store submission opens in spring. https://developer.apple.com/news/?id=gdk2umrf
- Expo SDK 58 ships expo-app-intents (alpha). Expo itself is writing about it on dev.to. https://expo.dev/changelog/sdk-58-beta
- Others are already writing about it: Very Good Ventures (Nov 9, Flutter, sells Siri AI testing as a service), a dev.to post on RN background calls (Nov 12, 0 comments), and appycodes on expo-app-intents.
- An open-source Expo app is planning Siri AI with no library chosen: meetcal/meetcal-app#519 (opened Nov 4). It names an Expo config plugin as one option.
- No one else publishes tested pass rates or a way to test Siri tools from Expo. That's the gap.

## What drives adoption (practitioner consensus, little hard data)
- Credibility beats hype: show it working. "Developers don't believe marketing pages, but they'll believe a working cURL."
- Docs and a 5-minute "hello world" do most of the marketing. Every link and example must work.
- Stars measure visibility; downloads measure use. Star growth is front-loaded in a repo's early life (Borges et al., 2016).
- Show HN: a plain title, a founder comment within minutes, nothing gated. Several projects only reached the front page on a 2nd or 3rd try.
- Seed 2–3 communities by being useful there before sharing your own project.
- A demo under 90 seconds; README GIFs of 5–10 seconds showing one journey.
- Personal outreach converts far better than broadcast.

## Graphics (GitHub social preview)
- 1280×640 PNG/JPG under 1 MB. It must read at thumbnail size. It's a recognition aid, not a README.

## Apple trademark rules that apply
- No Apple trademarks in our product name (the name is Syrup AI Kit, fine). Watch the older "siri-ai-expo" repo name.
- Referential use ("works with Siri AI") is OK if it doesn't imply endorsement.
- No Apple logos, no imitation of Apple's trade dress or typefaces.
- Show photos of a real Apple device, not an artist's drawing of one.
- Credit line: "Siri and iPhone are trademarks of Apple Inc., registered in the U.S. and other countries and regions."
- https://www.apple.com/legal/intellectual-property/guidelinesfor3rdparties.html

## Open-source apps for the demo (see the subagent report)
1. Bluesky social-app (18.4k stars, Expo 58 CNG, public API with no sign-in). Showcase fork; upstream unlikely.
2. Wikipedia iOS (3.5k stars, Swift, public API with no sign-in). Best demo; upstream goes through Phabricator.
3. Streamyfin (5.4k stars, Expo 58, Jellyfin). The most open to outside PRs.
4. Ice Cubes (7.1k stars, SwiftUI, already has App Intents). The best native upstream candidate.
Ruled out: NetNewsWire (no AI features), Home Assistant (no agent contributions).

## Distribution channels
- iOS Dev Weekly has a suggestion form and points libraries to the Swift Package Index.
- No submission route found for This Week in React; contact the author.
