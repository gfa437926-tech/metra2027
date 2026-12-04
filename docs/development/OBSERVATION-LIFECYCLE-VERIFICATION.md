# Observation draft and submission lifecycle verification

**Reviewed source branch:** `fix/flutter-quality-gates-2026-11-23`  
**Documentation branch:** `feature/local-postgresql-development`  
**Scope:** source/test review only. No application code or database was changed by this review.

## Current client-side lifecycle

The hourly, daily, and phenomenon observation screens share `ObservationSubmitFlow` and use the same context guards:

1. Capture the station ID, active account key, and form generation before starting the asynchronous operation.
2. Save the form values as an account-scoped draft before network activity.
3. Flush the draft to protected local storage; stop if persistence is unhealthy.
4. Acquire one access token and pass that same token to both validation and submission.
5. Validate server-side, then re-check that the account, station, widget lifecycle, and form generation are still current.
6. Create or reuse a durable idempotency identity scoped to account + canonical payload fingerprint + form/station metadata.
7. Submit using the captured station and token.
8. If the context changed while the request was pending, preserve the original draft and retry identity; do not mutate the newly selected workspace.
9. After server acceptance, durably clear only the exact draft payload that was submitted.
10. Retire the retry identity only after draft deletion is durable. If identity retirement fails, restore/retain the draft and identity so the accepted request is not accidentally resubmitted with a new key.

The screen widgets increment a form generation when the station or account changes. Late responses are ignored by the old widget generation and cannot clear the new workspace's draft.

## Source evidence reviewed

- `mobile/metra_mobile/lib/core/observations/observation_submit_flow.dart`
- `mobile/metra_mobile/lib/core/observations/observation_submission_identity_store.dart`
- `mobile/metra_mobile/lib/core/drafts/observation_draft_store.dart`
- `mobile/metra_mobile/lib/features/observations/hourly_observation_screen.dart`
- `mobile/metra_mobile/lib/features/observations/daily_observation_screen.dart`
- `mobile/metra_mobile/lib/features/observations/phenomenon_observation_screen.dart`

## Existing regression tests reviewed

`mobile/metra_mobile/test/observation_submit_flow_test.dart` includes explicit cases for:

- account switch during validation: abort before submission;
- account switch during submit: preserve both account drafts and original retry identity, and verify the original account's bearer token was used;
- station context change during validation: abort before submission;
- station context switch during pending submit: preserve retry identity and draft;
- retry identity reuse after a transport timeout;
- canonical payload ordering;
- distinct retry identities across accounts, stations, and form types;
- durable draft deletion failure and identity-retirement failure;
- retaining drafts on validation/auth/network failures.

`mobile/metra_mobile/test/observation_submission_identity_concurrency_test.dart` also exercises concurrent identity creation, cross-account isolation, corrupt secure snapshots, failed writes, and serialization across store instances.

`mobile/metra_mobile/test/observation_draft_account_isolation_test.dart` exercises account-scoped visibility, cleanup isolation, legacy unassigned-draft claiming, and persistence across store recreation.

## Findings and remaining verification

The inspected client implementation has explicit protections for the requested account/station-switch-during-pending-submit scenarios. The tests are source-level Flutter tests using mock HTTP and mock secure storage; they do not prove server-side concurrency or PostgreSQL behavior.

Remaining release evidence:

1. Run the Flutter suite on the exact release candidate commit and archive its result.
2. Run the backend tests for server authorization and atomic submission/review behavior.
3. Run real database integration tests against the chosen PostgreSQL schema/provider.
4. Verify that server authorization re-evaluates account/station membership and grants at the transaction boundary, including revocation races.
5. Exercise end-to-end account switching on physical/emulated devices with real token refresh/logout/login transitions.

## Status

- Client lifecycle source review: completed for the listed screens and shared flow.
- Relevant client regression tests: present in the reviewed source tree.
- Exact-current-commit Flutter CI result: not asserted by this document.
- Server/PostgreSQL race tests: still required.
- No claim of complete application or deployment readiness is made.


## Latest widget-level pending-submit regression coverage (2026-12-04)

The current feature branch adds screen-level duplicate-submit guards to all three observation forms while their connected submit request is pending:

- Hourly form: the submit control is disabled and a repeated tap does not create a second HTTP submission (`6ffe0fa683042abfdcb3538c248e9fc421676661`).
- Daily form: the same disabled-control and single-request assertions were added (`d5ac7f7df14b70008e19bab6b4fe15d7de3b849a`).
- Phenomenon form: the same assertions were added (`701acf78e3a6c312f0a7eede5ea25eba934700f3`).

The exact-head Client CI run [47392624471](https://github.com/gfa437926-tech/metra2027/actions/runs/47392624471) confirms `flutter analyze` passed for both the Android/web and iOS jobs; Flutter tests were still running at the time of this update. No Flutter test, web/APK build, or unsigned iOS build pass is claimed here.
