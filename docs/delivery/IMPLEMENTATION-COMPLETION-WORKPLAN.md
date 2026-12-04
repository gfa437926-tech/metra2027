# METRA 2027 — Application Completion Workplan

**Purpose:** finish the product implementation before asking the project owner to install or connect any database. Local installation, Supabase credentials, and NITC hosting are deployment-stage activities, not prerequisites for completing UI, API contracts, domain logic, and database design artifacts.

**Status date:** 2026-12-04  
**Working branch:** `feature/local-postgresql-development`  
**Current base for this plan:** `83271144d4ff959cdf2873dc8878f7e8759bedae`

## 1. Delivery principle

The completion target is a deployable application package, not a locally running installation. Development must continue with unit tests, contract tests, deterministic fakes, static checks, and disposable CI infrastructure where available. A feature is not called complete merely because its screen exists or its project builds.

No production/legacy database is to be modified. No migration is to be applied to a real database during this preparation phase. The existing Supabase implementation remains the active provider until a separately tested replacement is ready. Provider changes must fail closed; no silent fallback is permitted.

## 2. Workstreams and acceptance criteria

### A. Flutter application

Complete and verify:
- authentication/session boundaries and account lifecycle screens;
- access context, station directory, station selection, and workspace navigation;
- hourly, daily, and phenomenon observation workflows, including drafts, validation, submit, retry, review, correction, and stale-context handling;
- station administration, registration review, assignments, authority access, and audit screens;
- all catalogue/form workspaces with explicit status: connected to an approved API, local-only by design, or blocked on a missing approved contract;
- notifications, settings, recovery, error/empty/loading/offline states;
- Arabic RTL, responsive layouts, accessibility semantics, and consistent navigation;
- no inert controls, fake success messages, fabricated records, or client-side authorization assumptions.

**Acceptance:** each user-visible workflow has a screen-level test, state-transition tests, API-client contract tests where connected, and documented limitations where a server contract is not approved.

### B. ASP.NET API and domain

Complete and verify:
- endpoint inventory and stable request/response/error contracts;
- server-side validation and authorization for every protected operation;
- account, station, authority, membership, role, and permission-grant scope checks;
- observation lifecycle, idempotency, concurrency, and audit atomicity;
- registration, station assignment, authority access, station directory, and review lifecycles;
- bounded dependency calls, cancellation propagation, rate limits, health/readiness separation, structured safe logging;
- API contract tests and negative security tests, including cross-account and cross-station attempts.

**Acceptance:** every Flutter-connected endpoint maps to one documented backend contract and tests; every advertised but unimplemented workflow is explicitly classified rather than represented as operational.

### C. Database logical model and provider readiness

Prepare design artifacts without touching any live database:
- canonical entity and relationship inventory;
- field/type/nullability/default/constraint/index definitions;
- foreign-key and delete/update behavior;
- transaction boundaries and concurrency invariants;
- authorization and audit ownership/immutability rules;
- migration dependency graph and clean-install ordering;
- seed/reference-data inventory, separated from user/operational data;
- provider capability matrix for PostgreSQL, Supabase, and any future provider;
- backup, restore, retention, and migration/rollback procedures.

The database model must be derived from approved application contracts and existing authoritative schema assets. Existing incremental migrations are not a clean-install baseline. Do not invent missing source tables or fabricate a Supabase `auth.users` equivalent.

**Acceptance:** a reviewed baseline specification and ordered migration set exist; clean bootstrap and upgrade tests pass on disposable PostgreSQL; provider parity tests pass before a provider can be selected for use.

### D. Provider boundary and identity

The current API uses Supabase Auth JWT validation and Supabase/PostgREST adapters. A PostgreSQL connection string alone does not make it provider-neutral.

Before implementing a new identity/persistence path, resolve:
1. whether Supabase Auth remains the identity provider while operational data is stored in PostgreSQL, or an independent identity provider is designed;
2. the canonical source of the complete foundational schema and seed data;
3. the exact supported PostgreSQL version/extensions in target environments.

Until those decisions are approved, continue safe work on contracts, inventories, tests, and provider-neutral domain boundaries. Do not create a fake `auth.users` table or accept client-supplied user IDs.

### E. Build, test, release, and documentation

Required evidence:
- Flutter analyze, unit/widget tests, web release build, Android release build, and unsigned iOS validation where the runner supports it;
- Angular build and .NET build/tests;
- API contract and security suites;
- PostgreSQL clean-bootstrap, upgrade, role-boundary, transaction, concurrency, and audit tests on disposable instances;
- reproducible build artifacts and deployment configuration templates without secrets;
- operator documentation for local, Supabase, and NITC deployment paths;
- explicit release checklist and known-limitations register.

## 3. Current evidence-based baseline

The following are known from the current feature branch and must be revalidated as work progresses:

| Area | Current evidence | Remaining completion work |
|---|---|---|
| Flutter core observation forms | Screens, API client, drafts, validation, submit/review tests exist | Full workflow and release-build verification; finish all gaps in coverage |
| Account/station switching | Stale-context and pending-submit protections tested | Continue race/security matrix across all workflows |
| Station/authority administration | UI and API surfaces exist | End-to-end contract coverage and lifecycle completeness |
| Seven catalogue forms | Local catalogue/draft UI exists | Approved server contracts and persistence remain separate work |
| Backend API | .NET endpoints and Supabase adapters exist | Complete API coverage, security review, provider boundary |
| Supabase | Current active implementation | Full live environment smoke test is a later deployment-stage gate |
| PostgreSQL local setup | Windows provisioning and verification scripts/docs exist | Empty database only; no METRA schema/provider yet |
| PostgreSQL schema | Incremental migration fragments and inventories exist | Canonical clean-install baseline and reviewed migration chain |
| CI | Backend and Angular passed on latest observed head; Flutter workflow still running at last check | Recheck exact-head workflow and complete platform build evidence |
| NITC | Deployment requirements documented | Environment, network, credentials, TLS, backup and restore supplied by NITC |

## 4. Execution order

1. Reconcile the product/workflow inventory against all Flutter screens, Angular modules, backend routes, and approved contracts.
2. Close frontend workflow gaps without inventing server behavior.
3. Close backend endpoint, domain-validation, authorization, and lifecycle gaps.
4. Freeze API contracts and add contract/security tests.
5. Produce the canonical logical database specification and dependency map.
6. Resolve identity and schema-source decisions before provider-specific implementation.
7. Implement provider adapters and ordered migrations behind an explicit fail-closed selection.
8. Prove parity and concurrency on disposable PostgreSQL; keep Supabase tests independent.
9. Produce release artifacts and deployment packages.
10. Only then begin user-led local/Supabase/NITC installation and live smoke testing.

## 5. Definition of done for the preparation phase

The preparation phase is complete only when:
- all approved product workflows are implemented end-to-end in the clients and API;
- no unexplained placeholder or fake-success behavior remains;
- all API contracts are documented and tested;
- the canonical database schema, relationships, constraints, indexes, seeds, and migrations are complete and reproducible;
- supported provider adapters are implemented and pass the same contract/security suite;
- build/test artifacts are reproducible and the exact commit has green required CI;
- deployment packages and operator instructions are ready without requiring credentials to be committed;
- remaining environment-only checks are explicitly listed for the later installation phase.

A CI success, a screen existing, or a database setup script alone does not satisfy this definition.

## 6. Explicit non-goals during preparation

- Do not connect to, migrate, reset, or modify the legacy database.
- Do not apply schema changes to a user's local or production database.
- Do not merge the draft pull request without explicit approval.
- Do not claim live PostgreSQL, Supabase, or NITC readiness before executing the relevant environment tests.
- Do not change existing API routes, permission semantics, identity provider, or data ownership policy without the required decision/approval.
