#!/usr/bin/env bash
# One-time setup: creates a permanent Android signing key and stores it as
# GitHub Actions secrets, so every CI build is signed with the same key and
# users can update the app without uninstalling.
#
# Requirements: JDK (keytool) and the GitHub CLI (gh auth login).
# Usage: scripts/setup-signing.sh [owner/repo]
set -euo pipefail

REPO="${1:-}"
REPO_ARG=()
[ -n "$REPO" ] && REPO_ARG=(--repo "$REPO")

KEYSTORE="salat-tracker-release.jks"
ALIAS="salattracker"

if [ -f "$KEYSTORE" ]; then
  echo "Using existing $KEYSTORE"
else
  read -rsp "Choose a keystore password (min 6 chars): " PASS; echo
  keytool -genkeypair -v -keystore "$KEYSTORE" -storetype JKS -alias "$ALIAS" \
    -keyalg RSA -keysize 2048 -validity 10000 -storepass "$PASS" -keypass "$PASS" \
    -dname "CN=Salat Tracker, O=Salat Tracker, C=US"
fi
[ -z "${PASS:-}" ] && { read -rsp "Keystore password: " PASS; echo; }

base64 < "$KEYSTORE" | tr -d '\n' | gh secret set ANDROID_KEYSTORE_BASE64 "${REPO_ARG[@]}"
printf '%s' "$PASS"  | gh secret set ANDROID_KEYSTORE_PASSWORD "${REPO_ARG[@]}"
printf '%s' "$ALIAS" | gh secret set ANDROID_KEY_ALIAS "${REPO_ARG[@]}"
printf '%s' "$PASS"  | gh secret set ANDROID_KEY_PASSWORD "${REPO_ARG[@]}"

echo
echo "Done. Secrets saved to GitHub."
echo "IMPORTANT: back up $KEYSTORE and its password somewhere safe and never commit it."
