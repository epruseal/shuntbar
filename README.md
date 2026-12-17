# Shuntbar

A macOS menu bar app that shows account-pool usage of a
[shunt](https://github.com/pleaseai/shunt) server at a glance.

Shuntbar polls `GET /admin/api/pool` and shows, per provider and per account:

- utilization bars for the 5h, 7d, and 7d Fable-scoped quota windows
- reset times (absolute and remaining)
- selection priority, availability, cooldowns, near-quota state
- burn-rate headroom when the server has `[server.pool]` configured

The menu bar shows only an icon; it switches to a warning triangle when the
fetch fails, the app is not configured yet, or any provider has no available
account left. The window button in the popover opens the same view as a
regular window that stays open and keeps refreshing.

## Requirements

- macOS 14 or later
- Xcode command line tools (Swift 5.9+) to build

No third-party dependencies; the app uses only system frameworks.

## Build and install

Download the zip from the [Releases](../../releases) page, unzip, and move
`Shuntbar.app` to `/Applications`. The bundle is ad-hoc signed (no
Developer ID), so macOS quarantines the download; clear it once before
the first launch:

```sh
xattr -d com.apple.quarantine /Applications/Shuntbar.app
```

Or build from source, which needs no quarantine step:

```sh
make app
cp -R Shuntbar.app /Applications/
open /Applications/Shuntbar.app
```

`make test` runs the unit tests. `make run` builds and launches the bundle
from the working directory.

## Layout

- `Sources/ShuntCore`: the platform-neutral library. It holds the response
  models, `PoolClient`, `PoolStore`, the Keychain token store and the display
  rules. It builds for macOS 14 and iOS 27.2 and has no UI code.
- `Sources/Shuntbar`: the macOS menu bar app. It depends on `ShuntCore`.
- `Tests/ShuntCoreTests`: unit tests for `ShuntCore`.
- `iOS/`: the iOS app and its home screen widget (see below). It depends on
  `ShuntCore` through a local package reference.

To check that `ShuntCore` still compiles for iOS (needs Xcode with the iOS
27.2 SDK; CI does not run this step):

```sh
xcodebuild -scheme ShuntCore -destination 'generic/platform=iOS Simulator' build
```

## Configure

Click the menu bar icon, open Settings (gear button), then set:

- **Server**: your shunt base URL, e.g. `http://localhost:3001`
- **Admin token**: the value shunt expects in the `x-shunt-admin-token`
  header. It is stored in the macOS Keychain, never in preferences.
- **Refresh every**: polling interval (10s to 5min, default 1min)

Press **Apply** to save the token and refresh immediately.

## iOS app

`iOS/Shuntbar.xcodeproj` holds an iOS 27.2 app and a WidgetKit extension.
The app shows the same pool view as the menu bar app, with pull to refresh.
The widget comes in small and medium sizes for the home screen and a
rectangular size for the Lock Screen. The Lock Screen size shows up to three
most used accounts, each with the fullest usage window as a bar and a
percentage, and the update time. It uses no color, because the Lock Screen
draws widgets in one tint. The widget fetches the pool when
WidgetKit asks for a timeline, then asks again after about 15 minutes; it
does not poll live. Saving the settings reloads the widget at once.

Settings has three fields: **Host** (for example `rpi5-claw`, or a full
`https://` URL), **Port** (for example `3001`) and **Admin token**. A host
without a scheme uses `http://`. Host and port live in the App Group
`group.dev.shuntbar`; the token lives in the Keychain under the same group,
so the widget can read both.

The project has no signing team, so it builds for the simulator only:

```sh
xcodebuild -project iOS/Shuntbar.xcodeproj -scheme Shuntbar \
  -destination 'platform=iOS Simulator,OS=27.2,name=iPhone 18 Pro' build
```

To run on a device, set a team in Xcode and change the App Group and
bundle identifiers to ones your team owns. Debug builds accept
`-ShuntbarScreen settings` or `-ShuntbarScreen widgets` as launch
arguments, and the `SHUNTBAR_SEED_HOST`, `SHUNTBAR_SEED_PORT` and
`SHUNTBAR_SEED_TOKEN` environment variables (pass them with simctl's
`SIMCTL_CHILD_` prefix) to save settings without typing.

The project file is written by hand. It uses Xcode folder-synchronized
groups, so a new Swift file in `iOS/App`, `iOS/Widget` or `iOS/Shared` joins
its targets without a project edit. `iOS/Shared` builds into both targets.

## Start at login

Enable the "Start at login" checkbox in the app's Settings. It uses
SMAppService, so the same entry also shows up (and can be managed)
under System Settings → General → Login Items. The checkbox only works
when the app runs from a real .app bundle.

## Notes

- The bundle is ad-hoc signed. After rebuilding, macOS may ask again for
  permission to read the Keychain item; choose "Always Allow" to silence it.
- `Info.plist` sets `NSAllowsArbitraryLoads` because self-hosted shunt
  servers are commonly plain http on a LAN, which App Transport Security
  would otherwise block. Use https if your server has it.
- On macOS 15+ the first connection to a LAN host triggers the Local
  Network permission prompt; accept it so the app can reach your server.

## License

MIT
