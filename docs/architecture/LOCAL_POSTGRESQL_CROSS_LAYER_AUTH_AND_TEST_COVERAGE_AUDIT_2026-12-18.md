# Local PostgreSQL cross-layer readiness and test-coverage audit — 2026-12-18

## Scope and method

Reviewed source files on:
- canonical branch: `integration/flutter-local-postgresql-2026-12-16`;
- local PostgreSQL reference branch: `migration/remove-supabase-postgresql`.

Reviewed Flutter local-auth client/session store/API client, local API authentication and
account-access-context endpoints, local API DI/readiness, PostgreSQL baseline scripts,
and backend CI workflow/tests.

This is a source-level review. No build, test, workflow, APK, SQL execution, database
write, merge, cherry-pick, or runtime deployment was performed in this review.

## 1. Flutter local-auth HTTP contract matches the local API response shape

Canonical Flutter `MetraLocalAuthService` calls:
- `POST /api/v1/auth/login` with `email` and `password`;
- `POST /api/v1/auth/refresh` with `refreshToken`;
- `POST /api/v1/auth/logout` with `refreshToken` and bearer access token.

It requires `access_token`, `refresh_token`, and `user_id` on login. The reference
branch's `LocalAuthenticationEndpoints` exposes the same paths and JSON names; its
login response includes all three fields and its refresh response rotates both tokens.
The access token carries `sub` and `sid`; server authorization uses the authenticated
`sub`, not a client-provided user identifier.

Flutter stores tokens through `MetraSecureSessionStore`; it does not connect directly
to PostgreSQL. The API's connection guard restricts the local trial to loopback and
database `metra_local`, keeping DB credentials on the server.

This confirms a static request/response contract match only. It does not prove the
canonical API branch has local auth wired or that the Android app has completed an
end-to-end login against the phone database.

## 2. Canonical API branch still uses Supabase auth; reference local-auth Program is not portable wholesale

Canonical `backend/Metra.Api/Program.cs` configures Supabase JWT authentication and
Supabase service implementations. Reference local Program configures METRA-local JWT,
local Npgsql services, and maps local login/access-context endpoints.

The reference Program is not a safe replacement: canonical additionally maps
resubmit, returned queue, maintenance, support, forecasting and manual archive
routes, and contains different middleware/configuration. Local auth/JWT configuration
must be ported as a reviewed, additive change while preserving all canonical mappings.

## 3. Reference local Program does not expose all canonical observation routes

Canonical Program maps:
- observation validation;
- submission;
- decision;
- resubmit;
- returned queue;
- submitted review queue.

Reference local Program maps only validation, submission, decision and submitted
review queue. It neither maps `MapObservationResubmitEndpoints` nor
`MapObservationReturnedQueueEndpoints`, and does not register
`IObservationResubmitService` or `IObservationReturnedQueueService`.

The reference readiness predicate checks only local submission, decision and submitted
queue among observation services. That does not represent complete canonical
observation workflow readiness. Keep readiness closed and extend its dependency
checks before considering the local observation workflow complete.

## 4. Decision adapter is not source-compatible with the canonical interface

Canonical `IObservationDecisionService` requires
`GetOwnershipAsync(stationId, observationId, cancellationToken)` returning the
station-scoped owner and status. The reference local adapter implements only
`DecideAsync`. It cannot be registered as the canonical implementation without
implementing the new interface contract.

Canonical decision endpoint applies `ObservationAuthorizationPolicy` using that
ownership result, including station-scope and separation-of-duties checks. The local
transaction also needs to enforce creator != reviewer under the locked observation
row; endpoint pre-check alone is not enough to protect against time-of-check/time-of-use
races or alternate write paths.

## 5. Correction to the earlier test-coverage statement

There ARE PostgreSQL integration tests on the reference branch:
- `LocalAuthenticationPostgresIntegrationTests.cs` exercises real HTTP login,
  refresh rotation/replay, logout, lockout and inactive-account denial.
- `AccountAccessContextPostgresIntegrationTests.cs` exercises the real HTTP
  access-context endpoint against PostgreSQL, including approved, pending and expired
  permission grants.

These are wired by `.github/workflows/backend-ci.yml`, which provisions a disposable
PostgreSQL 17 service, applies the local schema in that CI database, sets
`METRA_TEST_POSTGRES_CONNECTION`, builds the API, and runs the .NET test project.

However, observation coverage is materially weaker:
- `LocalPostgresObservationServicesTests.cs` checks unconfigured/invalid-input paths
  that return before opening a DB connection;
- observation feature tests cover request guards;
- no PostgreSQL-backed transaction tests were found for observation submission,
  decision, idempotency replay/conflict, queue isolation, audit atomicity, ownership,
  concurrent decisions, returned queue, or resubmission.

Therefore it is inaccurate to say the reference branch has no PostgreSQL integration
tests at all. The accurate finding is that it has authentication and access-context
PostgreSQL integration tests, but lacks equivalent observation persistence integration
coverage.

## 6. Permission mapping remains an intentional hard blocker

`database/local/004_seed_role_permissions.sql` seeds only mappings documented as
reviewed. It explicitly omits observation permission mappings because no approved
role-to-observation matrix was found in checked-in source. The authorization predicate
also requires a separate approved individual permission grant.

Do not infer a mapping from Flutter role labels, grant broad observation permissions,
or enable submission/review to make a demo pass. A source-approved METRA role matrix
and a separately governed grant lifecycle are prerequisites.

## 7. Local schema and CI boundaries

The reference README documents the intended local install order and restricts scripts
to `metra_local`. It explicitly states that first-administrator bootstrap and verified
password recovery are incomplete, so `LocalIdentityLifecycleReady = false` keeps
readiness closed.

The backend CI workflow uses a disposable PostgreSQL service and applies baseline SQL
as the CI PostgreSQL superuser. This is appropriate for schema setup but does not by
itself prove that the restricted runtime role has the required least-privilege grants.
A separate runtime-role integration check should verify the actual API role can perform
only its approved operations and cannot mutate append-only audit tables or administer
the database.

The Android phone's existing `metra_local` installation-test database was not touched.
No schema scripts from the repository were run on the phone.

## 8. Next implementation gates

1. Port local JWT/auth configuration and account-access-context service additively into
   canonical Program.cs without replacing unrelated endpoint maps or middleware.
2. Complete first-admin bootstrap and verified password recovery with explicit,
   audited and fail-closed workflows before readiness can open.
3. Define the authoritative role-to-observation permission matrix and approval path for
   individual grants; do not invent permissions.
4. Adapt Npgsql observation decision service to the canonical ownership interface and
   transactionally enforce station scope, owner separation and status.
5. Implement local returned queue and resubmit services, register/map them, and include
   them in readiness.
6. Add disposable-PostgreSQL observation integration tests and restricted-runtime-role
   permission tests; run them in backend CI.
7. Only then port reviewed runtime files to the canonical branch and run full backend
   and Flutter checks. APK delivery follows successful CI/build evidence.

## 9. Change and verification status

This audit changes documentation only. It does not claim a successful build, test run,
CI result, live DB connection, end-to-end flow, or APK.
