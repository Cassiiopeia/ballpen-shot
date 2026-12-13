# Contributing to BallPinShot

Thanks for your interest. BallPinShot draws the golf ball flight on a swing video, on the device. The app is a Flutter project.

> **License:** this repository does not have a license yet, and no decision has been made. Until one is chosen, all rights stay with the authors. Opening a pull request does not promise that your change will be accepted, and we make no promise now about how future contributions will be licensed. If that is a problem for you, please open an issue before you start work.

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
