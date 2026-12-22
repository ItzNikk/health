# PulseFit

SwiftUI fitness tracker. Built with the iOS 27 SDK, runs on iOS 26 or later. No third-party libraries (XcodeGen only generates the project).

**Status: not yet compiled.** It was written without a Swift toolchain. The first GitHub Actions run is the first real build. If it fails, download the `build-log` artifact and share the `error:` lines.

## Get the IPA
1. Create a GitHub repository and upload this whole folder, including the hidden `.github` folder. Branch name `main`.
2. Open **Actions → Build IPA**. It runs on push, or press **Run workflow**.
3. Download the **PulseFit-ipa** artifact from the finished run and unzip it.

macOS runner minutes are limited on private repositories; check your plan.

## Install with Sideloadly
1. Install Sideloadly on Windows or Mac and connect your iPhone.
2. Drag in `PulseFit.ipa`, enter your Apple ID, press Start.
3. On the iPhone: Settings → General → VPN & Device Management → trust your Apple ID. Turn on Developer Mode if asked.

With a free Apple ID the app expires after 7 days. **Refresh by installing over the existing app with the same Apple ID. Do not delete it.** Do not change the bundle ID in Sideloadly. Make a backup (Home → Settings → Data management) before every update.

## Signing
The workflow produces an unsigned (ad-hoc) IPA; Sideloadly signs it. No certificates belong in this repository.
A development or ad-hoc export from CI needs a paid Apple Developer account and is not set up here.

## Apple Health
Sideloading tools may not register the HealthKit capability for a free Apple ID. If "Connect Apple Health" reports a missing permission, that is why. Everything else works without it. Building from Xcode on a Mac with your own team, or a paid account, are the other routes to try.

## Google Health (Fitbit, Pixel Watch)
In the Google Health app open Connections → Apps and services → Apple Health and allow sharing. Then connect Apple Health in PulseFit. This needs HealthKit to work on your install.

## Coach
- **On-device** (default): Apple's Foundation Models. Needs an Apple Intelligence capable iPhone with it turned on. Small context, so it sees a shortened summary.
- **Your API**: OpenAI-compatible or Anthropic endpoint, full https URL, model and key. The key is kept in the Keychain. Sharing must be switched on.

## Siri
"Log my weight in PulseFit", "Log water in PulseFit", "How was my week in PulseFit". Also available in Shortcuts.

## Not included
- Automatic iCloud sync or backup (needs a paid account). Save backups to iCloud Drive from the Files sheet.
- Background HealthKit delivery. Data syncs when you open the app.
- Scheduled background AI reviews. The weekly review runs when you open the app.
- Siri app schemas, widgets, Watch app, streaming replies.
- CI signing with certificates.
- UI tests, migration tests (there is only schema version 1), HealthKit denial tests.

## Known limits
- A workout in progress is saved on the phone. Reopen Workouts and tap Resume; Finish or Discard it before starting another. It is not part of backups.
- The routine editor adds, removes and reorders exercises; set counts come from your last session.
- Backups are not encrypted.

## Layout
`App` entry and tabs · `Design` theme · `Data` SwiftData schema · `Logic` pure calculations · `Features` screens · `Services` Health, AI, backup, PDF, notifications, Siri · `Tests`
