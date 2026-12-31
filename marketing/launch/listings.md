# Listing submissions (drafts, not submitted)

Each of these is a pull request or form on someone else's site. Nothing is sent until you approve it.

## Swift Package Index

PR to `SwiftPackageIndex/PackageList`, adding one line to `packages.json`:

```
"https://github.com/airowe/syrup-ai-kit.git",
```

Their checks need: a `Package.swift` at the root (yes), at least one semantic version tag (`0.4.0`, yes), and a public repo (yes).
They build each package for every platform it declares. SyrupAIEvalKit needs the Xcode 27.3 beta, so expect failed builds
on their stable Xcode at first. That's OK for a listing, but say so in the PR.

## React Native Directory

PR to `react-native-community/directory`, adding an entry to `react-native-libraries.json`:

```json
{
  "githubUrl": "https://github.com/airowe/syrup-ai-kit/tree/main/expo-plugin",
  "npmPkg": "expo-syrup-ai-kit",
  "ios": true,
  "configPlugin": true,
  "expoGo": false,
  "newArchitecture": true
}
```

Check the field names against their CONTRIBUTING at submission time; they change the schema now and then.

## GitHub repo settings (you, in the browser)

- Settings > General > Social preview: upload `docs/assets/social-preview.png` from the repo.
- About: set the website to the npm page, https://www.npmjs.com/package/expo-syrup-ai-kit
- Description, suggested: "Let Siri AI call your app's API, and prove it on a real iPhone. Swift package and Expo plugin for Apple's Siri AI Developer Preview."
