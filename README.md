# micro_lending_app

A new Flutter project.

## Development setup

After cloning, install the git hooks once:

```sh
flutter pub get
tool/install_hooks.sh
```

Every commit then runs `.githooks/pre-commit`, which stops the commit at the
first failure:

1. Secrets: keystores, `key.properties`, `.env` files and private keys are refused.
2. `pubspec.lock` must be staged together with `pubspec.yaml`.
3. `dart format` on the staged `.dart` files (fix: `dart format lib test`).
4. When `.arb` files change: `flutter gen-l10n`; stage the regenerated `lib/l10n` files.
5. `flutter analyze`.
6. `flutter test`.

Steps 3-6 only run when Dart code, l10n or package files are staged.
Skip the tests for one commit with `SKIP_TESTS=1 git commit ...`; skip every
check (emergencies only) with `git commit --no-verify`.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Learn Flutter](https://docs.flutter.dev/get-started/learn-flutter)
- [Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Flutter learning resources](https://docs.flutter.dev/reference/learning-resources)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.
