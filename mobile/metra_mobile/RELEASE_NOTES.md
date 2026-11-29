# METRA 2027 Mobile — Release readiness (quality-gates branch)

**Branch:** `fix/flutter-quality-gates-2026-11-23`  
**Version:** 0.2.0+2

## What is ready for operation (contract-bound)

- Authentication via Supabase (secure storage, session restore, fail-closed)
- Server-authoritative access context with `accountState == active` required for operational destinations
- Station directory (search, type filter, mineOnly, map/list)
- Observation workspace: hourly / daily / phenomenon entry, local drafts, validation, idempotent submit
- Review queue: approve / return_for_correction
- Station administration: users, registration requests, assignments, audit
- **Authorities access review** (catalogue, membership & permission-grant queues, decide)
- Account hub, password change, local notification center, settings
- 7 local-only catalogue forms (agricultural, hourly climate, rainfall, soil, fault equipment/telecom/IT) with explicit pending-contract UX
- Placeholder workspaces show unavailable state (no fake success)

## Critical operator step before production APK

The authoritative full `metra_api_client.dart` (includes `getAccessContext`, `validateObservation`, `submitObservation`, registration helpers, and all authority methods) is maintained in the delivery artifacts / local patch.  
If the remote file size is significantly smaller than ~38 KB, replace it with the full source from artifacts before building:

```bash
# from a credentialed clone of this branch
cp /path/to/artifacts/metra_api_client.dart \
   mobile/metra_mobile/lib/core/api/metra_api_client.dart
git add mobile/metra_mobile/lib/core/api/metra_api_client.dart
git commit -m "feat(mobile): full metra_api_client for production readiness"
git push
```

Then:

```bash
cd mobile/metra_mobile
flutter create --platforms=android,ios .   # only if android/ios folders missing
flutter pub get
flutter analyze
flutter test
flutter build apk \\
  --dart-define=METRA_API_BASE_URL=https://YOUR_API_ORIGIN \\
  --dart-define=METRA_SUPABASE_URL=https://YOUR_PROJECT.supabase.co \\
  --dart-define=METRA_SUPABASE_PUBLISHABLE_KEY=YOUR_PUBLISHABLE_KEY
```

See `DEPLOYMENT.md` for runtime configuration rules (HTTPS only, no service-role key).

## Explicitly out of scope until approved contracts exist
- Server submit for the 7 local catalogue forms
- Live weather feeds, CLIMATOL engine, records AI/OCR, production report generation
- Any database / RLS / RPC / migration changes

## Security posture
- Fail-closed permissions (unknown / inactive account never unlocks operational screens)
- No invented API endpoints
- Token provided at request time; never embedded service-role secrets
