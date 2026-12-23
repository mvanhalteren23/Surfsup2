#!/usr/bin/env bash
# Builds build/DawnPatrol2-<version>.apk. Needs Godot 4.7.2 + export templates and the Android SDK.
# Signed with tools/debug.keystore so every build installs over the last one.
set -euo pipefail
cd "$(dirname "$0")/.."
BT="${ANDROID_BT:-/opt/android/sdk/build-tools/35.0.1}"
VER=$(grep '^version/name' export_presets.cfg | cut -d'"' -f2)
OUT="build/DawnPatrol2-$VER.apk"
mkdir -p build
godot --headless --import >/dev/null 2>&1 || true
godot --headless --export-debug Android build/raw.apk >build/export.log 2>&1
# Godot gives two providers the same authority, which Android refuses to install.
python3 tools/fix_apk_manifest.py build/raw.apk
"$BT/zipalign" -f -p 16384 build/raw.apk "$OUT" 2>/dev/null || "$BT/zipalign" -f -p 4 build/raw.apk "$OUT"
"$BT/apksigner" sign --ks tools/debug.keystore --ks-pass pass:android --key-pass pass:android "$OUT" 2>/dev/null
"$BT/apksigner" verify "$OUT" 2>/dev/null
"$BT/zipalign" -c -p 4 "$OUT" && rm -f build/raw.apk* && ls -la "$OUT"
