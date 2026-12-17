# openOMSI for iPhone and iPad

An unofficial, iOS-only fork of [openOMSI](https://github.com/openOMSI-org/openOMSI), an open-source
reimplementation of the OMSI 2 bus simulator. It is not an official openOMSI release and is not
affiliated with the owners of OMSI or OMSI 2.

Based on upstream `release/ios-0.3.60` (commit `e4cf2c8a0`).

## Differences from upstream

- Only the iPhone and iPad app is kept. The Android app, the desktop launcher, the Mac app, the
  servers, the website and the upstream CI are removed.
- Text chat and voice chat are removed. The app does not ask for the microphone.
- `apple/Resources/PrivacyInfo.xcprivacy` is added.

The Rust crates are shared with upstream and still contain code for other platforms behind `cfg`.

## Layout

| Path | Contents |
| --- | --- |
| `apple/` | SwiftUI app and launcher, XcodeGen project |
| `crates/` | the game, built as the static library `openomsi_game` |
| `assets/` | fonts, icons, loading screens, touch controls |
| `scripts/build-apple.sh` | builds the library, the Xcode project and the .ipa |

## Building

You need a Mac with Xcode and its iOS platform (Xcode > Settings > Components), Rust from
<https://rustup.rs>, and XcodeGen (`brew install xcodegen`).

Simulator:

```sh
scripts/build-apple.sh sim
```

Xcode project, to run on a device:

```sh
scripts/build-apple.sh project
open apple/openOMSI.xcodeproj
```

App Store build (`dist/apple/openOMSI.ipa`):

```sh
OPENOMSI_TEAM_ID=XXXXXXXXXX scripts/build-apple.sh ipa
```

To sign with an App Store provisioning profile that is already installed, instead of automatic
signing, add `OPENOMSI_IOS_PROFILE="<profile name>"`. The bundle identifier is
`io.github.turbo-devv.openomsi`; change it in `apple/project.yml` and `scripts/build-apple.sh`
to build under your own account.

The version is 0.3.60 unless `OPENOMSI_VERSION` is set. The build number is the commit count.

## Game files

The app contains no OMSI 2 content. You need your own copy of OMSI 2.

## License

AGPL-3.0-only, as upstream. See [LICENSE](LICENSE), [NOTICE.md](NOTICE.md),
[TRADEMARKS.md](TRADEMARKS.md) and [CONTRIBUTORS.md](CONTRIBUTORS.md).
