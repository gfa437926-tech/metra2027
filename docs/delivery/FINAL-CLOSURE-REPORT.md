# METRA 2027 — Delivery and Closure Status (Contract-Scoped)

**Review date:** 2026-11-30  
**Branch:** `fix/flutter-quality-gates-2026-11-23`  
**Current documentation HEAD:** `50b7997008a67d7e2c8d9d380e572949aa2d6ffd`  
**Latest code-validation SHA:** `f0bab320bc0e63fa3c7ac17b59eb6788e27587f8`  
**Scope:** Flutter app `mobile/metra_mobile/`, existing .NET API contracts, Angular client and repository quality/security controls.

> This report supersedes the 2026-11-26 closure snapshot. The current documentation-only commits after `f0bab32` update delivery/security records; Client CI is path-filtered and was not re-run for documentation-only changes.

---

## 1. Implemented within existing contracts

### Flutter client
- Authentication/session flows and account/settings screens.
- Server-derived access context with fail-closed behavior; `unknown` account state does not grant operational access.
- Station directory and baseline station map.
- Hourly, daily and phenomenon observation flows using existing API paths.
- Review/approve/return flows using existing authorization checks.
- Station administration, registration request/status and audit screens.
- Seven local catalogue forms and local records/drafts; these are not represented as server-persisted.
- CLIMATOL job-builder UI with an explicit offline state; execution remains disabled pending an approved job API and isolated worker integration.
- Reports, operations and AI archive surfaces remain explicit disabled/shell states where live service contracts do not exist.

### Local data and security
- Sensitive native local storage uses platform-backed secure storage through `flutter_secure_storage` (Android Keystore / iOS Keychain integration).
- Legacy plaintext migration is designed to verify secure readback before deleting old plaintext.
- Sensitive web session persistence remains disabled; this is not a claim of a complete browser-side encrypted storage implementation.
- No custom cryptographic algorithms or embedded static encryption keys.
- Global ASP.NET Core fixed-window rate limiting: 120 requests per minute per authenticated subject, otherwise per IP; excess requests receive HTTP 429. This is an application-instance limit, not a distributed WAF quota.
- CodeQL workflow and dependency update automation are present.

### Server and governance boundaries
- Existing .NET endpoints and authorization contracts are used; no invented live endpoint is claimed.
- No schema / RLS / RPC / migration changes were made in this continuation.
- The legacy database remains outside the implementation scope.
- No merge to `main` was performed.

---

## 2. Verified quality gates

### Latest code-validation SHA: `f0bab32`

| Gate | Evidence / result |
|---|---|
| Flutter dependency resolution with lockfile enforcement | Passed |
| `flutter analyze` | Passed |
| `flutter test` | Passed |
| Flutter Web release build | Passed |
| .NET API build and tests | Passed |
| Angular build | Passed |
| CodeQL (C#, JavaScript/TypeScript, GitHub Actions) | Passed |
| Android release APK build | In progress at last recorded check |
| iOS unsigned release build | In progress at last recorded check |

Evidence:
- Client CI: https://github.com/gfa437926-tech/metra2027/actions/runs/46316381424
- CodeQL: https://github.com/gfa437926-tech/metra2027/actions/runs/46316381425

The Flutter test step passed after commit `f0bab32` restored the CLIMATOL offline banner title. Do not interpret that step-level success as a completed green Client CI run: the Android APK and iOS unsigned build were still running at the last poll.

The current branch HEAD `50b7997` contains documentation-only updates after the validated code SHA. The Client CI workflow watches application/backend paths, so these documentation-only changes do not by themselves trigger the Client CI workflow. CodeQL was queued for the latest documentation HEAD.

---

## 3. Remaining implementation and deployment work

| Area | Remaining work / blocker |
|---|---|
| Account activation state | API currently returns `unknown`; authoritative source and approved contract are needed. Keep fail-closed behavior. |
| CLIMATOL live execution | Approve job API, worker isolation, variable/unit mapping, artifact storage and review lifecycle. No live job endpoint is implemented. |
| Reports / operations / AI archive | Define and approve service contracts and data sources before claiming live functionality. |
| Forecast feeds | Configure and verify an authoritative provider and ingestion contract. |
| National GIS / heatmaps | Requires authoritative station/geospatial/time-series data and a service layer; baseline station map is not a national GIS platform. |
| Local catalogue persistence | Seven forms remain local-only until server contracts are approved. |
| Notifications | Local preferences/items only; no verified server push delivery. |
| Production security | Verify hosting TLS, identity provider, KMS/HSM, key rotation, backups, monitoring and secrets custody. |
| Release packages | CI builds are unsigned validation outputs; production signing and device/store validation remain required. |
| Independent assurance | Full penetration test and independent security review have not been performed. |

---

## 4. Approval boundaries

The following require explicit owner approval before implementation:
1. Any database schema, RLS, RPC or migration change.
2. A new `accountState` source or endpoint contract.
3. CLIMATOL job API and persistence/export contract.
4. Changes to create-versus-submit authorization semantics.
5. New data-provider contracts for forecasts, reports or GIS.

---

## 5. Readiness statement

METRA 2027 has a substantial implemented client/API baseline and verified passing Flutter analysis/tests, .NET tests, Angular build and CodeQL on the stated validation SHA. It is **not** a complete national operational platform, not production-certified, and not independently penetration-tested. No 100% completion claim is made.

