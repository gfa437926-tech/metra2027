# METRA Flutter Android pilot build

## Verified CI artifact

The Flutter CI workflow builds a debug APK after analysis and the full Flutter test suite pass, then uploads it as the `metra-flutter-android-debug` artifact. Debug APKs are for internal pilot/testing only and are not a Play Store release.

## Local build

```bash
cd flutter-app
flutter pub get
flutter analyze
flutter test --concurrency=1
flutter build apk --debug --dart-define=METRA_API_BASE_URL=https://your-metra-api.example
```

The current Android source tree still requires reviewed Gradle wrapper support files. CI generates those support files from the pinned Flutter toolchain for the build; do not run `flutter create` into a duplicate project or overwrite the existing manifest/deep-link configuration.

## Release signing

A production APK/AAB must be signed with the organization's protected release keystore and must use the production HTTPS API origin. Never commit keystore files, passwords, service credentials or signing secrets. The CI debug artifact is not production-signed.

## iOS

iOS builds require macOS, Xcode, a reviewed iOS runner, and the organization's signing/provisioning configuration. No iOS release artifact is claimed by the Android pilot workflow.

## Backend prerequisite

The pilot APK currently validates the Flutter source, UI tests and Android packaging. It is not proof of a completed Flutter + local PostgreSQL product. Do not use it operationally until the local PostgreSQL backend integration, identity bootstrap, role-by-role authorization, database persistence and device E2E release gates are all green.
