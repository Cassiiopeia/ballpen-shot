# Contributing to BallPinShot

Thanks for your interest. BallPinShot draws the golf ball flight on a swing video, on the device. The app is a Flutter project.

> **License:** BallPinShot is proprietary software, not open source. All rights belong to SUH SAECHAN (see [LICENSE](LICENSE)). You may read the code, fork it on GitHub and build it locally to prepare a contribution. Any other use needs written permission. Opening a pull request does not promise that your change will be accepted.

## Your contribution and its license

By opening a pull request or otherwise submitting a contribution, you confirm that you wrote it (or have the right to submit it) and you grant SUH SAECHAN a perpetual, worldwide, non-exclusive, royalty-free, irrevocable license to use, copy, modify, sublicense and distribute your contribution as part of BallPinShot, including in commercial products and under any license the project chooses. You keep the copyright in your contribution. If you cannot agree to this, please do not submit a contribution.

(한국어 요약: 기여물을 제출하면 본인이 쓴 것임을 확인하고, 프로젝트가 그 기여물을 상업적 제품을 포함해 영구적·무상으로 쓰고 수정·배포할 수 있도록 허락한 것으로 봅니다. 저작권은 기여자에게 남습니다.)

## Language

- Issues, pull requests, commit messages and code review are in **English**.
- The app interface and most docs under `docs/` are in **Korean**. You do not need Korean to fix most issues. Use the [glossary](docs/glossary.md) (Korean) if you touch screen text, and ask in the issue when unsure.

## Set up

You need Flutter **3.38.9** (stable, Dart 3.10.8 or newer) and Git. `flutter doctor` must pass for the platform you want to run.

| Your system | Can run | Install |
|---|---|---|
| macOS | iOS 16+, Android, web | [Flutter](https://docs.flutter.dev/get-started/install/macos), Xcode and CocoaPods for iOS, Android Studio for Android |
| Windows | Android, web | [Flutter](https://docs.flutter.dev/get-started/install/windows), Android Studio (its bundled JDK works; the app targets Java 17) |
| Linux | Android, web | [Flutter](https://docs.flutter.dev/get-started/install/linux), Android Studio |

```bash
git clone https://github.com/Cassiiopeia/ballpen-shot.git
cd ballpen-shot
flutter pub get
flutter run -d chrome   # web editor, works on every system (manual tracing only)
flutter run             # a connected phone or emulator, for automatic analysis
```

Automatic analysis runs only on iOS and Android. If you do not have a phone, the web editor and the unit tests cover most changes.

## Before you open a pull request

Run both and make sure they pass:

```bash
flutter analyze
flutter test
```

If `flutter test` fails in `test/architecture`, you broke a code rule from `docs/architecture/rules/*.rule`. Fix the code. Do not add lines to a `.allow` file (lines may only be removed). The rule format is in [docs/architecture/rules/README.md](docs/architecture/rules/README.md).

Code rules (names, comments, layers, no hard-coded colors or spacing in screens) are in [docs/architecture/CONVENTIONS.md](docs/architecture/CONVENTIONS.md) and [docs/architecture/stacks/flutter.md](docs/architecture/stacks/flutter.md). Short version: new code reads like its neighbours, names are full words, comments say why in one short line.

## Workflow

1. Pick an issue labelled [`good first issue`](https://github.com/Cassiiopeia/ballpen-shot/labels/good%20first%20issue) or [`help wanted`](https://github.com/Cassiiopeia/ballpen-shot/labels/help%20wanted), or open one for what you want to change. Say in the issue that you are taking it.
2. Fork, then branch from `main` (there is no `develop` branch).
3. Keep the change small and on one topic. A refactor and a feature are two pull requests.
4. Open a pull request to `main`. Fill in the template and link the issue.
5. CI must be green: `flutter analyze` and the Android and iOS builds, plus `flutter test` in the contributor checks. A maintainer reviews and merges.

Releases and store deployments are done by the maintainers only. Do not touch the `deploy` branch or the files that drive releases (`version.yml`, `CHANGELOG.*`, `.github/workflows`) unless an issue asks for it.

## Test videos

Do not attach or commit videos of other people. If a bug needs a video, describe it or use a clip of yourself, and remove faces and names first.

## Security

Do not report security problems in a public issue. See [SECURITY.md](SECURITY.md).
