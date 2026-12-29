# METRA 2027 — One-click Windows setup EXE (trial)

This project builds a **single self-contained Windows x64 executable** named `METRA-2027-Setup.exe`. It is a trial bootstrapper, not a production release.

## What the one EXE does

When launched, it automatically:

1. Checks Windows 10 build 17763 or later, x64 architecture, Windows PowerShell 5.1, free disk space, and HTTPS access to the PostgreSQL vendor download endpoint.
2. Verifies the embedded METRA Windows trial package against a SHA-256 digest compiled into the EXE.
3. Inspects the embedded ZIP for required METRA files, duplicate paths, unsafe paths, links, entry count and expanded-size limits before extraction.
4. Preserves a pre-existing Android `adb.exe` installation when one is available. Otherwise it verifies and installs the embedded Google Android Platform-Tools archive under the current user's `%LOCALAPPDATA%\METRA\Android` folder. It does not change the global PATH or overwrite an Android SDK installation.
5. Refuses to reinstall over an existing or partial METRA PostgreSQL/API service and refuses non-empty reserved METRA data paths or occupied METRA trial ports. It never deletes or reconfigures unrelated PostgreSQL services, clusters, data directories, ports or credentials.
6. Launches the existing METRA PostgreSQL/.NET bootstrap with Windows elevation. The bootstrap downloads PostgreSQL 17.12-3 from EnterpriseDB, verifies the pinned vendor checksum and Authenticode signatures, checks/installs the required Microsoft Visual C++ x64 runtime, creates the isolated METRA PostgreSQL service, initializes the reviewed local baseline and registers the self-contained .NET API service.
7. Waits for the actual installer status, then checks PostgreSQL and API Windows services, the API health endpoint, and the read-only local setup state.
8. If exactly one authorized physical USB Android phone is connected, checks the phone API level, establishes the ADB reverse tunnel, installs the bundled Android 5+ USB trial APK, verifies the installed package and launches it. If no phone is connected, the user can connect it later and use the included USB Deployment Manager. The user must unlock the phone, enable USB debugging and approve Android's RSA prompt; the installer never bypasses that security prompt.
9. Creates Start Menu and desktop shortcuts and retains detailed logs for diagnosis.

## What it does not do

- It does not create the first METRA administrator or assign roles, permissions, authority scope or station assignments. The current API reports `administrator_setup_required`; sign-in and protected operations remain fail-closed until the first-administrator and multi-user identity lifecycle is implemented and approved.
- It does not enable public/LAN database or API listeners. The local trial uses PostgreSQL loopback port `55432` and API loopback port `5000`.
- It does not delete, upgrade, stop, reuse or reconfigure an unrelated PostgreSQL installation.
- It does not sign the EXE or Android APK with a production signing identity. The generated EXE is unsigned, and Android is a USB debug trial package.
- It does not validate installation on every real Windows computer. CI clean-machine tests are not a substitute for physical acceptance on the target PC and phone.

## Important source-tree limitation

At this checkpoint, the existing Client CI workflow packages the legacy `mobile/metra_mobile/` Flutter tree. The canonical METRA Flutter source selected for final integration is `flutter-app/` on `integration/flutter-local-postgresql-2026-12-16`. This EXE is therefore a trial installer built from the currently staged legacy-client package, not yet the final canonical `flutter-app/` release. Do not represent it as a finished production installer until CI is retargeted to the canonical Flutter tree and all client/API/database/auth contracts are tested together.

## Build contract

The Windows Client CI job stages the current Windows desktop/API/PostgreSQL/Android USB trial package, creates a ZIP, calculates its SHA-256, downloads the official Google Platform-Tools archive from:

`https://dl.google.com/android/repository/platform-tools_r37.0.3-win.zip`

and verifies its pinned SHA-256 before embedding it. The final publish is self-contained for `win-x64`. The EXE runs `--verify-only` as a build gate to check both embedded resources and their SHA-256 digests before the artifact is uploaded.

The Android Platform-Tools digest is pinned to:
`89D108360A3BF2924D3BEA837239EDACCC22FD6FF5BEFD3787C4348A9FE4F09D`.

The METRA package digest is calculated from the exact staged ZIP during CI and compiled into the EXE. A sidecar `.sha256` file is also published.

## Logs and extracted files

- Installer logs and status: `C:\ProgramData\METRA\Logs\`
- Extracted application and scripts: `%LOCALAPPDATA%\METRA\Installations\`
- METRA-managed Android Platform-Tools (only when no existing ADB is found): `%LOCALAPPDATA%\METRA\Android\platform-tools-r37.0.3\`

The EXE does not automatically remove partial installations or diagnostic data after an error. Inspect the logs and METRA-specific service/data paths before retrying.
