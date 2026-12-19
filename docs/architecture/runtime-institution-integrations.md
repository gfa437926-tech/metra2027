# Runtime Institution Integrations

## Decision

METRA mobile is a stable client of the METRA API contract. External institutions are connected by server-side adapters, not by embedding institution URLs, credentials, SDKs, or institution-specific workflows in the Flutter application.

Changing an institution connection, enabling/disabling a connector, rotating credentials, or selecting an active institution is runtime configuration. It must not require rebuilding or reinstalling the mobile application.

## Required architecture

```text
METRA Flutter (stable API contract)
              |
              v
       METRA API gateway
              |
       Integration registry
              |
       Connector interface
        /       |       \
   Local DB   SIS       NITC
              |          |
       Institution APIs / approved exchange channels
```

The app talks only to METRA's versioned API. The backend selects a connector using server-side configuration and translates between METRA's canonical data model and the institution's approved API or exchange format.

## Runtime administration

The administrator interface must support:
- Registering an institution and its connector type.
- Editing base URL, tenant/organization identifiers, and non-secret connection options.
- Secret entry/rotation without ever returning stored secret values to clients.
- Connection test with a redacted diagnostic result.
- Enable/disable, maintenance state, and active/inactive selection.
- Per-institution service capabilities and data-sharing scope.
- Audit events for create, edit, test, enable, disable, credential rotation, and failed authentication.
- Safe rollback to the last known working configuration.

Configuration changes are versioned and take effect without a mobile release. The backend must validate a new configuration before activation and retain the last known-good version.

## Security requirements

- Never embed institution credentials, service-role keys, private certificates, or API secrets in Flutter, APK assets, remote config delivered to clients, or logs.
- Store secrets server-side using authenticated encryption with keys held outside the database (OS secret store / deployment secret provider). Database backups alone must not reveal credentials.
- Redact authorization headers, tokens, passwords, and sensitive payload fields from logs and diagnostics.
- Enforce HTTPS and certificate validation for remote connectors. Do not permit arbitrary HTTP endpoints in production.
- Prevent SSRF: validate schemes, resolve and reject loopback/private/link-local/multicast/reserved destinations for remote connectors, revalidate DNS on connection, restrict redirects, and apply outbound network policy.
- Use per-connector least-privilege credentials, timeouts, bounded retries, rate limits, and circuit breakers.
- Enforce institution scope and user permissions on the server for every operation. A client-selected institution ID is never authorization.
- Record who changed configuration and when; do not record secret values.
- Do not create or grant the first administrator through an unauthenticated public endpoint. First-run provisioning must be one-time, local-only, atomic, and locked after completion.

## Connector contract

Each connector implements a versioned backend interface for:
- capability discovery;
- connection validation;
- health checks;
- authorized data exchange;
- normalization to METRA canonical DTOs;
- idempotency and correlation IDs;
- error classification and retryability;
- audit metadata.

Institution-specific schemas must not leak into Flutter screens or the canonical METRA API. Unsupported capabilities are explicitly reported rather than silently simulated.

## Data governance

Before enabling a real institution, record its legal/operational authority, approved data categories, direction of exchange, retention rules, data owner, endpoint documentation, authentication method, and test environment. Do not assume that either the Syrian Informatics Society or the National Authority for Information Technology exposes a particular API. Actual connectivity requires official technical documentation, credentials, and authorization.

## Deployment and availability

The local phone trial remains a standalone deployment. It can use the same connector contract with a local connector. Later, the administrator can configure a remote METRA gateway or institution connector without reinstalling Flutter, provided the existing METRA API contract remains compatible.

For hosted deployments, keep the METRA API origin stable and route institution changes behind the gateway. If the API origin itself must change, use a signed, expiring, rollback-capable endpoint configuration mechanism; never trust arbitrary URLs supplied by an unauthenticated client.

## Acceptance criteria

1. Switch the active institution in the administrator console without publishing a new APK.
2. Add a connector using documented credentials and a test environment without changing Flutter code.
3. Verify that no secret is returned by any mobile-facing configuration endpoint.
4. Verify server-side authorization and institution isolation with negative tests.
5. Verify that a failed connector can be disabled or rolled back without affecting local observations.
6. Verify that local mode continues to work offline and does not silently fall back to a remote institution.
7. Verify audit records for every administrative configuration change.

## Implementation boundary

This document defines the target architecture. It does not claim that external institution APIs, credentials, or agreements are currently available. No live database schema, roles, grants, or credentials are modified by this change.
