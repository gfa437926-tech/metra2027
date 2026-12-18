# METRA Local Registration, Station Assignment, and Authority Access Audit — 2026-12-18

## Scope

Static cross-layer review of the local PostgreSQL reference branch `migration/remove-supabase-postgresql` and canonical Flutter branch `integration/flutter-local-postgresql-2026-12-16`. Reviewed local registration submission/review services, station assignment and authority-access services/endpoints, local workflow SQL and transactional smoke script, backend CI workflow definition, and the canonical Flutter registration/review/audit/assignment/authority-access screens.

No runtime source, SQL, database, user, permission mapping, CI workflow, or deployment was modified or executed by this audit.

## Executive result

The reference branch contains substantial PostgreSQL workflow implementations for two-stage registration review, station assignments, and authority membership/permission-grant lifecycle. The canonical Flutter branch contains corresponding operational screens and API calls. However, the workflows are **not yet proven end-to-end on the canonical standalone local-auth stack**.

A critical identity/registration contract mismatch was found:

- Local login requires an existing enabled credential **and** `metra_account_states.account_state = 'active'`; a missing or pending state is rejected.
- Registration submission requires an already authenticated subject, and its local service creates the applicant's account state as `pending` only after receiving that authenticated request.
- The registration UI expects identity creation before submitting the request, but the canonical local auth service exposes sign-in/refresh/sign-out only; no local sign-up/create-identity endpoint or sign-up method was found. The unauthenticated canonical auth gate displays the login screen rather than the registration screen.
- Consequently, the reviewed local code does not provide a complete path for a new applicant to create a local identity, authenticate as a pending applicant, and submit the registration request. This is a release blocker until the identity lifecycle contract is implemented and tested. Do not solve it by allowing all pending accounts to use the operational API or by granting them permissions.

## Registration workflow

### API and SQL behavior found

- The local registration submission service reads requestable roles from the local role catalogue and reads only the authenticated user's registration status.
- Submission uses the API JWT subject as the user ID; the request body cannot select another user's identity.
- The service validates the station is approved, active, non-demo, and belongs to an active authority/country; the role must be active and requestable.
- It uses an idempotency key: an exact replay returns the original request, while reusing the key with a different payload is a conflict.
- A new request creates a profile, a `pending` account state, and a `pending_station_approval` registration request in one transaction.
- The local registration decision SQL locks the request row, validates expected stage and station scope, denies self-review, requires an active reviewer, validates approved membership + station assignment + an effective individual permission grant for the station stage, and validates the separate system-stage permission.
- The second review stage requires a different reviewer from the first stage. Final approval changes the applicant account to active and creates the approved authority membership and station assignment; rejection changes the pending account to rejected.
- API endpoints add station permission / owner-authority permission gates before invoking the local service. SQL independently rechecks the authority, station, account, role mapping, individual grant, and workflow state.

### Test coverage found

- `database/local/006_registration_review_smoke.sql` is a transactional SQL smoke test that creates fixtures and rolls them back. It exercises the two review stages, a same-reviewer second-stage denial, final account activation, and related membership/assignment behavior.
- The backend CI workflow definition applies the local baseline and this smoke script in a disposable PostgreSQL 17 service, and runs SQL contract-verification scripts for registration submission/review.
- The .NET `LocalPostgresRegistrationServicesTests` file only verifies fail-closed behavior when a local connection is not configured. It does not exercise the real HTTP endpoints or local Npgsql submission/review services against PostgreSQL.
- No claim is made here that CI was run or passed for the current branch head.

## Station assignment workflow

### API behavior found

- The endpoint supports listing assignable roles, requesting an assignment, deciding a pending assignment, and revoking an assignment.
- The request guard rejects empty/self targets, limits assignable roles to `observer` and `station_auditor`, requires a bounded reason, and validates the validity interval.
- Decision and revocation requests have separate input guards; rejection and revocation require reasons.
- Routes require the station-scoped `users.station.manage` permission. The local service delegates mutations to explicit SQL functions for request, decision, and revocation and maps database authorization/validation/conflict errors to API outcomes.
- The local SQL workflow and contract script are present, but the reviewed .NET test file checks only unconfigured-database behavior and does not prove the mutation path against PostgreSQL.

## Authority membership and permission-grant lifecycle

### API and local service behavior found

- API routes cover requesting, deciding, and revoking authority memberships; requesting, deciding, and revoking authority permission grants; reading pending/active queues; and reading the authority access audit.
- The API derives the actor from the authenticated JWT subject. Clients do not choose the reviewer/actor identity.
- The local Npgsql service dispatches a fixed allow-list of SQL function names; unknown function names are rejected without executing SQL.
- The local SQL functions are documented as SECURITY DEFINER, permission-scoped and audited. The access-context service returns only active, approved, time-valid authority/station scopes and individual grants.
- The authority service tests reviewed only cover unconfigured database and rejection of unknown operation names. No PostgreSQL-backed HTTP integration test suite for the membership/grant request-review-revoke lifecycle was found.

## Canonical Flutter screens

The canonical Flutter tree includes:
- registration submission and status in `features/auth/registration_screen.dart`;
- station/system registration review and registration audit screens under `features/admin/`;
- station assignment request/decision/revocation screen;
- authority membership and permission-grant queue/actions screen.

The screens call methods on `MetraApiClient`; they are not merely static mock screens. But their presence does not prove that the canonical API currently registers the local PostgreSQL implementations or that the new-user path works. The canonical app's local auth composition still has no sign-up path, and the local API readiness gate remains closed on the reference branch.

## Required fixes before local standalone readiness

1. Approve a secure local identity provisioning model, including first-admin bootstrap and how a pending applicant proves control of their email address.
2. Define a narrowly scoped pending-applicant authentication capability that permits only registration-status/submission endpoints. Do not grant operational workspace permissions or treat a pending account as active.
3. Add the local account-creation/email-verification API contract and wire the canonical Flutter registration flow to it. Ensure the local login policy and registration state machine agree.
4. Add real PostgreSQL-backed HTTP tests for identity creation -> pending registration submission -> station review -> independent system review -> account activation -> access-context visibility.
5. Add PostgreSQL-backed tests for assignment request/decision/revoke, authority membership request/decision/revoke, permission grant request/decision/revoke, expiry, wrong-station/authority scope, self-approval, duplicate/conflict, concurrency, and audit atomicity.
6. Test the actual restricted API runtime role, not only CI's superuser connection. The CI baseline currently applies SQL as the PostgreSQL service superuser and the integration test connection also uses the superuser.
7. Port reviewed services additively into canonical `backend/Metra.Api`, preserving canonical endpoint contracts and unrelated routes; verify exact DI registration and readiness dependencies.
8. Wire and test the canonical Flutter screens against that API before producing the Android APK.

## Status

- Local registration/assignment/authority code: present on reference branch; not yet accepted as canonical end-to-end.
- Critical new-user local identity/registration mismatch: confirmed by static source inspection.
- Registration SQL smoke test: present in repository and included in CI workflow definition; not executed by this audit.
- .NET PostgreSQL integration coverage for assignment and authority lifecycle: not found in reviewed test files.
- Runtime/API source changes: none.
- SQL/schema/permission changes: none.
- Phone PostgreSQL changes: none.
- CI/APK/release: not claimed.
- Merge/cherry-pick: none.

## Canonical API dependency-injection confirmation

A direct inspection of the canonical `backend/Metra.Api/Program.cs` confirms that the canonical branch still registers the Supabase implementations for:
- `IStationAssignmentService` → `SupabaseStationAssignmentService`
- `IAuthorityAccessService` → `SupabaseAuthorityAccessService`
- `IRegistrationSubmissionService` → `SupabaseRegistrationSubmissionService`
- `IRegistrationReviewService` → `SupabaseRegistrationReviewService`

The local Npgsql implementations are registered in the separate migration/reference branch's `Program.cs`, not in canonical `Program.cs`. Therefore, the Flutter screens and local PostgreSQL reference services are not yet joined by canonical API dependency injection. This confirms the need for an additive, contract-preserving service-port into canonical API before any local PostgreSQL E2E claim. Do not replace canonical `Program.cs` wholesale; it contains additional endpoint and service registrations that must remain intact.
