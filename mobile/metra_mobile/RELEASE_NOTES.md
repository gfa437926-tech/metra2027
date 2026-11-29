# METRA 2027 Mobile — Release Candidate

**Branch:** `fix/flutter-quality-gates-2026-11-23`  
**Version:** `0.2.1+3`  
**Tip SHA (document at publish):** verify with `git rev-parse HEAD`  
**Status:** Buildable operational candidate — **not** full government production without blockers below

## What is ready to build and exercise

- Authentication (Supabase session, secure storage, fail-closed)
- Access context (operational screens require resolved context + `accountState == active`)
- Station directory (search, type filter, «محطاتي», map/list, API error detail)
- Observations: hourly / daily / phenomenon — drafts, validation, submit via API
- Review queue: approve / return_for_correction; local search/filter; result count
- Station administration, authorities review queues (server-backed)
- Account hub, local notifications centre, settings
- 7 local-only catalogue forms + on-device records (export/archive/edit) — **explicitly not server**
- Observation workspace banner when `observation.create` is missing
- Form UX: autovalidate after first submit attempt; integer keypad without decimals

## Build

```bash
cd mobile/metra_mobile
flutter pub get
flutter analyze
flutter test
flutter build apk \
  --dart-define=METRA_API_BASE_URL=https://YOUR_API_ORIGIN \
  --dart-define=METRA_SUPABASE_URL=https://YOUR_PROJECT.supabase.co \
  --dart-define=METRA_SUPABASE_PUBLISHABLE_KEY=YOUR_PUBLISHABLE_KEY
```

## Configuration

- `METRA_API_BASE_URL` = HTTPS API **origin only** (no `/api/v1` suffix)
- Publishable Supabase key only — never service-role in the binary
- Confirm `GET /api/v1/health` and `GET /api/v1/ready` before distribution

## Blocked for production / NITC go-live

1. **accountState** still `unknown` from server → mobile fail-closed on ops until approved source exists  
2. Seven catalogue forms: no approved server write contract  
3. Hosting / IdP / TLS / sizing decisions with NITC  
4. Product decision on HTTP `observation.create` vs domain `observation.submit`

## Explicitly not claimed

- Live weather / CLIMATOL / AI archive / production national reports  
- Full GIS national heatmaps  
- CI green without verification on the final SHA  
- Flutter/dotnet tests run in the agent environment (run on your machine)

## Recent mobile hardening (2026-11-29)

- Restored stations + local catalog after a bad placeholder push  
- Review filter empty states and honesty copy  
- Submit-permission banner in observation workspace  
