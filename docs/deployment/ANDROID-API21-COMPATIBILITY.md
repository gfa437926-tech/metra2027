# Android 5.0+ compatibility (API 21)

## Requirement

METRA's Android application must install and run on Android 5.0 Lollipop (API 21) and later. API 21 is the minimum supported device level; newer Android versions remain supported.

## Why a separate Android build lane is required

The normal client CI currently uses Flutter 3.47.9. Flutter 3.35 raised the Flutter engine's minimum Android SDK to API 24, so lowering only the app's Gradle `minSdk` cannot restore Android 5 compatibility. See the Flutter 3.35 release notes and minimum SDK guidance:
- https://flutter.dev/blog/whats-new-in-flutter-3-35
- https://docs.flutter.dev/release/breaking-changes/android-kitkat-deprecation

The Android 5 lane therefore uses Flutter 3.32.8, before the API 24 engine minimum. It builds the same application source in an isolated CI workspace with an Android-5-compatible dependency graph. It does not alter the repository's normal `pubspec.lock`.

## Isolated compatibility dependency pins

The compatibility lane temporarily resolves:
- `supabase_flutter 2.15.4` (Dart SDK compatible with Flutter 3.32 / Dart 3.8)
- `flutter_secure_storage 9.2.4` (before v10 raised its Android minimum to API 23)
- `shared_preferences 2.5.3` (before v2.5.4 raised its Flutter/Dart baseline)

The newer `flutter_secure_storage 10.x` line requires Android API 23, and newer `shared_preferences` releases require newer Flutter/Dart baselines. These are not used in the API 21 compatibility build. The normal app dependency graph remains unchanged.

Sources:
- https://pub.dev/packages/flutter_secure_storage/changelog
- https://pub.dev/packages/shared_preferences/changelog
- https://pub.dev/packages/supabase_flutter/versions

## CI acceptance gates

The `android-api21` job:
1. Uses Flutter 3.32.8 and Java 17.
2. Creates a temporary compatible dependency lock in the isolated CI checkout.
3. Generates the Android runner and explicitly sets the app `minSdk` to 21.
4. Scans resolved Android plugin Gradle files and manifests for a minimum SDK above 21.
5. Runs Flutter analysis against the legacy toolchain.
6. Builds both a release APK and the local-loopback trial debug APK.
7. Inspects both APK manifests with `aapt` and requires `sdkVersion:'21'`; the release APK must include both `armeabi-v7a` and `x86_64` native libraries.
8. Builds a separate secure-storage probe app using the same resolved dependency graph, then performs an encrypted write/read/delete round-trip on the Android 5.0 / API 21 x86_64 emulator.
9. Installs and launches the actual METRA release APK on that emulator after the secure-storage probe succeeds.
10. Publishes the METRA release APK, local-trial debug APK, secure-storage probe APK, and compatibility lockfile as a 14-day CI artifact.

A successful compile, encrypted-storage round-trip, and CI emulator launch are necessary but do not replace installation and runtime tests on physical Android 5.0/5.1 ARMv7 devices. Those acceptance tests remain required before claiming fully verified physical-device compatibility.

## Security and maintenance boundaries

- The Android 5 compatibility lane does not weaken API endpoint authorization, account/station scope, or server-side validation.
- The debug APK permits cleartext HTTP only for the device's own loopback trial endpoint; release networking remains governed by the existing API configuration policy.
- Android 5 devices do not support every newer platform security feature. Any optional biometric or platform feature unavailable on API 21 must be disabled or degrade safely; secure credential storage must continue to use the compatible encrypted-storage implementation.
- Flutter 3.32.8 is an older toolchain line. Keeping Android 5 support requires a dedicated security-maintenance and dependency-review lane. Do not silently upgrade this lane to Flutter 3.35+ or newer secure-storage/shared-preferences packages; the CI API 21 gate must fail if compatibility is lost.
- The regular Flutter 3.47.9 builds remain useful for newer Android devices, but they are not the Android 5 deliverable.

## Current status

The dedicated Android API 21 CI job passed on PR #94 head `e11ffe4b0823bd83d8d09f7dc8ff1a2de405d0a7` in [Client CI run `50657518105`](https://github.com/gfa437926-tech/metra2027/actions/runs/50657518105). It built the Release and local-trial Debug APKs, passed the encrypted secure-storage write/read/delete round-trip, verified `minSdk=21` and the required release ABIs, then installed and launched the actual METRA Release APK on an Android 5.0/API 21 x86_64 emulator. This verifies the CI/emulator compatibility gate. Physical Android 5.0/5.1 ARMv7 device acceptance, production signing, and the older Flutter 3.32.8 security-maintenance policy remain outstanding; therefore this is not a production-signed Android release or a claim of physical-device acceptance.
