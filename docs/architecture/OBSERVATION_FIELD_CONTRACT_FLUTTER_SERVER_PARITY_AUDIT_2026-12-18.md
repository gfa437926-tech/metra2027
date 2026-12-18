# METRA Observation Field Contract — Flutter/Server Parity Audit — 2026-12-18

## Scope

Static comparison of canonical Flutter hourly/daily/phenomenon submission screens and client-side field contracts with the canonical .NET `ObservationFieldContract`, hourly/daily validators, and existing contract tests. No source, SQL, data, permissions, phone database, CI, or deployment was changed or executed.

## Results

### Hourly observation

The Flutter and server contracts align on the inspected rules:
- the UTC observation hour is required and bounded to 00–23;
- the same twelve always-required fields are used;
- precipitation amount is required at 00, 06, 12, and 18 UTC;
- pressure slope, pressure shape, and past weather are required at synoptic hours 00, 03, 06, 09, 12, 15, 18, and 21 UTC;
- the inspected field keys, fixed-width string formats, numeric ranges, and dry/wet temperature relationship match.

The Flutter form submits the canonical envelope `{ values, remarks? }`, preserves meteorological codes as strings, validates before sending, and requires a persisted receipt ID before reporting success.

### Daily observation

The Flutter and server contracts align on the inspected rules:
- supported report types are `24h`, `06utc`, and `18utc`;
- required field counts are 13, 3, and 3 respectively;
- the 24-hour report requires temperature, precipitation, evaporation, sunshine, gust, and humidity fields;
- snow thickness remains optional pending station observing-program policy;
- `#` is accepted as the missing-value marker;
- `precipitationTrace` accepts T/t;
- the responsibility agreement is mandatory on the server and included by the Flutter client;
- temperature and humidity cross-field constraints are implemented on both sides.

The Flutter daily screen builds the values object from the selected report type's required fields and optional precipitation trace, then sends `reportType`, `responsibilityAgreement`, and `values`.

### Phenomenon capture

The Flutter screen calls the server validation route first and submits only after the server reports valid. It then submits a phenomenon observation envelope with a server receipt requirement. The generic `ObservationFieldContract` currently validates the envelope shape/string value types, but does not apply a dedicated phenomenon-specific rule set there; phenomenon rules reside in the separate validation endpoint. This should remain explicit and should not be mistaken for a fully shared phenomenon field contract.

## Important limitations

- This is source parity inspection, not execution of Flutter or .NET validators.
- Existing server unit tests cover representative daily/hourly contract cases, but do not by themselves prove every Flutter field widget and serialized payload at runtime.
- No cross-language generated contract or shared machine-readable schema was found in the reviewed paths; the client mirror can drift unless parity tests are expanded.
- The local PostgreSQL reference observation service still lacks returned queue/resubmit and transactional self-review protection, as documented in the separate local workflow audit. Field parity does not make the local observation workflow complete.

## Required verification

1. Add table-driven contract fixtures consumed by both Dart and .NET tests for every hourly and daily field, boundary, conditional hour, marker, and cross-field rule.
2. Add widget/API-client tests that inspect the exact serialized envelopes for hourly, daily, and phenomenon submissions.
3. Add a dedicated phenomenon contract shared by validation and persistence, including accepted types, dates, UTC intervals, duration, and notes.
4. Keep server validation authoritative and preserve `ObservationFieldContract.ValidateSubmission` on every persistence path, including local PostgreSQL.
5. Run Flutter analyze/tests and .NET tests in CI after implementation; no test pass is claimed here.

## Status

- Hourly Flutter/server rule parity: statically confirmed for inspected rules.
- Daily Flutter/server rule parity: statically confirmed for inspected rules.
- Phenomenon: separate server validation path; dedicated persistence field rules not present in generic contract.
- Runtime/widget/E2E tests: not run by this audit.
- Runtime/API/Flutter source changes: none.
- SQL/permissions/phone database: unchanged.
- CI/APK/release: not claimed.
- Merge/cherry-pick: none.
