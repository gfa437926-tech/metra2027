# PostgreSQL deployment readiness: Windows development to NITC

## Purpose

Use native PostgreSQL on Windows for development now, then deploy the same METRA
application against a PostgreSQL service operated by NITC when hosting is
available. The database endpoint and credentials are environment configuration;
they must not be embedded in Flutter, committed to Git, or used to select a
different authorization policy.

This document is a deployment target and readiness checklist. It does not claim
that the current API already supports PostgreSQL or that an NITC environment
has been provisioned.

## Target topology

- Flutter clients communicate only with the HTTPS METRA ASP.NET API.
- The API is the only application component permitted to connect to PostgreSQL.
- Local development uses a loopback-only PostgreSQL instance on Windows.
- Production uses the PostgreSQL endpoint and network controls supplied by NITC.
- Separate databases, credentials, and secrets are required for development,
  test, staging, and production.
- Production PostgreSQL must not be exposed directly to mobile or browser
  clients.

## Required implementation before switching providers

The current API registers Supabase-specific services and validates Supabase
Auth JWTs. A PostgreSQL connection string alone cannot switch the API provider.
Before enabling PostgreSQL, implement and test:

1. Repository/service interfaces for every operational feature currently
   backed by Supabase, including station access, submissions, decisions,
   queues, registration, assignments, audit, and access context.
2. A complete, reviewed PostgreSQL schema baseline and ordered migrations.
3. An explicit identity model. If Supabase Auth is retained, verify its JWTs
   and map immutable subjects to local users. If replaced, design a complete
   identity lifecycle (credential storage, sessions/tokens, recovery, MFA,
   revocation, and audit). Never trust a user ID supplied by a client.
4. Transactional parity for account/station authorization, idempotent
   submissions, review row locking, audit writes, and permission revocation.
5. Provider selection that fails closed when configuration is missing or
   incomplete. Do not silently fall back between providers.
6. Integration and security tests against real PostgreSQL, not mocks alone.

Do not create a partial or synthetic `auth.users` table as a shortcut.

## Configuration contract (target)

Use ASP.NET Core configuration/environment variables. The eventual PostgreSQL
provider should accept a server-only connection string such as
`ConnectionStrings__Metra`. The actual key name must be implemented and
documented in the code before operators use it.

- Development: local loopback endpoint, local database, least-privilege role.
- Test: disposable PostgreSQL database created by CI or test infrastructure.
- Staging: isolated NITC-provided database and credentials.
- Production: NITC-provided database, private network path, TLS policy, and
  dedicated least-privilege application role.

Do not place credentials in `appsettings.json`, source control, Flutter
configuration, build artifacts, issue comments, or logs. Use the hosting
platform's secret store/environment injection. Rotate credentials using a
documented operational procedure.

## NITC information required before production deployment

Obtain and record these values from the hosting authority; do not guess them:

- PostgreSQL supported major version and maintenance/upgrade policy.
- Hostname, port, database name, private network/VPN route, and firewall rules.
- TLS requirements and trusted CA certificate delivery.
- Backup frequency, retention, encryption, off-site copy, and restore objectives.
- High availability/failover behavior and maintenance windows.
- Storage, CPU, RAM, connection limits, and expected workload limits.
- Monitoring/logging access, incident escalation, and recovery responsibilities.
- Data residency, retention, and access-control requirements.

## Release gates

A production release is blocked until all gates pass:

- Approved schema baseline and reversible migration/rollback plan.
- Successful clean bootstrap on a disposable PostgreSQL instance.
- Backend unit, contract, integration, concurrency, and security suites pass.
- Cross-account and cross-station access attempts are denied.
- Duplicate submit/retry and review-race tests prove atomic/idempotent behavior.
- Audit records cannot be modified or deleted by the application role.
- Backup restoration is demonstrated and measured.
- API health and readiness checks validate real dependencies without exposing
  secrets; readiness must fail when the selected provider is unavailable.
- Flutter and Angular clients complete end-to-end flows against the deployed API.
- HTTPS, CORS allowlist, rate limits, secret handling, and monitoring are checked.
- A staged deployment and rollback rehearsal is completed.

## Current verified status

- Native Windows PostgreSQL setup instructions and an isolated local database
  provisioning/verification script exist on the feature branch.
- The local database is empty; no METRA application schema has been installed.
- The current ASP.NET API still uses Supabase-specific data services and
  Supabase Auth JWT validation.
- No PostgreSQL provider implementation, schema migration, data migration, or
  NITC deployment has been performed.
- The local PostgreSQL documentation CI run passed, but that is not a runtime
  test against an installed Windows PostgreSQL server.

The branch remains a draft pull request and must not be merged without review
and explicit approval.
