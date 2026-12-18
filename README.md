<div align="center">

<img src="docs/images/icon.png" alt="BallPinShot icon" width="96">

# BallPinShot · 볼핀샷

**Draw the golf ball flight on your swing video, on your device.**

For golfers who want to see and share the shape of a shot from a video taken on their phone.

**English** | [한국어](README.ko.md)

[![App Store](https://img.shields.io/itunes/v/6841714689?label=App%20Store)](https://apps.apple.com/app/id6841714689) [![CI](https://github.com/Cassiiopeia/ballpen-shot/actions/workflows/PROJECT-FLUTTER-CI.yaml/badge.svg?branch=main)](https://github.com/Cassiiopeia/ballpen-shot/actions/workflows/PROJECT-FLUTTER-CI.yaml) [![Release](https://img.shields.io/github/v/release/Cassiiopeia/ballpen-shot?label=release)](https://github.com/Cassiiopeia/ballpen-shot/releases/latest) [![Site](https://img.shields.io/badge/site-live-4f46e5)](https://cassiiopeia.github.io/ballpen-shot/)

<img src="docs/images/editor.jpg" alt="Editor with a red trace on a swing video" width="240"> <img src="docs/images/color.jpg" alt="Changing the trace colour" width="240"> <img src="docs/images/library.jpg" alt="Library of saved shots" width="240">

</div>

## Get it

| Where | How |
|---|---|
| iPhone (iOS 16+) | [Free on the App Store](https://apps.apple.com/app/id6841714689) |
| Browser | [Web editor](https://cassiiopeia.github.io/ballpen-shot/app/) (manual tracing only, edits last for the session) |
| Android | Closed testing on Google Play, not yet public. Build from source below |

The app interface is in Korean.

## What you get

| Feature | What it does | iOS / Android | Web |
|---|---|:---:|:---:|
| Automatic trace | Finds the shot and draws the flight path; several videos are analysed one by one | ✅ | ❌ |
| Manual trace | Tap and drag points with a magnifier, move the landing spot, undo and redo | ✅ | ✅ |
| Line style | Presets, colours, effects, landing target, score overlay | ✅ | ✅ |
| Video export | Original, 1080p or 720p, normal or half speed, save or share | ✅ | ❌ |
| Library | Shots grouped by date, favourites | ✅ | ❌ |

Analysis and editing run on the device. There is no sign-up. [Privacy policy](https://cassiiopeia.github.io/ballpen-shot/privacy.html) (Korean).

## When it is not a fit

Automatic analysis can miss a shot depending on video quality, background and camera angle. Draw it by hand when that happens.

## Build from source

Local builds are allowed only to prepare or test a contribution (see [License](#license)).


```bash
flutter pub get
flutter run            # a connected iOS 16+ or Android device
flutter run -d chrome  # web editor
```

Checks: `flutter analyze` and `flutter test`. Code rules: [CONVENTIONS.md](docs/architecture/CONVENTIONS.md). Terms: [glossary](docs/glossary.md). Questions and bugs: [Issues](https://github.com/Cassiiopeia/ballpen-shot/issues).

<!-- AUTO-VERSION-SECTION: DO NOT EDIT MANUALLY -->
## Latest version : v0.62.1 (2026-12-18)

[View full version history](CHANGELOG.md)

## License

BallPinShot is proprietary software, not open source. Copyright (c) 2026 SUH SAECHAN, all rights reserved. You may read the code, fork it on GitHub and build it locally to prepare a contribution; any other use needs written permission. See [LICENSE](LICENSE) and [CONTRIBUTING.md](CONTRIBUTING.md). Third-party packages, fonts and sounds keep their own licenses.
