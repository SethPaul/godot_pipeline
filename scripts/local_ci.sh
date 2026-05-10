#!/usr/bin/env bash
# Local replay of .github/workflows/android.yml inside the same
# barichello/godot-ci:4.6.2 image CI uses. Lets us iterate on the
# Android export without round-tripping to GitHub Actions.
#
# Usage:
#   bash scripts/local_ci.sh
#
# Produces build/game.apk on success. Logs in build/local_ci_*.log.

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
IMAGE="barichello/godot-ci:4.6.2"
GODOT_VERSION="4.6.2"
EXPORT_PRESET="Android"
EXPORT_PATH="build/game.apk"

mkdir -p "${REPO_ROOT}/build"

# Run all CI steps as one shell session inside the container so
# env vars and filesystem state persist across them. /work is the
# bind-mounted project root.
docker run --rm \
  -v "${REPO_ROOT}":/work \
  -w /work \
  -e GODOT_VERSION="${GODOT_VERSION}" \
  -e EXPORT_PRESET="${EXPORT_PRESET}" \
  -e EXPORT_PATH="${EXPORT_PATH}" \
  -e JAVA_HOME=/usr/lib/jvm/java-17-openjdk-amd64 \
  "${IMAGE}" bash -c '
set -uo pipefail

echo "===== 1. Wire Godot config from image ====="
mkdir -p ~/.local/share/godot/export_templates
if [ -d /root/.local/share/godot/export_templates/${GODOT_VERSION}.stable ]; then
  cp -r /root/.local/share/godot/export_templates/${GODOT_VERSION}.stable \
        ~/.local/share/godot/export_templates/${GODOT_VERSION}.stable
fi
mkdir -p ~/.config/godot
cat > ~/.config/godot/editor_settings-4.tres <<EOF
[gd_resource type="EditorSettings" format=3]

[resource]
export/android/android_sdk_path = "/usr/lib/android-sdk"
export/android/java_sdk_path = "/usr/lib/jvm/java-17-openjdk-amd64"
export/android/debug_keystore = "/root/debug.keystore"
export/android/debug_keystore_user = "androiddebugkey"
export/android/debug_keystore_pass = "android"
export/android/force_system_user = false
export/android/shutdown_adb_on_exit = true
EOF
godot --version

echo
echo "===== 2. Install Android platform 34 + build-tools 34 ====="
SDKMANAGER=/usr/lib/android-sdk/cmdline-tools/cmdline-tools/bin/sdkmanager
yes | "$SDKMANAGER" --licenses > /dev/null 2>&1 || true
"$SDKMANAGER" "platforms;android-34" "build-tools;34.0.0"
ls -la /usr/lib/android-sdk/build-tools/ /usr/lib/android-sdk/platforms/

echo
echo "===== 3. Install Android gradle build template ====="
mkdir -p android/plugins android/build
unzip -q -o ~/.local/share/godot/export_templates/${GODOT_VERSION}.stable/android_source.zip -d android/build/
touch android/build/.gdignore
echo "${GODOT_VERSION}.stable" > android/.build_version
cat android/.build_version

echo
echo "===== 4. Pre-import in editor mode ====="
timeout 30 godot --headless --path . -e || true

echo
echo "===== 5. Export Android debug APK ====="
mkdir -p build
godot --headless --verbose --export-debug "${EXPORT_PRESET}" "${EXPORT_PATH}" \
  > /work/build/local_ci_export.log 2>&1 || true
echo "--- last 60 lines of export log ---"
tail -60 /work/build/local_ci_export.log

if grep -qE "ERROR: (Cannot export|Project export for preset \".+\" failed)" /work/build/local_ci_export.log; then
  echo
  echo "FAIL: real export ERROR found in log"
  exit 1
fi
if [ ! -s "${EXPORT_PATH}" ]; then
  echo
  echo "FAIL: APK missing or empty at ${EXPORT_PATH}"
  exit 1
fi
ls -la "${EXPORT_PATH}"
echo
echo "OK: APK built"
'
