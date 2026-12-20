#!/usr/bin/env bash
# Android 5.0 / API 21 launch and secure-storage smoke test.
# Keep this as a real Bash script: the emulator action may execute inline
# script lines independently, which breaks compound shell loops.
set -Eeuo pipefail

APP_ID="org.metra2027.mobile"
ROOT="${GITHUB_WORKSPACE:?GITHUB_WORKSPACE is required}/mobile/metra_mobile"
SECURE_APK="$ROOT/build/api21-artifacts/metra-api21-secure-storage-smoke.apk"
RELEASE_APK="$ROOT/build/api21-artifacts/metra-android-api21-release.apk"

for file in "$SECURE_APK" "$RELEASE_APK"; do
  if [[ ! -s "$file" ]]; then
    echo "Required Android 5 APK is missing or empty: $file" >&2
    exit 2
  fi
done

adb wait-for-device
adb shell getprop sys.boot_completed | grep -q '^1$'
adb logcat -c

echo "Installing Android API 21 secure-storage smoke APK."
adb install -r "$SECURE_APK"
adb shell monkey -p "$APP_ID" 1

secure_ok=false
for attempt in $(seq 1 45); do
  if adb logcat -d | grep -F 'METRA_ANDROID_API21_SECURE_STORAGE_OK' >/dev/null; then
    secure_ok=true
    break
  fi
  if adb logcat -d | grep -F 'METRA_ANDROID_API21_SECURE_STORAGE_FAILED' >/dev/null; then
    echo "Android 5 secure-storage round-trip reported failure." >&2
    adb logcat -d -v time
    exit 1
  fi
  sleep 1
done

if [[ "$secure_ok" != true ]]; then
  echo "Android 5 secure-storage success marker was not observed." >&2
  adb logcat -d -v time
  exit 1
fi

echo "Installing and launching the actual METRA release APK."
adb install -r "$RELEASE_APK"
adb logcat -c
adb shell monkey -p "$APP_ID" 1

app_active=false
for attempt in $(seq 1 45); do
  process_list="$(adb shell ps 2>/dev/null || true)"
  activities="$(adb shell dumpsys activity activities 2>/dev/null || true)"
  if grep -F "$APP_ID" <<<"$process_list" >/dev/null &&
     grep -F "$APP_ID" <<<"$activities" >/dev/null; then
    app_active=true
    break
  fi
  sleep 1
done

if [[ "$app_active" != true ]]; then
  echo "METRA did not remain active in the Android 5 activity stack after launch." >&2
  adb shell pm list packages | grep -F "$APP_ID" || true
  adb shell ps || true
  adb shell dumpsys activity activities || true
  adb shell dumpsys window windows || true
  adb logcat -d -v time || true
  exit 1
fi

echo "METRA_ANDROID_API21_APP_LAUNCH_OK"
