# METRA Database Hosting Portability

## Correct product requirement

METRA must be deployable first with a local PostgreSQL database for the phone trial and later with a PostgreSQL database hosted by an approved institutional or commercial hosting provider. Changing the database hosting location must not require reinstalling or rebuilding the Flutter application.

This is database/application hosting, not an institution API integration. The hosting organization supplies infrastructure and operational services; METRA remains the application and owns its database schema and application behavior.

## Deployment topology

### Local trial
- Android Flutter app connects to the local METRA API on the device.
- Local METRA API connects to local PostgreSQL.
- The phone is a development/trial host only, not the long-term production hosting target.

### Hosted deployment
- Flutter app connects over HTTPS to a stable METRA API domain.
- METRA API runs on the approved hosted server / VPS / dedicated environment.
- The API connects privately to the hosted PostgreSQL database.
- PostgreSQL is never exposed directly to mobile clients or the public internet.
- The institution/provider manages infrastructure according to the agreed service scope; METRA's application layer owns schema migrations and application authorization.

## Provider-neutral configuration

Keep provider-specific connection details out of Flutter. The backend deployment configuration must support:
- deployment profile: local / hosted;
- API public origin and TLS configuration;
- PostgreSQL host, port, database, username, secret reference, and TLS mode;
- private networking or firewall allowlists between API and PostgreSQL;
- backup, restore, monitoring, and maintenance policy references;
- environment identity and configuration version.

Do not store database passwords in source control, APKs, mobile remote config, logs, or plaintext configuration files. Use deployment secret injection or a secret manager. Do not expose PostgreSQL connection strings through any mobile-facing endpoint.

Changing hosting providers should normally be a backend deployment/configuration operation. Keep the mobile API contract and stable API hostname unchanged. If the API hostname must change, support a controlled, authenticated, signed and rollback-capable endpoint update; never allow an unauthenticated server URL override.

## Local-to-hosted migration

Provide a guided, administrator-authorized migration workflow:
1. Verify source and target PostgreSQL versions, extensions, encoding, collation, schema compatibility, storage, and network/TLS requirements.
2. Create and validate a protected backup of the source database.
3. Provision an isolated target database and least-privilege runtime role through approved deployment automation.
4. Restore schema and data to the target; run versioned migrations only after compatibility checks and explicit deployment approval.
5. Validate row counts, critical table checksums, constraints, indexes, sequences, permissions, and application health.
6. Perform a controlled cutover with writes paused or a documented replication/delta-capture method to avoid losing observations entered during migration.
7. Switch the backend connection configuration, restart/redeploy the API, and run smoke tests.
8. Keep the original database intact and read-only as a rollback source until the owner approves retirement.
9. Record the migration, operator, timestamps, source/target identities, validation results, and rollback decision in an audit log.

No migration may silently drop, recreate, or overwrite the source database. No automatic migration may run against a production/institutional database without explicit authorization and a verified backup.

## Data ownership, security and availability

- Confirm in writing who owns the data, who administers the infrastructure, who can access backups, where data is physically stored, and what happens at contract termination.
- Define availability target, maintenance windows, support response, backup frequency, retention, recovery point objective (RPO), recovery time objective (RTO), and disaster recovery testing.
- Encrypt network connections with validated TLS; encrypt backups and storage according to the hosting agreement.
- Restrict PostgreSQL to private network access from the METRA API only.
- Use separate migration/owner and runtime application roles; runtime role must not be superuser and must receive only required grants.
- Keep secrets outside the database and source repository; rotate them without changing the mobile application.
- Apply server-side authentication, authorization, audit, and tenant/institution isolation.
- Preserve local-first trial capability; do not silently fall back between local and hosted databases when a connection fails.

## Hosting-provider readiness checklist

Before selecting the Syrian Informatics Society, the National Authority for Information Technology Services, or another provider, confirm:
- whether it offers VPS, dedicated hosting, colocation, or managed PostgreSQL specifically;
- supported Linux distributions, CPU architecture, PostgreSQL versions/extensions, and storage limits;
- private networking, firewall control, VPN, static IP, DNS, and TLS certificate support;
- backup/restore responsibilities and access to verified database backups;
- monitoring, incident response, maintenance windows, uptime commitments, and support;
- data location, confidentiality, ownership, retention, export, and termination terms;
- whether the provider permits the intended METRA data categories and operational use.

A general VPS or server-hosting offer does not by itself confirm managed PostgreSQL, database administration, backup guarantees, or suitability for METRA's data. Obtain a written technical offer before choosing a provider.

## Acceptance criteria

1. The same Flutter APK can connect to local and hosted METRA API environments through controlled deployment configuration.
2. Mobile clients never connect directly to PostgreSQL.
3. Switching the backend database host does not require a mobile app release.
4. A migration rehearsal preserves all records and passes integrity checks.
5. Failed cutover can restore service to the untouched source database.
6. API/database secrets are not visible in APKs, client configuration, logs, or source control.
7. Local trial remains usable independently and never silently changes to a remote database.
8. Provider-specific operational assumptions are documented and verified before production deployment.

## Scope and status

This document records the required architecture. It does not assert that either named organization has accepted METRA, offers managed PostgreSQL, or has supplied a server/database endpoint. No external hosting is configured and no current database is modified by this documentation change.
