# METRA 2027 — Release Readiness Register
**Checkpoint:** 2026-12-29  
**Repository:** `gfa437926-tech/metra2027`  
**Inspected implementation head:** `382b67b3f18a4d7595793356e926a5154e79aec1`  
**Register commit:** `6a5e9e928eba767f6dd9d5c343cc26b6a054f5a2`  
**Active installer PR:** [#102](https://github.com/gfa437926-tech/metra2027/pull/102) — draft, open, not merged.

This register records verified repository and artifact state. It is not a production-readiness declaration.

## Verified in GitHub Actions

### Windows PostgreSQL trial workflow
Run: [52390186276](https://github.com/gfa437926-tech/metra2027/actions/runs/52390186276)

- `validate`: passed.
- `publish-api`: passed.
- `clean-windows-install-e2e`: passed.
- The CI E2E validated a clean Windows Server runner. It is not a substitute for acceptance on the target user's Windows computer.

### Client CI
Run: [52390186278](https://github.com/gfa437926-tech/metra2027/actions/runs/52390186278)

- Flutter analyze and tests: passed.
- Android API 21 / Android 5.0+: passed, including emulator install and launch.
- Local API ARM64 publication: passed.
- Flutter Web and modern Android builds: passed.
- Flutter Windows desktop build and unified package staging: passed.
- iOS unsigned validation was cancelled in the first attempt. A targeted rerun was started, but a subsequent branch update cancelled that attempt; do not claim iOS validated until a fresh exact-head run completes successfully.

### Related stacked work
- PR #101 (returned-observation correction/resubmission): its exact-head Client CI, Backend CI and Windows validation runs passed. Its implementation deliberately remains fail-closed until approved authority/station permission mappings exist.
- PR #99 (scientific/archive/user/audit workspace restoration): Backend, CLIMATOL worker and Windows checks passed; its first Client CI attempt had iOS cancelled. A targeted iOS rerun was requested, with result still pending at this checkpoint. CLIMATOL, recorder-image and AI screens/foundations are not equivalent to completed production pipelines.
- PR #100 (USB deployment GUI): remains a separate open draft PR and was not merged. PR #102 carries the current deployment-manager package/scripts, but stacked PR review/order still needs careful integration.
- No PR was merged by this checkpoint.

## Downloaded artifacts verified in this session

### Unified Windows desktop + PostgreSQL trial
- Artifact: `metra-windows-desktop-postgresql-trial-unsigned`
- Artifact ID: `18090841366`
- CI size: 156,022,715 bytes.
- Downloaded file: `METRA-Windows-Desktop-PostgreSQL-Trial-Unsigned.zip`
- Downloaded ZIP SHA-256: `32e55db8d7a8b04ba399c6ef042c6a954968ed0a965e47a54b495e68ef4a949d`
- ZIP integrity test: passed.
- Contains Flutter Windows desktop app, self-contained .NET API payload, local PostgreSQL SQL/bootstrap scripts, deployment manager scripts and the Android USB debug APK.
- The package's Android APK declares application ID `org.metra2027.mobile` and minSdk 21. Its actual APK SHA-256 matches the packaged manifest.

### Android 5+ / API 21 package
- Artifact: `metra-android-api21-android-5-plus`
- Artifact ID: `18091195094`
- Downloaded file: `METRA-Android-5plus-API21.zip`
- Downloaded ZIP SHA-256: `61caf7f310dd8537ee60d41b90c43fe878d567015bf5d67e8209835d6a5aafb4`
- ZIP integrity test: passed.
- Contains API 21 release APK, secure-storage smoke APK and local-trial debug APK. It is a validation/trial artifact, not a signed store release.

## Blocking items before operational / production release

1. **First administrator and local identity:** not implemented. The setup endpoint is read-only; `canCreateAdministrator=false`, `firstAdministratorProvisioningAvailable=false`, and `multiUserCredentialStoreAvailable=false`. The Windows installer generates protected bootstrap secrets but does not create a METRA user or set `BootstrapUserId`. Authentication therefore remains gated on a fresh install.
2. **Authority scope and permissions:** no approved initial authority selection or system-admin assignment exists. No implicit global administrator or self-granted authority may be introduced.
3. **Database/authentication contract:** the first-admin design is proposal-only. No credential table, single-use setup record, endpoint, SQL function, migration, role grant or permission mapping may be added until the user explicitly approves the exact contract. Preserve PostgreSQL-only and existing data.
4. **iOS:** unsigned validation is pending successful exact-head rerun. Signing and an actual iOS device acceptance test are separate release requirements.
5. **Android USB prerequisite:** the current Windows manager discovers `adb.exe` from `PATH`, `ANDROID_SDK_ROOT`, `ANDROID_HOME`, or the default Android SDK folder. It does not bundle/install Android SDK Platform-Tools. Install Platform-Tools or make `adb.exe` discoverable before using USB deployment.
6. **Target-machine acceptance:** run installer and deployment manager on the user's actual Windows edition; verify PostgreSQL service isolation, logs/status JSON, desktop launch, ADB detection, USB install, reverse tunnel, API health and app launch.
7. **End-to-end operational acceptance:** after approved first-admin provisioning, test authentication, account/station/authority scope, observation submit/return/resubmit, approved archive reads, reports and audit. A successful build or health endpoint alone is insufficient.
8. **Scientific modules:** CLIMATOL execution worker and recorder-image security foundations exist, but API/job/storage/review integrations, OCR/digitization and scientific result adoption remain incomplete. AI/instrument screens must not be described as fully operational persistence or inference.
9. **Release signing and support:** current Windows and trial artifacts are unsigned. Produce controlled release signing, versioning, backup/restore, upgrade and uninstall acceptance before production distribution.

## Safety and repository handling

- Do not merge PRs without explicit user approval.
- Do not modify schema, migrations, RLS, RPCs, SQL grants, role catalogue or production/legacy data without explicit approval.
- Do not apply Supabase-era migrations to the local PostgreSQL baseline.
- Do not claim a production-ready release while first-admin provisioning, operational authorization, iOS validation or target-machine acceptance is outstanding.
