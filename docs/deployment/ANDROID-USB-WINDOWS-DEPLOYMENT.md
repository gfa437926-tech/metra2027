# METRA Android USB deployment manager

## Purpose

This Windows utility installs the METRA Android local-trial APK on one physically connected, USB-authorized Android device and connects it to the METRA API running on the same Windows computer.

It is a phone-client deployment tool. PostgreSQL and the .NET API remain installed and hosted on Windows; the phone does not host PostgreSQL and never connects to the PostgreSQL port.

## Package contents

The unified Windows trial package includes:

- `Install-METRA-on-Android.cmd` — double-click launcher for the Windows Forms utility.
- `scripts/windows-trial/Install-MetraAndroidPhone.ps1` — USB device discovery, APK checks, install, launch and tunnel lifecycle.
- `android/METRA-Android-API21-Local-Debug.apk` — API 21-compatible Flutter debug APK configured for the local PostgreSQL API origin `http://127.0.0.1:5000`.

The Client CI Windows bundle depends on the Android API 21 build job and copies its local-trial debug APK into the same package.

## Operator flow

1. Install the METRA Windows PostgreSQL/.NET trial using `Install-METRA-2027.cmd`.
2. Connect the Android phone by USB, unlock it, enable Developer options and USB debugging, and accept the Android authorization prompt for this computer.
3. Double-click `Install-METRA-on-Android.cmd`.
4. Select the detected USB device. The tool rejects unauthorized/offline devices and Android versions below API 21.
5. The tool checks the PC API health endpoint, verifies the APK package id (`org.metra2027.mobile`) and API 21 minimum, then calls ADB to install the APK.
6. It creates an ADB reverse mapping from the phone's `127.0.0.1:5000` to the PC's `127.0.0.1:5000`, then launches METRA.
7. Use **Remove USB tunnel** in the utility to remove the reverse mapping when the phone is disconnected or the trial is finished.

## Security and network boundary

- The PC API must pass its local health check before installation proceeds.
- USB reverse forwarding is limited to TCP port 5000, the loopback-only .NET API.
- PostgreSQL remains on the computer at its isolated local trial port. The phone never receives a database username/password, never connects to port 5432 or 55432, and no firewall rule is opened for PostgreSQL.
- The tool only lists physical USB transports; Wi-Fi debugging is not used.
- APK installation uses `adb install -r`. It does not uninstall an existing app or erase app data. Android will reject an update if the existing package has a different signing certificate; the tool does not bypass that check.
- The computer needs Android SDK Platform-Tools (`adb.exe`) and SDK Build-Tools (`aapt.exe`) available through `ANDROID_SDK_ROOT`, `ANDROID_HOME`, the standard local SDK folder, or PATH.
- USB debugging must be authorized on the phone. The utility does not root the device or enable debugging without the user's approval.

## Important functional limitation

This is the local-trial APK, not a production-signed mobile release. It provides the USB connection to the PC API and can verify API reachability. The METRA first-administrator provisioning workflow is still incomplete; the current API reports `canCreateAdministrator=false`. Until that is implemented and approved, authenticated operational use remains gated even though installation and transport connectivity work.

## Acceptance status

The Windows GUI utility, PowerShell parser/security checks, APK packaging and clean-machine PC install test are subject to the current PR CI. A completed CI result is not a physical-phone acceptance test. Final acceptance still requires installing this exact APK on a physical API 21+ device with USB debugging authorized, confirming the reverse tunnel, and verifying an authenticated METRA workflow after first-administrator provisioning is implemented.
