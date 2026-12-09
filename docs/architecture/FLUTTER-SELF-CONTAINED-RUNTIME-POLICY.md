# METRA Flutter self-contained runtime policy

**Target:** `mobile/metra_mobile/`  
**Branch:** `feature/flutter-legacy-operations-workspaces`

## Requirement interpretation

METRA's third-party packages must be **built into the application**: their Dart code and required native plugin code are resolved during development/build, then compiled, linked, or packaged into the signed Android/iOS application. At runtime, the installed app executes those bundled components locally; it must not contact package registries, download library files, or load executable code from external hosts.

This does not mean removing every package from the source project. Flutter itself includes the Flutter engine and Dart runtime, and platform integrations may include native SDK code. A literal zero-library Flutter app is not achievable or desirable. The target is a **self-contained installed app with a minimized, reviewed, build-time dependency set**. The presence of a package in `pubspec.yaml` does not by itself mean that the app downloads it at runtime.

## Mandatory runtime rules

1. No runtime package installation, package-manager invocation, dynamic library download, executable/plugin download, remote Dart/JavaScript/WASM execution, or remote feature code.
2. No third-party CDN script, remote module loader, or webview-based code dependency.
3. Package and native plugin code must be compiled/linked or otherwise packaged into the signed application during the controlled build.
4. Runtime configuration may contain service URLs and public configuration only; never embed private server secrets, service-role keys, signing keys, or privileged credentials in the app.
5. Backend communication is allowed only through documented METRA API contracts over authenticated HTTPS (local loopback HTTP remains limited to the explicitly approved local-development configuration). Network API calls are not the same thing as downloading executable libraries. Calling code from a package already bundled in the app is allowed; dynamically fetching that package's code is not.
6. Offline-capable screens and local records must continue to work without a third-party code host. Remote data features may report unavailable when their approved METRA backend is unreachable.
7. Map rendering code must be packaged. Map tiles are data, not libraries; if offline maps are required, approved map data must be downloaded through an explicit data workflow or bundled, subject to licensing and size constraints. Do not silently depend on a third-party tile service.
8. All direct and transitive packages must be inventoried from the lockfile, reviewed for license, maintenance, vulnerabilities, platform support, and necessity. Pin reproducible versions through the committed lockfile.

## Repository inventory snapshot (2026-12-09)

The committed `mobile/metra_mobile/pubspec.yaml` currently declares six non-SDK runtime dependencies: `http`, `supabase_flutter`, `flutter_secure_storage`, `shared_preferences`, `flutter_map`, and `latlong2`. It also declares `flutter_lints` as a development-only dependency. The committed lockfile currently contains **113 package entries** (including transitive and SDK packages). This is a source dependency inventory, not a claim that 113 separate libraries are dynamically loaded at runtime. Hosted package sources such as pub.dev are build-time resolution/download locations; their application code is expected to be compiled or packaged into the release artifact.

The station directory currently requests OpenStreetMap tile images from `tile.openstreetmap.org`. Those tiles are map **data**, not executable libraries. The map renderer and its code are bundled with the app, but map imagery currently depends on a remote tile service. If the product requirement expands to fully offline maps, that requires a separately approved tile-data packaging/cache strategy and licensing review; it must not be confused with the no-runtime-library-download requirement.

## Current direct package assessment

| Package | Build-time/runtime role | Current action |
|---|---|---|
| `http` | Compiled HTTP transport used by the API client | Keep until a first-party transport replacement is implemented and tested. |
| `supabase_flutter` | Auth/provider integration | Keep only while Supabase remains a supported provider; it must not trigger runtime package downloads. |
| `flutter_secure_storage` | Native secure-storage bridge | Keep; do not replace with plaintext preferences. |
| `shared_preferences` | Local preference/legacy migration support | Keep until the migration path is retired with upgrade tests. |
| `flutter_map` | Packaged map renderer | Keep while station map functionality is required; separately decide the map-tile data source. |
| `latlong2` | Coordinate primitives used by app source | Keep while imported directly; remove only with a tested replacement/refactor. |
| `flutter_lints` | Development-only analysis rules | Not shipped as a runtime feature dependency. |

## Source-level guard

A dependency-free Dart audit helper is provided at `mobile/metra_mobile/tool/check_no_runtime_code_loading.dart`. Run it from `mobile/metra_mobile` with `dart run tool/check_no_runtime_code_loading.dart`. It flags common dynamic-library/class loading, process execution, WebView JavaScript execution, and remote executable-asset URL patterns in app source. It is a heuristic guardrail—not a proof—and findings require manual review.

## Release verification gates

Before calling the application self-contained:

- Inspect `pubspec.yaml` and `pubspec.lock`; record all direct and transitive dependencies.
- Run `flutter pub deps --style=compact` and review the full dependency graph.
- Run the source-level guard above, then manually search source, Android, iOS, assets, and webview usage for dynamic code loaders, remote scripts, executable downloads, and unapproved CDN dependencies.
- Build signed/release Android and iOS artifacts in a clean, network-restricted build environment after dependencies have been provisioned and verified.
- Install and launch those artifacts with runtime access to package registries/CDNs blocked; verify core screens and local workflows still function.
- Verify API features fail closed and display a clear unavailable state when the configured METRA backend cannot be reached.
- Record artifact hashes, dependency inventory, license/vulnerability review, and test results.

## Important boundary

A self-contained application does **not** mean a disconnected application. Authentication, synchronization, central reporting, and other server-backed functions still communicate with the configured METRA backend. The bundled SDK/client code performs those calls locally; it must not fetch its own library code at runtime. The app must not fetch third-party executable code to perform those functions. Remote map tiles, fonts, images, analytics, crash reporting, and push services are separate runtime data/service dependencies and require explicit approval or a bundled/offline alternative.

## Status

This document defines the acceptance policy; it is not evidence that the current APK/IPA has already passed network-isolation tests. No dependency was removed as part of this policy change. Removal must follow an implementation, migration tests, dependency-graph review, and successful release builds—not an unverified edit to the package manifest.
