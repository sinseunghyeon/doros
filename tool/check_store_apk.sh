#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APK="${1:-$ROOT/build/app/outputs/flutter-apk/app-store-debug.apk}"

if [ ! -f "$APK" ]; then
  echo "ERROR: APK not found: $APK" >&2
  exit 1
fi

# Find aapt2 or aapt
AAPT=""
if [ -n "${ANDROID_HOME:-}" ]; then
  AAPT=$(find "$ANDROID_HOME/build-tools" -maxdepth 2 -name "aapt2" 2>/dev/null | sort -V | tail -1 || true)
fi
if [ -z "$AAPT" ] && [ -d "$HOME/Library/Android/sdk/build-tools" ]; then
  AAPT=$(find "$HOME/Library/Android/sdk/build-tools" -maxdepth 2 -name "aapt2" 2>/dev/null | sort -V | tail -1 || true)
fi

TMPDIR_CHECK=$(mktemp -d)
trap 'rm -rf "$TMPDIR_CHECK"' EXIT

FAIL=0

echo "Checking store APK: $APK"

if [ -n "$AAPT" ]; then
  PERMS=$("$AAPT" dump permissions "$APK" 2>&1 || true)
  XMLTREE=$("$AAPT" dump xmltree "$APK" --file AndroidManifest.xml 2>&1 || true)
  for token in WRITE_SECURE_SETTINGS NEARBY_WIFI_DEVICES CHANGE_WIFI_MULTICAST_STATE FOREGROUND_SERVICE_CONNECTED_DEVICE RECEIVE_BOOT_COMPLETED PairingService BootReceiver AdbKeepAliveJob WifiAvailableReceiver ShipAdminReceiver io.sentry sentry.dsn; do
    if echo "$PERMS" | grep -q "$token" || echo "$XMLTREE" | grep -q "$token"; then
      echo "FAIL: Forbidden manifest token found: $token" >&2
      FAIL=1
    fi
  done
  PKG=$("$AAPT" dump badging "$APK" 2>&1 | grep -o "package: name='[^']*'" | head -1 || true)
  echo "Manifest $PKG"
  if echo "$PKG" | grep -q "\.crew'"; then
    echo "FAIL: Store APK has .crew package name!" >&2
    FAIL=1
  fi
else
  echo "WARN: aapt2 not found; skipping manifest dump check" >&2
fi

unzip -q -o "$APK" "classes*.dex" -d "$TMPDIR_CHECK"
DEX_STRINGS=$(strings "$TMPDIR_CHECK"/classes*.dex)

for sym in \
  "io/github/muntashirakon/adb" \
  "org/lsposed/hiddenapibypass" \
  "org/conscrypt" \
  "com/sinseunghyeon/doros/AdbPriv" \
  "com/sinseunghyeon/doros/WirelessAdb" \
  "com/sinseunghyeon/doros/PairingService" \
  "com/sinseunghyeon/doros/ShipAdminReceiver" \
  "com/sinseunghyeon/doros/RootPriv" \
  "com/sinseunghyeon/doros/ShipTimeController" \
  "com/sinseunghyeon/doros/CrewControlApiImpl" \
  "com/sinseunghyeon/doros/CrewPrefsKt" \
  "com/sinseunghyeon/doros/DebugCommandReceiver" \
  "WRITE_SECURE_SETTINGS" \
  "io/sentry" \
  "SENTRY_DSN" \
  "sentry.dsn" \
  "io.sentry"; do
  if echo "$DEX_STRINGS" | grep -Fq "$sym"; then
    echo "FAIL: Forbidden DEX symbol/string found: $sym" >&2
    FAIL=1
  fi
done

if [ "$FAIL" -ne 0 ]; then
  echo "FAILED: Store APK contains forbidden crew-only or Sentry components." >&2
  exit 1
fi

echo "PASS: Store APK is clean (no ADB, no WRITE_SECURE_SETTINGS, no hiddenapibypass, no PairingService, no Sentry/DSN)."
