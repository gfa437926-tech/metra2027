# PostgreSQL validation gap register

**Branch:** `feature/local-postgresql-development`  
**Purpose:** distinguish existing automated checks from the runtime evidence required before METRA can be operated on PostgreSQL.

## Existing validation in the repository

### 1. SQL contract shell checks

The scripts under `database/tests/verify_*.sh` are source-contract checks. They assert that selected SQL and API source files contain expected clauses, names, grants, and route bindings. The observation lifecycle guard checks the submit idempotency key, conditional `observation.submit` permission, row-locked review, RLS/privilege boundaries, and audit immutability clauses. These are useful regression guards, but they do not connect to a database, parse or execute the SQL, apply migrations, create concurrent transactions, or prove PostgreSQL runtime semantics.

### 2. .NET API tests

`backend/Metra.Api.Tests` contains domain, request-guard, endpoint, authorization, and Supabase-service tests. The observation queue adapter now has focused tests for station-scoped submitted-only reads, request headers, malformed response shapes, upstream failures/timeouts, and caller cancellation. The current service-specific tests target Supabase implementations. They do not establish PostgreSQL repository parity or PostgreSQL transaction behavior.

### 3. Backend CI

`.github/workflows/backend-ci.yml` currently runs static SQL contract scripts, .NET restore/build/tests, and a Docker image build. It does not start PostgreSQL, apply a clean schema bootstrap, or run integration tests against PostgreSQL.

## Required PostgreSQL test layers

| Layer | Required evidence | Release gate |
|---|---|---|
| SQL syntax and bootstrap | Apply every migration to a fresh disposable PostgreSQL instance in the documented order; fail on any missing dependency | Mandatory |
| Upgrade path | Apply migrations from the supported previous schema version to current; verify repeatability and rollback strategy | Mandatory |
| Role boundary | Connect as API runtime role and prove it cannot perform privileged DDL, bypass intended authorization, or mutate append-only audit rows directly | Mandatory |
| Identity binding | Verify the authenticated token subject is the only identity used by API operations; reject caller-supplied identity substitution | Mandatory |
| Account/station isolation | Cross-account, cross-station, cross-authority and inactive-account reads/writes are denied | Mandatory |
| Observation lifecycle | Draft creation, submit, retry with same idempotency key, conflicting key reuse, return, resubmit, approve, and invalid transitions | Mandatory |
| Concurrency | Two reviewers deciding the same row; simultaneous duplicate submits; membership/assignment/grant revocation racing with submit/review | Mandatory |
| Audit integrity | State transition and audit insert commit or roll back together; runtime role cannot update/delete/truncate audit events | Mandatory |
| Availability | Connection timeout, pool exhaustion, database restart, transient network error, and readiness/liveness behavior | Mandatory |
| Recovery | Backup restore rehearsal and post-restore integrity/authorization smoke tests | Mandatory |

## Minimum concurrency scenarios

1. Two requests submit the same idempotency key at the same station and user. Exactly one logical observation is created; the other request returns the documented replay result or a deterministic conflict.
2. The same idempotency key is reused with a different payload. The API must not silently overwrite the original observation.
3. Two reviewers attempt opposite decisions on the same submitted observation. Only one state transition may commit; the other must receive a deterministic conflict.
4. A station assignment is revoked while an observation submission is in progress. The database transaction/authorization strategy must produce a documented, consistent outcome; no stale authorization may be assumed by the API.
5. An authority membership or permission grant is revoked while an approval is in progress. The resulting state and audit events must remain atomic and serializable according to the approved policy.
6. A user changes the active account or station in the Flutter UI while a request is pending. The client must not relabel the old request as belonging to the new scope; the server must validate the original token subject and route station, and stale UI results must not mutate the new workspace.

## Required test infrastructure design

- Use an isolated disposable PostgreSQL instance in CI. Do not connect CI to any existing Supabase, legacy, local developer, or NITC database.
- Provision test roles and schema from reviewed SQL fixtures. Never use production service credentials.
- Apply migrations with fail-fast behavior and record the exact PostgreSQL major/minor version.
- Use separate database connections and explicit barriers for race tests; sequential unit tests are not concurrency tests.
- Assert both resulting rows and audit rows after each transaction, including rollback cases.
- Ensure test cleanup is scoped to the disposable database only.
- Keep Supabase JWT validation tests separate from PostgreSQL persistence tests until an identity-provider change is approved.

## Latest CI evidence (2026-12-04)

The following results are tied to feature-branch commit `f0b6a99a580b0714b2d17e3f48301d5b5b27975b` and are CI evidence only; they do not establish PostgreSQL runtime parity:

- Backend workflow run [47377965166](https://github.com/gfa437926-tech/metra2027/actions/runs/47377965166): successful; 373 .NET tests passed with zero failures, static SQL contract checks passed, and the production container image build passed.
- Client workflow run [47377965156](https://github.com/gfa437926-tech/metra2027/actions/runs/47377965156): Angular build and Flutter analyze completed successfully. Flutter tests and unsigned iOS validation were still reported as in progress at the time this register was updated; no pass is claimed for those steps.

A successful source-level CI run does not substitute for PostgreSQL bootstrap, repository/provider integration, real transaction/concurrency tests, or a Windows PostgreSQL smoke test.

## Current status

- Static SQL contract checks: present and run in backend CI, including the observation lifecycle source-contract guard.
- .NET unit/API tests: present and run in backend CI.
- PostgreSQL migration execution in CI: not implemented.
- PostgreSQL repository/provider: not implemented.
- PostgreSQL integration and concurrency tests: not implemented.
- Windows native PostgreSQL smoke test: not executed.
- NITC staging/production validation: not available.

No database was modified while preparing this register. It intentionally defines test requirements rather than claiming they have passed.


## Exact-head Client CI update (2026-12-04)

For feature-branch head `701acf78e3a6c312f0a7eede5ea25eba934700f3`, Client CI run [47392624471](https://github.com/gfa437926-tech/metra2027/actions/runs/47392624471) reports:

- .NET API build and tests: passed.
- Angular build: passed.
- Flutter analyze: passed in both Flutter jobs.
- Flutter test suites: still in progress at the time of this update.
- Flutter web release build, Android runner generation and unsigned APK build: pending.
- iOS runner generation and unsigned iOS build: pending.

The workflow run remains in progress. These results do not establish a complete client release build or PostgreSQL runtime readiness.


## Exact-head validation update (2026-12-04)

Feature-branch head `70d019c3cc062243c74c811c673f12a2be37b020` has the following observed CI evidence:

- Backend workflow [47394288718](https://github.com/gfa437926-tech/metra2027/actions/runs/47394288718): completed successfully. This includes the new `verify_local_postgresql_setup_contract.sh` source check, all existing SQL source-contract checks, .NET API build/tests, and the production container image build.
- Client workflow [47394288710](https://github.com/gfa437926-tech/metra2027/actions/runs/47394288710): still in progress at this update. Angular build and .NET API build/tests passed; Flutter analyze passed in both Flutter jobs; Flutter test suites were still running. No Flutter test, web, APK, or unsigned iOS build pass is claimed here.

The local PostgreSQL source-contract check verifies that the provisioning script refuses a non-loopback host, wrong port, wrong maintenance database, or non-superuser execution, and that the verification script checks database/user identity, loopback connection, least-privilege role flags, and database ownership. It does **not** execute SQL against a live PostgreSQL server. PostgreSQL schema/bootstrap, provider implementation, integration/concurrency tests, and Windows runtime smoke testing remain release blockers.
