# METRA 2027 Mobile — Release Candidate

**Branch:** `fix/flutter-quality-gates-2026-11-23`  
**Version:** 0.2.0+2  
**Status:** Contract-bound operational candidate (ready to build)

## Ready for operation

- Authentication (Supabase session, secure storage, fail-closed)
- Access context (`accountState == active` required for operational screens)
- Station directory (search, type filter, mineOnly, map/list)
- Observations: hourly / daily / phenomenon — drafts, validation, idempotent submit
- Review queue: approve / return_for_correction
- Station administration: users, registration, assignments, audit
- **Authorities access review** (catalogue, membership & permission-grant queues, decide)
- Account hub, password change, local notifications, settings
- 7 local-only catalogue forms with explicit pending-contract UX
- Placeholder workspaces show unavailable state (no fake success)

## Build commands

```bash
cd mobile/metra_mobile
flutter create --platforms=android,ios .   # only if platform folders missing
flutter pub get
flutter analyze
flutter test
flutter build apk \\
  --dart-define=METRA_API_BASE_URL=https://YOUR_API_ORIGIN \\
  --dart-define=METRA_SUPABASE_URL=https://YOUR_PROJECT.supabase.co \\
  --dart-define=METRA_SUPABASE_PUBLISHABLE_KEY=YOUR_PUBLISHABLE_KEY
```

Or App Bundle / iOS:

```bash
flutter build appbundle \\
  --dart-define=METRA_API_BASE_URL=https://YOUR_API_ORIGIN \\
  --dart-define=METRA_SUPABASE_URL=https://YOUR_PROJECT.supabase.co \\
  --dart-define=METRA_SUPABASE_PUBLISHABLE_KEY=YOUR_PUBLISHABLE_KEY
```

## Configuration rules (see also DEPLOYMENT.md)

- `METRA_API_BASE_URL` = HTTPS API **origin only** (no `/api/v1` suffix)
- Only the Supabase **publishable** key belongs in the binary
- Never embed service-role / secret keys
- Confirm `GET /api/v1/health` and `GET /api/v1/ready` before distributing

## Explicitly out of scope until contracts exist

- Server submit for the 7 local catalogue forms
- Live weather feeds, CLIMATOL, records AI/OCR, production reports
- Any DB / RLS / RPC / migration changes

## Security

- Fail-closed permissions everywhere
- No invented API endpoints
- Token supplied at request time only
