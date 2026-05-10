#!/usr/bin/env bash
#
# Capability probe. Run at the start of any session (web env or local
# CLI) to see what the environment can actually do BEFORE forming a
# plan that depends on it.
#
# Always exits 0 — informational, not a gate. Pair with `set +e` if
# sourced.
#
# Usage:
#   bash scripts/preflight.sh

set -uo pipefail

GREEN=$'\033[32m'
RED=$'\033[31m'
DIM=$'\033[2m'
RESET=$'\033[0m'

ANDROID_HOME="${ANDROID_HOME:-/opt/android-sdk}"
GODOT_SHORT="4.6.2"
DL_GOOGLE_PROBE="https://dl.google.com/android/repository/repository2-1.xml"
GITHUB_PROBE="https://api.github.com"

ok()    { printf "  %s✓%s  %-32s %s\n" "${GREEN}" "${RESET}" "$1" "${DIM}${2:-}${RESET}"; }
miss()  { printf "  %s✗%s  %-32s %s\n" "${RED}"   "${RESET}" "$1" "${DIM}${2:-}${RESET}"; }

echo "==> Preflight: capability probe"
echo

# ---- toolchain -------------------------------------------------------------
if command -v godot >/dev/null 2>&1; then
  ver="$(godot --version 2>&1 | head -1)"
  if [[ "${ver}" == *"${GODOT_SHORT}"* ]]; then
    ok "godot ${GODOT_SHORT}"      "$(command -v godot)"
  else
    miss "godot ${GODOT_SHORT}"    "found ${ver} (wrong version)"
  fi
else
  miss "godot ${GODOT_SHORT}"      "install: scripts/setup_env.sh or scripts/setup_local.sh"
fi

if command -v xvfb-run >/dev/null 2>&1; then
  ok "xvfb-run"                    "needed for visual_check.sh"
else
  miss "xvfb-run"                  "install: apt-get install xvfb libgl1"
fi

if command -v java >/dev/null 2>&1; then
  jver="$(java -version 2>&1 | head -1)"
  ok "java"                        "${jver}"
else
  miss "java"                      "install: apt-get install openjdk-21-jdk-headless"
fi

# ---- docker (cloud sandbox: never available) -------------------------------
if command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1; then
  ok "docker daemon"               "$(docker --version 2>&1 | head -1)"
else
  miss "docker daemon"             "expected absent in web env; CLI scripts/local_ci.sh needs it"
fi

# ---- network egress --------------------------------------------------------
if curl -sSf --max-time 5 -o /dev/null "${GITHUB_PROBE}"; then
  ok "github.com egress"
else
  miss "github.com egress"         "should always work; check network policy"
fi

if curl -sSf --max-time 5 -o /dev/null "${DL_GOOGLE_PROBE}"; then
  ok "dl.google.com egress"        "Android SDK install will work"
else
  miss "dl.google.com egress"      "add to env allowlist for local APK export"
fi

# ---- Android SDK -----------------------------------------------------------
if [ -d "${ANDROID_HOME}/platforms/android-35" ]; then
  ok "Android SDK"                 "${ANDROID_HOME}"
else
  miss "Android SDK"               "${ANDROID_HOME} (needs platforms/android-35 + build-tools 35.0.0)"
fi

# NDK is optional in setup_env.sh (WITH_NDK=1). Local APK export needs it.
if find "${ANDROID_HOME}/ndk" -maxdepth 1 -mindepth 1 -type d 2>/dev/null | grep -q .; then
  ok "Android NDK"                 "$(ls "${ANDROID_HOME}/ndk" | head -1)"
else
  miss "Android NDK"               "opt-in: WITH_NDK=1 bash scripts/setup_env.sh (needed for local APK)"
fi

if [ -f /root/debug.keystore ] || [ -f "${HOME}/debug.keystore" ]; then
  ok "debug.keystore"
else
  miss "debug.keystore"            "needed for signed APK exports"
fi

# ---- repo state ------------------------------------------------------------
REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
if [ -d "${REPO_ROOT}/addons/gdUnit4" ]; then
  ok "GdUnit4 addon"               "addons/gdUnit4 vendored"
else
  miss "GdUnit4 addon"             "expected at addons/gdUnit4"
fi

if [ -d "/opt/refs/godot-ci" ]; then
  ok "/opt/refs/godot-ci"          "prior-art ref available for grep"
elif [ -d "${HOME}/refs/godot-ci" ]; then
  ok "~/refs/godot-ci"             "prior-art ref available for grep (user-mode)"
else
  miss "godot-ci reference"        "neither /opt/refs nor ~/refs has it"
fi

# ---- summary ---------------------------------------------------------------
echo
echo "==> What this means for this session"
echo

# Compute capability summary.
HAVE_GODOT=$(command -v godot >/dev/null 2>&1 && echo 1 || echo 0)
HAVE_XVFB=$(command -v xvfb-run >/dev/null 2>&1 && echo 1 || echo 0)
HAVE_SDK=$([ -d "${ANDROID_HOME}/platforms/android-35" ] && echo 1 || echo 0)
HAVE_NDK=$(find "${ANDROID_HOME}/ndk" -maxdepth 1 -mindepth 1 -type d 2>/dev/null | grep -q . && echo 1 || echo 0)
HAVE_KEYSTORE=$( { [ -f /root/debug.keystore ] || [ -f "${HOME}/debug.keystore" ]; } && echo 1 || echo 0)

if [ "${HAVE_GODOT}" = "1" ]; then
  echo "  ✓ Edit code, run GdUnit4 tests, run scripts/smoke_test.sh"
fi
if [ "${HAVE_GODOT}" = "1" ] && [ "${HAVE_XVFB}" = "1" ]; then
  echo "  ✓ Visual check via scripts/visual_check.sh (renders + saves PNG)"
fi
if [ "${HAVE_GODOT}" = "1" ] && [ "${HAVE_SDK}" = "1" ] && [ "${HAVE_NDK}" = "1" ] && [ "${HAVE_KEYSTORE}" = "1" ]; then
  echo "  ✓ Local APK export (no need to wait on CI)"
elif [ "${HAVE_GODOT}" = "1" ]; then
  echo "  ✗ Local APK export will FAIL — push and let CI build it instead"
  if [ "${HAVE_SDK}" = "1" ] && [ "${HAVE_NDK}" = "0" ]; then
    echo "    (SDK present, NDK missing — re-run setup_env.sh with WITH_NDK=1)"
  fi
fi
echo

exit 0
