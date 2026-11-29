# METRA 2027 cryptographic baseline

**Purpose:** define a conservative, interoperable cryptographic baseline. There is no meaningful universal “strongest encryption in the world”; security depends on protocol configuration, key custody, endpoint security, authorization, rotation, and recovery as much as the cipher.

## Approved baseline for production design

- **Transport:** TLS 1.3 preferred; TLS 1.2 only where interoperability requires it, with modern AEAD cipher suites. Disable SSL, TLS 1.0/1.1, weak ciphers, and plaintext public endpoints at the hosting edge.
- **Symmetric authenticated encryption:** AES-256-GCM with a unique, unpredictable nonce per key and message. ChaCha20-Poly1305 is an acceptable AEAD alternative where platform support or performance makes it preferable. Never reuse a nonce with the same key.
- **Key management:** envelope encryption; data-encryption keys (DEKs) protected by a managed key-encryption key (KEK) in a cloud/HSM-backed KMS. Keep keys and service credentials out of source control, mobile binaries, logs, and ordinary database rows. Restrict key use by service identity and rotate/version keys with a tested re-encryption and recovery process.
- **Passwords:** authentication-provider-managed password hashing with a modern memory-hard scheme (Argon2id preferred where configurable). METRA must not implement its own password storage or reversible password encryption. Supabase Auth currently owns this boundary.
- **Token signing:** asymmetric signing keys (ES256 or RS256) with published JWKS, short access-token lifetime appropriate to the identity provider, refresh-token rotation/reuse detection, and a documented signing-key rotation procedure. Do not expose HS256 signing secrets or accept unsigned tokens.
- **Randomness:** use operating-system cryptographic random number generators for keys, nonces, and security tokens.
- **Integrity and audit:** authenticated encryption, server-side authorization, tamper-evident audit storage where supported, and restricted access to audit records.
- **Backups:** encrypt backups and exports with separately managed keys; test restoration and key recovery.

## Current repository evidence and gaps

- Flutter stores the Supabase session using flutter_secure_storage; this protects the session credential using platform secure storage. It does **not** prove that all local observation drafts, notifications, or catalogue records are encrypted at rest.
- The mobile client sends a Supabase user access token to the API and does not embed the service-role key.
- API URLs are required to use HTTPS by Flutter configuration. The repository does not control the TLS policy at the production reverse proxy/load balancer.
- API JWT validation checks issuer, audience, lifetime, and signing key. Production must use an asymmetric Supabase signing key published through JWKS; legacy HS256 is explicitly not a supported production configuration.
- Supabase database-at-rest encryption, backup encryption, KMS ownership, key rotation, and regional hosting controls must be confirmed against the actual deployed Supabase/NITC environment. Repository code cannot prove these provider-side controls.
- The current Flutter local stores include application data stored outside the encrypted session store. **Do not classify local-data-at-rest encryption as complete** until the payload stores are migrated to authenticated encryption with per-install keys held in platform secure storage, nonce uniqueness, key-loss behavior, migration tests, and backup/export handling.
- Do not add home-grown cryptographic algorithms, custom cipher modes, static keys, or a hard-coded encryption key. Use maintained platform cryptographic libraries and have the design reviewed before migration.

## Production acceptance gates

1. Hosting edge demonstrates TLS 1.3 (or approved TLS 1.2 compatibility), secure headers, HSTS, and no public HTTP downgrade.
2. Supabase Auth uses asymmetric signing with a verified JWKS endpoint and a rehearsed key-rotation process.
3. KMS/HSM-backed key custody, rotation, access policy, and recovery are documented and tested.
4. Sensitive local payloads are encrypted at rest and migration/restore tests pass.
5. Database and backups are confirmed encrypted at rest by the actual provider/hosting contract.
6. Independent penetration test and dependency/code scanning have no unresolved critical/high findings; exceptions are formally accepted.
7. Incident response, audit retention, backup restoration, and credential revocation are exercised.

This baseline is a security engineering target, not a claim of certification or a substitute for a penetration test.

## Dependency packaging and offline runtime policy

- Flutter/Dart and Angular dependencies are resolved at build time and compiled or packaged into the release artifacts; the application must not download executable libraries, scripts, plugins, or crypto modules dynamically at runtime.
- CI uses committed lockfiles and integrity-enforced resolution (`flutter pub get --enforce-lockfile`, `npm ci`). Dependency updates are reviewed changes, not silent production downloads.
- This does **not** mean the application has zero third-party dependencies. Flutter itself and the existing UI, networking, mapping, authentication, and secure-storage packages are dependencies. Removing all external packages would require replacing those capabilities and their transitive dependency trees, which is a separate product/security project.
- Vendoring a dependency means storing its source in the repository and maintaining its license, provenance, update process, vulnerability monitoring, and reproducible build. Copying code into the app does not remove its origin or security maintenance obligations.
- No cryptographic primitive should be handwritten or copied ad hoc into the app. Prefer operating-system cryptographic APIs and platform key stores (Android Keystore/StrongBox and Apple Keychain/Secure Enclave where available).
- Do not promise offline builds solely because packages are compiled into the app. CI/build machines still need the pinned SDK and dependency sources/cache; runtime operation should not fetch code.
