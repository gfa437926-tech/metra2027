# METRA 2027 — Continuation checkpoint
Date: 2026-12-29
Repository: `gfa437926-tech/metra2027`
Documentation branch: `docs/metra-continuation-2026-12-29`
Canonical Flutter reference: `integration/flutter-local-postgresql-2026-12-16`
Scope: preserve the last user conversation, Windows installer repair state, current CI evidence, and release blockers. No runtime source, DB, permissions, or production data changed in this checkpoint.

## 1. User's latest interaction and conversation checkpoint

- The user confirmed the phone is Android 15 and said they want to explore creating/running PostgreSQL on the phone.
- The previous response proposed Termux and asked the user to run `postgres --version`; no Termux output or screenshot has been received in the latest conversation.
- The latest substantive METRA work immediately before the Termux discussion was the Windows installer repair, not a completed Android-hosted PostgreSQL setup.
- Current PR #102 Windows USB deployment design hosts PostgreSQL/.NET API on the Windows PC and connects the Android phone using ADB reverse. That is different from hosting PostgreSQL directly on Android. Do not claim the phone-hosted PostgreSQL path is implemented.

## 2. Latest Windows installer failure seen in the user's session

On 2026-12-23 the user was testing:
`METRA-Windows-Trial-PR102-HTTPCLIENT-FIX`.

The saved screenshot showed:
`Cannot find any service with service name 'METRA_PostgreSQL_Trial'.`

The old script used the EnterpriseDB Windows executable installer and then expected `Get-Service -Name METRA_PostgreSQL_Trial`. A separate PostgreSQL 17 Windows service was already present and was to be left untouched. The failure was from the old installer/service registration path; it is not evidence that the existing PostgreSQL service should be modified or removed.

## 3. Current PR #102 repair branch

- PR: https://github.com/gfa437926-tech/metra2027/pull/102
- Branch: `fix/windows-installer-guided-manager-2026-12-23`
- Exact head last verified: `7983fa68a4ec4664df861bfdc5d77f3e57042583`
- State: open, Draft, unmerged.
- Base: PR #101 branch `feature/observation-return-resubmission-2026-12-23`, head `79df3c0f45e4a2516805790e99f8bcd121fbd866`.
- PR #101 is itself stacked on PR #99; PR #99 is stacked on PR #94. These requests are still Draft/unmerged.

The newer PR #102 PostgreSQL installer no longer uses the old EDB setup executable. It:
- downloads PostgreSQL 17.12-3 Windows x64 binaries as a ZIP and verifies the reviewed SHA-256 and publisher checksum;
- safely extracts the archive and validates vendor signatures;
- uses a METRA-specific path under `%ProgramFiles%\\METRA\\PostgreSQL\\17.12`;
- creates the METRA cluster under `%ProgramData%\\METRA\\PostgreSQL\\17.12\\data`;
- registers `METRA_PostgreSQL_Trial` with `NT AUTHORITY\\NetworkService`, uses a dedicated unrestricted service SID, and applies scoped ACLs;
- verifies service name, binary/data paths, account, SID type, running state and actual PostgreSQL `data_directory`, `port`, and `listen_addresses`;
- uses loopback `127.0.0.1:55432`, leaving unrelated PostgreSQL services untouched;
- initializes `metra_local` and registers the self-contained API service when its payload is present;
- has a visible installer runner that captures process exit codes, stdout, stderr, transcript and status JSON.

The launcher, manager and installer were changed in the PR branch. The local machine has not yet been shown to complete this newer installer. Clean-runner CI is not physical acceptance on the user's computer.

## 4. Exact-head CI evidence (head 7983fa68...)

### Windows trial workflow — run 52388186112
https://github.com/gfa437926-tech/metra2027/actions/runs/52388186112

All jobs passed:
- PowerShell parse and installer security checks;
- visible runner simulated success and failure tests;
- .NET API tests and self-contained Windows API publish;
- Windows package layout verification;
- clean Windows install E2E: install isolated PostgreSQL, initialize METRA DB and register API service.

The downloaded artifact was inspected:
- File: `METRA-PR102-Windows-Trial-CI-52388186112.zip`
- SHA-256: `371aa738130814fd85db9a4e94906b4e599620c894fb378e4d17264850b0a71b`
- ZIP integrity: passed; 22 files.
- Contains the PostgreSQL/API bootstrap scripts, local SQL baseline, role catalogue seed and self-contained `Metra.Api.exe`.
- Does NOT contain the unified Flutter Windows desktop app, graphical Deployment Manager, or Android APK. It is only the narrow Windows database/API bootstrap artifact.

### Client CI — run 52388186151
https://github.com/gfa437926-tech/metra2027/actions/runs/52388186151

At the last poll:
- Flutter analyze and tests: success.
- Flutter Web and modern Android smoke build: success.
- Linux ARM64 .NET API publish: success.
- Android 5.0/API 21 analysis, release APK, secure-storage APK and their minSdk/ABI checks: success.
- Android 5+/API21 local-trial Debug APK build: in progress; upload and emulator install/launch not yet verified.
- iOS unsigned validation build: queued.
- Overall workflow not yet complete.

**Important CI source-path defect:** these client jobs execute in `mobile/metra_mobile/`, not the canonical `flutter-app/`. The workflow also runs `flutter create` in that legacy directory to generate Android/iOS platform runners. Therefore its Flutter test/build success does not validate the canonical app and must not be used as evidence for release of the user's canonical Flutter source.

### ARM64 API artifact
- Artifact from run 52388186151: `METRA-local-api-linux-arm64-PR102-run-52388186151.zip`
- SHA-256: `eea2eb63014e3b8a1cecdc8e51aac985c90ff669c78796d47e4c06a6364bae76`
- ZIP integrity: passed.
- Contains a framework-dependent .NET 10.0 Linux ARM64 API publish; it is not a PostgreSQL server and not a standalone mobile package. Android/Termux use would require a compatible .NET 10 runtime and a suitable Linux ARM64 userspace such as the documented PRoot Debian environment.

### Packaging dependency correction discovered after the first artifact download

The Windows bootstrap ZIP from run 52388186112 omitted root-level `Run-METRA-InstallVisible.ps1`, although `Launch-METRA-Installer.ps1` requires it. The clean-install E2E invoked the inner installer script directly, bypassing the launcher and therefore did not detect the missing package dependency.

A correction was pushed to the PR #102 branch:
- `bdf518ae409ddd16cd4919e1052eb29e7c7e902a`: require and upload `Run-METRA-InstallVisible.ps1` in the Windows bootstrap ZIP.
- `675d16280c8db418dd9b1cef2d8a956bd0472fc1`: update the package README inventory.

Exact-head Windows validation run `52389511021`, Backend build `52389511101`, and Client CI `52389510930` were queued/in progress at checkpoint update time. The corrected ZIP is not verified until run 52389511021 succeeds and its output archive is checked for the runner file.

## 5. Canonical Flutter branch mismatch — newly recorded release blocker

The canonical branch specified for the final Flutter app is:
`integration/flutter-local-postgresql-2026-12-16`.

Verified facts:
- It contains root `flutter-app/pubspec.yaml`.
- Its Flutter dependency set is local/PostgreSQL oriented and does not include `supabase_flutter`.
- It does not contain PR #102's `database/local/` SQL baseline or Windows trial installer scripts.
- Its `backend/Metra.Api/Program.cs` remains on the previously identified Supabase JWT/startup configuration.

By contrast, PR #102's stacked branch:
- does not contain root `flutter-app/`;
- contains `mobile/metra_mobile/`, whose pubspec still includes `supabase_flutter`;
- points Client CI to `mobile/metra_mobile/`;
- includes local PostgreSQL DB baseline, local operational providers and Windows bootstrap work inherited from the stacked PR chain.

Do not simply retarget PR #102 to the canonical branch, because the canonical branch currently lacks the local SQL baseline and Windows installer work, and its API startup remains Supabase-based. Do not copy/duplicate `mobile/metra_mobile` into `flutter-app`. A coordinated integration is required: local identity/JWT lifecycle, operational PostgreSQL service providers, reviewed DB baseline, installer/package files, and the existing canonical `flutter-app/`, followed by CI retargeting and end-to-end testing.

Tracking issue:
https://github.com/gfa437926-tech/metra2027/issues/103

## 6. First-administrator, role and authorization gates

A successful Windows bootstrap currently does not create the first METRA administrator or enable sign-in:
- setup status is documented as `administrator_setup_required`;
- `canCreateAdministrator = false`;
- `canSignIn = false`.

Operational permissions remain fail-closed. Do not seed or invent role grants, authority scope or station assignments while integrating. The earlier identity integration issue #84 and documentation-only PR #85 remain separate evidence; PR #85 is open/Draft/unmerged.

### Corrected Windows bootstrap artifact verified

The Windows package workflow was corrected to include root-level `Run-METRA-InstallVisible.ps1`, which is required by `Launch-METRA-Installer.ps1`. The updated package was built from exact PR #102 head `675d16280c8db418dd9b1cef2d8a956bd0472fc1`:
- Artifact ZIP: `METRA-PR102-Windows-Trial-Corrected-run-52389511021.zip`.
- SHA-256: `cdcd209f6ec07534abbd8c141b04b7b872c391c507bbf0da6b4ad22b05a1ddde`.
- Archive integrity: passed; 23 entries; the extracted content includes the required visible runner.
- Windows workflow run `52389511021`: all jobs passed, including validation, API tests/publish, package layout, and clean Windows installation E2E.

A subsequent additional regression test was added to the Windows workflow at head `382b67b3f18a4d7595793356e926a5154e79aec1`: download/extract the actual bootstrap artifact and invoke the packaged visible runner against a harmless fake installer. Run `52390186276` was in progress at the time of this log update. The older corrected artifact above is the one with completed clean-install E2E evidence; the new package-extraction smoke test remains pending.

### Authentication contract cross-check

The local PostgreSQL API in the stacked feature branch maps only `POST /api/v1/auth/local/token`. It accepts a configured bootstrap password and issues a short-lived access token; the implementation states that it does not create accounts or grant METRA permissions. The local setup endpoint reports `CanCreateAdministrator: false`.

The canonical client `flutter-app/lib/core/auth/metra_local_auth_service.dart` instead requires email/password `POST /api/v1/auth/login`, refresh-token `POST /api/v1/auth/refresh`, authenticated `POST /api/v1/auth/logout`, and the login response fields `access_token`, `refresh_token`, and `user_id`.

This is a material client/API contract mismatch in addition to the repository-tree and branch-history divergence. Do not treat the bootstrap-token endpoint as a substitute for multi-user authentication. Account provisioning, first-admin ownership, password lifecycle, refresh rotation/replay protection, logout/revocation, JWT validation and account-state enforcement still require coordinated implementation and tests. The canonical Flutter authentication service and the local token-only endpoint are not interchangeable.

### Branch comparison

GitHub compare of the canonical integration branch against PR #102 head `7983fa68a4ec4664df861bfdc5d77f3e57042583` returned `diverged`, with 1,630 commits ahead on the PR #102 side, 910 commits ahead on the canonical side, and 300 changed files returned (compare response cap). A base retarget/rebase would therefore be a high-risk stacked integration, not a narrow installer fix.

### First-administrator, credentials and role seed audit

The local setup-status source hardcodes these provisioning blockers:
- `first_admin_provisioning_endpoint_not_implemented`;
- `multi_user_password_credential_store_missing`;
- `initial_system_admin_assignment_not_approved`.

It reports `CanCreateAdministrator = false` and `FirstAdministratorProvisioningAvailable = false`. The current local baseline creates account state/profile, role catalogue, authority memberships, station assignments and permission grants, but not a multi-user password credential store. The bootstrap-token implementation remains a single configured secret, not a password account lifecycle.

The current local role seed includes eight codes: `observer`, `station_head`, `station_auditor`, `chief_auditor`, `network_director`, `statistics_director`, `aftn_operator`, and `system_admin`. The local role-permission seed deliberately contains no observation permission mappings and does not issue per-user grants. Do not bypass these explicit gates with a hard-coded initial admin or broad global privileges; role mapping, individual grants and scope must be reviewed together.

## 7. Required next work in safe order

1. Reconcile PR #99 → #101 → #102 dependencies and the canonical `flutter-app/` source. Preserve existing source branches; no destructive rebase or merge without approval.
2. Port the local PostgreSQL schema, runtime grants, identity lifecycle/JWT validation, and operational service providers as a coordinated set into the canonical API/client line. Keep readiness and protected operations fail-closed until complete.
3. Repoint every Client CI build/test/package job to the canonical `flutter-app/`; remove any CI generation of a duplicate/legacy Flutter app. Build the Windows desktop, Web, Android (including API 21 compatibility where required), and iOS validation targets from the same canonical source commit.
4. Add and run actual disposable PostgreSQL API integration tests and Flutter-to-API-to-PostgreSQL end-to-end tests for login/refresh/logout, account lifecycle, observation submission/review/return/resubmit, station/authority scope and audit persistence.
5. Keep first-admin provisioning gated until its reviewed lifecycle and authorization contract is implemented and tested.
6. Perform physical acceptance on the target Windows PC and Android 15 phone, then establish production signing. CI disposable signing keys are not production signing keys.

## 8. Safety and delivery status

- No PR merge, force-push, destructive rebase, database change, migration, RLS/RPC change, role/permission grant, production data write, or secret rotation was performed in this checkpoint.
- PR #102 remains Draft/unmerged and stacked on #101; PR #101 and #99 remain Draft/unmerged.
- The Windows bootstrap artifact is a verified partial technical trial package, not the unified app.
- The Linux ARM64 artifact is a framework-dependent API payload, not a PostgreSQL package.
- No production-ready or signed final APK/desktop/iOS package is verified.


## 9. Follow-up checkpoint — 2026-12-30

This follow-up was checked against the live PR and Actions records. It supersedes any older "pending" wording above where the exact run IDs below provide newer evidence.

### Current PR #102 head and code-tree relationship
- PR #102 remains **open / Draft / unmerged**.
- Current PR head: `ba7e94515a5a474e5347c732b633c8de73531f74`.
- The immediately preceding implementation head is `382b67b3f18a4d7595793356e926a5154e79aec1`.
- The only file changed by the later `ba7e945...` commit is `docs/deployment/METRA-2027-RELEASE-READINESS-2026-12-29.md`; it does not change the Flutter, API, installer, SQL, or CI runtime source. The previously successful Client CI at `382b67b...` therefore validates the same runtime source tree now present at PR #102 head, but it is not a newly executed Client CI on the documentation-only head.

### Exact current-head Windows and backend validation
- Windows workflow run [52393400769](https://github.com/gfa437926-tech/metra2027/actions/runs/52393400769), on current PR #102 head `ba7e945...`: all three jobs passed — PowerShell/security validation, self-contained Windows API publication, and clean Windows PostgreSQL/API installation E2E.
- The E2E job installed the isolated METRA PostgreSQL service, initialized `metra_local`, registered the local API service, and passed the run's setup/health checks. This remains disposable-runner CI evidence, not physical acceptance on the user's Windows PC.
- Backend build [52393400795](https://github.com/gfa437926-tech/metra2027/actions/runs/52393400795), on the same head: passed, including API tests and PostgreSQL integration checks.
- Windows artifacts from run 52393400769: `metra-windows-trial-package` (artifact ID `18090996515`, 47,433,516 bytes) and `metra-windows-api-payload` (artifact ID `18089104376`, 47,375,292 bytes). These are Windows bootstrap/API artifacts, not the unified Flutter desktop/mobile package.

### Client validation and available trial artifacts
- Client CI run [52390186278](https://github.com/gfa437926-tech/metra2027/actions/runs/52390186278), on implementation head `382b67b...`, completed successfully. Its six jobs passed:
  - Flutter analyze and tests;
  - Flutter Web and modern Android build;
  - Android 5.0+ / API 21 release, secure-storage smoke and local USB debug builds, including emulator install/launch;
  - Linux ARM64 API publication;
  - Windows desktop build and unified unsigned package staging;
  - unsigned iOS validation build.
- A later Client CI run [52393400775](https://github.com/gfa437926-tech/metra2027/actions/runs/52393400775) associated with the documentation-only head was cancelled and returned no job records. Do not call it a passing run; the implementation source is unchanged from the successful `382b67b...` run.
- Available artifacts from run 52390186278 (retention shown by GitHub as expiring 2027-01-11):
  - unified unsigned Windows desktop + PostgreSQL + Android USB trial: artifact ID `18090841366`, 156,022,715 bytes; recorded ZIP SHA-256 `32e55db8d7a8b04ba399c6ef042c6a954968ed0a965e47a54b495e68ef4a949d`;
  - Android 5+ / API 21 validation bundle: artifact ID `18091195094`, 155,302,395 bytes; recorded ZIP SHA-256 `61caf7f310dd8537ee60d41b90c43fe878d567015bf5d67e8209835d6a5aafb4`;
  - Android USB debug APK: artifact ID `18089173121`, 95,701,037 bytes.
- Artifact presence and CI success do not certify production signing or actual installation on the user's devices.

### Release blockers remain unchanged
1. **Canonical Flutter source mismatch:** Client CI still runs in `mobile/metra_mobile/`, while the canonical Flutter application is `flutter-app/` on `integration/flutter-local-postgresql-2026-12-16`. The legacy mobile tree still has Supabase-era dependencies. Its CI success does not validate the canonical app. Do not copy the legacy app into `flutter-app/` or make a blind branch retarget.
2. **API/auth contract mismatch:** the local API exposes a bootstrap-token route, while the canonical Flutter auth service expects email/password login, refresh, and logout. These contracts are not interchangeable.
3. **First administrator is not provisioned:** setup remains `administrator_setup_required`; `canCreateAdministrator=false` and `canSignIn=false`. Multi-user credential storage, first-admin provisioning, and approved authority scope are still missing.
4. **Authorization is fail-closed:** no initial authority/system-admin assignment or observation permission grants may be invented.
5. **Stacked PRs:** PR #99, #101, and #102 remain open drafts/unmerged in their dependency chain. No merge or destructive rebase was performed.
6. **Physical acceptance:** the latest Windows E2E is on a clean CI runner. The user's Windows installation/log result and USB connection to the Android 15 phone still require on-device confirmation.
7. **Release signing:** the unified Windows package is unsigned; Android CI signing is disposable/test signing; production Android signing and iOS signing/device acceptance are not complete.

### Next safe engineering sequence
1. Keep the existing canonical `flutter-app/` source as the only final Flutter client; keep legacy `mobile/metra_mobile/` isolated as reference until replacement is verified.
2. On a new integration branch, map the canonical app's auth and operational provider contracts against the local PostgreSQL API, then implement the full authentication lifecycle and required tests as one reviewed unit. Do not add credential schema, migration, SQL function, role grants, or initial-admin assignment without the user's explicit approval of the contract.
3. Integrate the reviewed SQL baseline, local API, canonical Flutter app, Windows bootstrap and USB deployment package in a staged, non-destructive branch; preserve source branches and do not merge PRs automatically.
4. Retarget all CI packaging jobs to `flutter-app/` and validate Windows desktop, Web, Android/API 21, and iOS from the same canonical source commit.
5. After the first-admin/authority contract is approved and implemented, run disposable PostgreSQL-to-API-to-Flutter integration tests, then perform physical acceptance on the user's Windows PC and Android 15 phone.
6. Produce signed release packages only after all previous gates pass.

### Actions taken in this follow-up
- Read-only inspection of repository metadata, branches, PRs, current PR heads, changed files, workflow runs, job steps and artifact metadata.
- Updated this continuation record only. No application/runtime source, database schema, migrations, RLS/RPC, role grants, credentials, secrets, or production data were modified. No PR was merged, rebased, or force-pushed.


## 10. Stacked feature-branch CI review — 2026-12-30

Current PR metadata and exact-head workflow records were also checked:

- **PR #94** (first-run database trial plan) remains Draft/open. Its recorded schema, backend, Windows and Client CI workflows all succeeded, but the PR is a plan and is not proof that first-admin provisioning is implemented.
- **PR #99** (scientific/archive/user/audit workspaces with CLIMATOL and image foundations) remains Draft/open. Backend build, CLIMATOL worker CI, and Windows validation passed. Its Client CI run `51185299151` ended as failure solely because the unsigned iOS job was cancelled; analyze/tests, Web/Android, Android API 21, Linux ARM64 API and Windows desktop jobs passed. CLIMATOL worker foundations and image/AI screens must not be described as completed production workflows.
- **PR #101** (returned-observation correction/resubmission) remains Draft/open. Its latest recorded Backend, Windows, and all Client CI jobs passed, including iOS unsigned validation and Android API 21.
- **PR #100** (USB deployment manager GUI) remains Draft/open. Its recorded Backend, Windows and all Client CI jobs passed. It is still a separate stacked feature branch and is not merged.
- **PR #102** remains Draft/open and is stacked on PR #101. PR #101 is stacked on PR #99, and PR #99 is stacked on PR #94. PR #100 is also based on PR #99. Their checks do not make the chain integrated; source and dependency review is still required.

The canceled iOS job from PR #99 was not rerun: the current canonical app mismatch means that passing this old legacy-tree iOS validation would not close the canonical Flutter release gate.

### Integration priority confirmed
The next implementation work should not be another standalone installer change. The high-priority engineering task is a controlled integration branch that keeps the canonical `flutter-app/` and reconciles it with the PostgreSQL-first API, operational providers, observation return/resubmission, CLIMATOL/image foundations, and the Windows/USB deployment package. Before any DB credential schema or first-admin provisioning is implemented, the exact multi-user account, token lifecycle, system-admin scope and initial authority setup contract must be approved. Existing fail-closed checks remain in force.


## 11. Source-level authentication contract audit — 2026-12-30

The source files were read directly to confirm the mismatch rather than relying only on older summary text.

### Canonical Flutter client
File: `flutter-app/lib/core/auth/metra_local_auth_service.dart` on `integration/flutter-local-postgresql-2026-12-16`.

- Sign-in: `POST /api/v1/auth/login` with JSON fields `email` and `password`.
- Expected sign-in response: `access_token`, `refresh_token`, and `user_id`.
- Refresh: `POST /api/v1/auth/refresh` with `refreshToken`; the client stores the rotated access and refresh token pair.
- Sign-out: authenticated `POST /api/v1/auth/logout` with the current `refreshToken`; local credentials are cleared even if the API is offline.
- Session restore requires a stable JWT `sub`; it clears the stored credentials if that subject cannot be established. Authorization decisions are documented as server-side, not inferred from JWT client parsing.

### Current local API token endpoint
File: `backend/Metra.Api/Features/Auth/LocalAuthenticationEndpoints.cs` on `feature/local-postgres-auth-provider`.

- Only route defined in that file: `POST /api/v1/auth/local/token`.
- Request record contains only `Password`; there is no email or user password-account lookup in this endpoint.
- Response record contains `AccessToken`, `TokenType`, and `ExpiresIn`; it does not issue a refresh token or return the canonical `user_id` response field.
- The issuer is configured using a single `Authentication:Local:BootstrapPassword`, `BootstrapUserId`, and signing key. It creates a 30-minute access token for that configured identity only.
- The route is restricted to local backend mode and loopback callers, rate-limited, and checks that the configured bootstrap account is active in PostgreSQL.
- Its source comment explicitly says it does not create accounts or grant METRA permissions.

### Engineering consequence
The local bootstrap token is a narrow service/installation bootstrap mechanism, not the canonical multi-user login system. Do not alias it to `/auth/login`, fabricate refresh tokens, hard-code `user_id`, or grant system-admin privileges to make the Flutter login screen appear to work. The required next unit is a reviewed multi-user identity lifecycle (credential storage, password verification and reset policy, access-token issuance, refresh rotation/replay protection, logout/revocation, account status checks, audit events) integrated with the authority/station permission model. Its database objects and initial-admin/authority rules require an explicit user-approved contract before implementation.
