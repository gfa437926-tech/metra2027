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
