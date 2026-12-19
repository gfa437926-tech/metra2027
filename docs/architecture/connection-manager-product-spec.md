# METRA Connection Manager — Standalone Control-Plane Specification

## Purpose

METRA Connection Manager is a separately deployed administration/control-plane program. It manages where the METRA API obtains its database connection and which approved API environment a METRA client should use. It is not a second database client and it never gives mobile devices PostgreSQL credentials.

The Connection Manager is separate from the METRA operational application in deployment, release lifecycle, and administrative permissions. It can be upgraded without rebuilding or reinstalling METRA.

## Components and trust boundaries

1. **METRA Flutter client** — operational screens and workflows only. It communicates with the stable METRA API origin over HTTPS.
2. **METRA API** — authentication, authorization, business rules, audit, and all database access. It connects to PostgreSQL over a private network.
3. **Connection Manager control plane** — separately deployed, strongly authenticated administration service. It validates and stages approved deployment profiles, requests API/database cutovers, verifies health, and records audit events.
4. **Deployment adapter/agent** — a narrowly privileged host-side component that applies approved secret references and restarts/redeploys the API. It must not expose an arbitrary shell or arbitrary command execution endpoint.
5. **PostgreSQL target** — local trial or approved hosted database.

The mobile app must never call the Connection Manager to obtain database credentials. The operational API origin should remain stable across database-host changes.

## Responsibilities

### Connection Manager
- List named environments (local trial, staging, production) and their non-secret metadata.
- Register approved database targets using secret-manager references, not plaintext passwords.
- Validate profile completeness and policy before staging.
- Test network reachability and PostgreSQL TLS/identity from the API host, not from the phone.
- Verify database identity, expected schema version, and readiness without modifying schema or data.
- Require explicit privileged approval for production cutover.
- Create an immutable change record and preserve the last known-good profile.
- Coordinate a controlled API restart/redeployment and bounded readiness checks.
- Roll back to the previous profile if readiness fails, without changing or deleting either database.
- Report status, timestamps, target alias, API version, schema version, and validation outcomes without exposing secrets.

### METRA API
- Read its active connection only from server-side secret/configuration injection.
- Never accept database connection strings from Flutter, query parameters, headers, or user-editable client config.
- Expose a minimal authenticated readiness response that reports a logical environment and database readiness, never hostnames, usernames, passwords, or raw connection strings.
- Fail closed if the configured target is invalid or unavailable.
- Keep authorization and business rules in the API, not in Connection Manager.

### Flutter client
- Keep a stable API origin configured for each signed release.
- Optionally retrieve a signed, short-lived environment manifest from a fixed trusted bootstrap origin. The manifest may contain API HTTPS origins and environment identifiers only; never database endpoints or credentials.
- Verify the manifest signature using a public key pinned in the app, enforce expiry and anti-rollback versioning, and reject HTTP, private-network, user-info, query-string, or unapproved domains in hosted mode.
- Cache the last valid manifest securely and display the active environment.
- Do not silently switch to another environment when connectivity fails. Require a controlled signed update or administrator-directed environment change.
- A change of PostgreSQL host behind the same API origin must not require any client configuration change or app reinstall.

## Profile lifecycle

Draft -> Validated -> Approved -> Staged -> Applied -> Verified

Any failed apply or verification transitions to RolledBack and restores the previous known-good deployment profile. A profile cannot be applied unless:
- the target alias is allowlisted;
- the API host can reach the target over the required private network;
- TLS requirements are satisfied;
- a secret reference exists and can be resolved by the API host;
- the database identity and schema compatibility checks pass;
- a current verified backup/restore point is recorded;
- the actor has the required deployment permission;
- production changes have explicit approval.

## Security requirements

- Use institutional SSO/OIDC or another approved strong authentication method for administrators; require MFA for production changes.
- Enforce role separation: viewer, operator, approver, emergency operator.
- Require dual control for production cutover where organizational policy supports it.
- Store secrets only in a host secret manager or equivalent protected secret store. Never store raw passwords in Connection Manager's application database, logs, audit events, QR codes, or client manifests.
- Use short-lived workload identity between Connection Manager and deployment adapter.
- Restrict deployment adapter network access and accepted actions; sign deployment requests and prevent replay.
- Protect against SSRF by accepting named, pre-provisioned target IDs rather than arbitrary hostnames supplied at request time.
- Audit all profile creation, validation, approval, apply, rollback, and secret-reference rotation events.
- Never expose PostgreSQL directly to the public internet or mobile devices.

## Failure and offline behavior

- A failure to reach the hosted API must not trigger a silent switch to local data or another institution's database.
- The local trial remains a separately selected environment.
- When a cutover fails, the API returns to the previous known-good target; the source and target databases remain intact.
- If the Connection Manager is unavailable, the active METRA API deployment continues operating with its last applied configuration. No emergency client-side database fallback is allowed.

## Suggested operator interface

A separate web administration interface is preferred over embedding hosting administration in METRA's operational screens. It should show:
- active environment and deployment version;
- API health and database readiness;
- target alias and provider label (not connection string);
- last successful backup/restore verification timestamp;
- pending profile changes and approval state;
- cutover progress and rollback availability;
- immutable audit history.

Production database secrets and raw connection strings must never be displayed in the UI.

## Rollout sequence

1. Keep the existing local PostgreSQL trial unchanged.
2. Add a read-only status contract to the METRA API and confirm no secrets are returned.
3. Implement Connection Manager authentication, roles, audit model, and named target registry.
4. Implement secret-manager integration and deployment adapter for one controlled non-production environment.
5. Implement validation, staged apply, health verification, and rollback; test using disposable databases only.
6. Add the operator interface and approval flow.
7. Add signed client environment-manifest support only if the stable API origin itself must change. Database-host changes behind the same API origin do not need this feature.
8. Rehearse local-to-hosted migration and rollback using a copy of the local database before any production cutover.

## Explicit non-goals

- No direct PostgreSQL access from Flutter or Connection Manager's browser UI.
- No arbitrary URL or connection-string input from mobile users.
- No automatic schema migration or data deletion during connection changes.
- No assumption that the Syrian Informatics Society or the National Authority for Information Technology Services has approved METRA hosting or provides managed PostgreSQL.
- No change to the current phone database, credentials, schema, roles, grants, RLS, RPCs, or migrations as part of this specification.

## Acceptance criteria

- Connection Manager is independently deployable and independently upgradeable.
- It can validate and apply an approved database target without rebuilding/reinstalling the Flutter app.
- METRA's stable API hostname remains unchanged when only the PostgreSQL host changes.
- No database secret is present in the APK, Flutter configuration, client manifest, or logs.
- A failed cutover automatically restores the last known-good API deployment configuration.
- Every privileged action is authenticated, authorized, auditable, and replay-resistant.
- The local phone trial remains isolated and unchanged until a separately approved migration is performed.
