# WorldTime

A native world clock for iOS, iPadOS, and macOS. It keeps track of cities across time zones, lets you scrub forward and back in time, finds the best meeting hour, and calculates flight arrival times — all completely offline with no network requests.

## Features

### Shared across iOS & macOS
- **Built-in city catalog** with offline search (including English and Chinese names) and reordering
- **Time scrubbing** to preview any hour across every tracked city at once, with optional **anchor city**
- **Best meeting time** finder that scores working and waking hours across your cities for the next 24 hours
- **Flight planner** showing departure and landing times in each city's local time zone, including day difference
- **Appearance & display settings**: system/light/dark mode, accent color, 12-hour/24-hour/system time format, and day/night symbols
- **52 interface languages** via String Catalogs (`Shared/Localizable.xcstrings`, `Shared/Cities.xcstrings`)
- **Offline by design**: no analytics, no accounts, and no network access

### iOS & iPadOS (`App/`, `Widget/`)
- **Home Screen widgets** (including extra-large on iPad) and **Lock Screen widgets**, sharing city order and time preview with the app through an App Group
- **Live Activity & Dynamic Island** (iOS 18+) showing up to four cities in live time with controls to shift an hour earlier or later
- **Wide / landscape layout** placing the city list alongside an overview pane on iPad and iPhone landscape
- **In-app widget preview**

### macOS (`Mac/`)
- **Single-window layout** with per-city horizontal timelines
- **Menu bar item** displaying up to two cities in live time (local time skipped since the system clock is right next to it)
- **Open at login** option
- **Sandboxed** with Hardened Runtime enabled

## Requirements

- **Xcode** (with Swift 5.0 toolchain)
- **XcodeGen** (`brew install xcodegen`) if you regenerate the Xcode project from `project.yml`
- **Deployment targets**: iOS / iPadOS 17.0+, macOS 26.0+ (Live Activity requires iOS 18.0+)

## Project Structure

```
App/        iOS/iPadOS app views, stores, and assets
Mac/        macOS app views, menu bar extra, login item, and assets
Shared/     Models, city catalog, time math, widget views/intents, localizations
Widget/     iOS WidgetKit extension and Live Activity
UITests/    iOS UI test suite
tools/      Helper script for rendering app icons
project.yml XcodeGen project specification
```

## Build from Source

1. Clone the repository:

   ```sh
   git clone https://github.com/hyttgmail/WorldTime.git
   cd WorldTime
   ```

2. Open `WorldTime.xcodeproj` in Xcode (or regenerate it first with `xcodegen generate`).

3. Before running on a physical device or signing with your own certificate, update these values in `project.yml` (and re-run `xcodegen generate`), or change them in Xcode's Signing & Capabilities:
   - `DEVELOPMENT_TEAM` — set to your Apple Developer Team ID
   - `bundleIdPrefix` / `PRODUCT_BUNDLE_IDENTIFIER` — change `com.alphapengwang.worldtime` to your own bundle ID
   - App Group (`group.com.alphapengwang.worldtime`) in `project.yml`, `App/WorldTime.entitlements`, `Widget/WorldTimeWidget.entitlements`, and `Shared/SharedStore.swift`

### Command-line examples

Build the iOS app for the Simulator:

```sh
xcodebuild -project WorldTime.xcodeproj -scheme WorldTime -destination 'generic/platform=iOS Simulator' build
```

Build the macOS app locally without a provisioning profile:

```sh
xcodebuild -project WorldTime.xcodeproj -scheme WorldTimeMac -configuration Debug CODE_SIGN_IDENTITY=- build
```

## License

MIT — see [LICENSE](LICENSE).
