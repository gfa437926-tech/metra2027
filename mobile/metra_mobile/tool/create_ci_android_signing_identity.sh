#!/usr/bin/env bash
# Create a disposable signing identity for CI validation artifacts only.
# This key is random per runner and must never be used for a production release.
set -euo pipefail

: "$RUNNER_TEMP"
: "$GITHUB_ENV"

KEYSTORE="$RUNNER_TEMP/metra-ci-only-$GITHUB_RUN_ID-$GITHUB_RUN_ATTEMPT.jks"
PASSWORD="$(openssl rand -hex 32)"
ALIAS="metra-ci-only"

echo "::add-mask::$PASSWORD"
keytool -genkeypair -noprompt \\
  -alias "$ALIAS" \\
  -keyalg RSA \\
  -keysize 2048 \\
  -validity 30 \\
  -storetype JKS \\
  -keystore "$KEYSTORE" \\
  -storepass "$PASSWORD" \\
  -keypass "$PASSWORD" \\
  -dname "CN=METRA CI Temporary, OU=Validation, O=METRA, C=SY" >/dev/null 2>&1
chmod 600 "$KEYSTORE"

{
  echo "METRA_ANDROID_SIGNING_STORE_FILE=$KEYSTORE"
  echo "METRA_ANDROID_SIGNING_STORE_PASSWORD=$PASSWORD"
  echo "METRA_ANDROID_SIGNING_KEY_ALIAS=$ALIAS"
  echo "METRA_ANDROID_SIGNING_KEY_PASSWORD=$PASSWORD"
  echo "METRA_ANDROID_SIGNING_STORE_TYPE=JKS"
} >> "$GITHUB_ENV"

unset PASSWORD
printf '%s\\n' "Created a disposable CI-only Android signing identity; it is not a production key."
