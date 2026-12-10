# Flutter dependency minimization and security audit

**Scope:** `mobile/metra_mobile/` on `feature/flutter-legacy-operations-workspaces`  
**Audit basis:** `pubspec.yaml`, `pubspec.lock`, and direct Dart imports inspected on 2026-12-09.  
**Decision:** Do not delete a dependency merely to reduce the package count. Every currently declared direct dependency has an observed runtime, compatibility, or development use. Reassess after feature freeze and a successful clean build/test run.

## Direct dependency inventory

| Package | Current constraint / locked version | Observed use | Decision |
|---|---:|---|---|
| `http` | `^1.2.2` / 1.6.0 | `MetraApiClient` HTTP transport | Keep; replacing it requires a transport refactor and equivalent timeout/error/security tests. |
| `supabase_flutter` | `2.18.2` / 2.18.2 | Auth/bootstrap integration in `core/auth/metra_auth.dart` and `main.dart` | Keep for the planned Supabase provider; do not initialize or require it for the local-only trial unless configured. |
| `flutter_secure_storage` | `10.3.4` / 10.3.4 | Secure token and local secret storage | Keep; security-critical, not a cosmetic dependency. |
| `shared_preferences` | `^2.5.6` / 2.5.6 | Legacy preference migration/read path in `core/security/metra_local_secure_store.dart` | Keep until migration compatibility is proven unnecessary and existing user data is safely migrated. |
| `flutter_map` | `^8.2.1` / 8.3.2 | Station directory map UI | Keep while map view is a required feature. |
| `latlong2` | `^0.9.1` / 0.9.1 | Coordinate types used directly with `flutter_map` | Keep as a direct dependency because application source imports it directly. |
| `flutter_lints` (dev) | `^5.0.0` / 5.0.0 | Static analysis rules | Keep; development-only and helps prevent regressions. |

## Safe minimization plan for the final hardening pass

1. Freeze feature work and record the baseline: `flutter pub get`, `flutter analyze`, all Flutter tests, and release builds for Android and iOS.
2. Generate a dependency graph with `flutter pub deps --style=compact`; identify unused direct dependencies and large transitive subtrees. Do not infer unused status from a lack of imports alone where a package is used by platform registration or generated code.
3. Keep the secure-storage implementation. Remove `shared_preferences` only if the legacy migration path is formally retired and a migration/upgrade test proves no user data is lost.
4. Keep `supabase_flutter` while the Supabase authentication/provider integration remains a supported deployment target. If local-only builds later gain a compile-time provider split, verify both local and Supabase configurations before considering package removal.
5. Keep `flutter_map` while map functionality is required. Replacing it with a custom painter is not automatically safer or smaller; it transfers map rendering, gestures, accessibility, and coordinate correctness into application code.
6. Keep `http` unless a tested alternative demonstrably reduces the complete dependency graph without weakening TLS validation, timeouts, cancellation, or error handling.
7. Remove only packages proven unused, then regenerate and commit `pubspec.lock`. Review license, maintenance status, known vulnerabilities, platform support, and transitive package changes.
8. Require clean CI and functional regression tests after every dependency change. Never remove security, storage, networking, map, or Supabase functionality just to meet an arbitrary package count.

## Current conclusion

There are **no evidence-backed safe removals** among the declared direct dependencies at this point. The correct final step is a measured dependency-graph reduction after the app is functionally frozen, not premature deletion that could break authentication, secure storage, station maps, legacy-data migration, or the local/Supabase deployment options.

This audit does not claim that the full transitive dependency graph has been security-scanned. A lockfile review, vulnerability/license review, and clean platform builds remain required for final release sign-off.
