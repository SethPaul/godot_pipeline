#!/bin/bash
#
# Environment bootstrap for Godot 4.6.x mobile game development.
#
# Two ways to run this:
#   1. Paste into the Claude Code on the web env's "Setup script" field. It
#      runs once per snapshot (~weekly). Output is cached, subsequent
#      sessions start with everything ready.
#   2. Run manually inside any Ubuntu 24.04 root shell:
#         bash scripts/setup_env.sh
#
# Idempotent — safe to re-run. Each section short-circuits if its target
# is already in place.
#
# Why this script is structured the way it is: Claude Code on the web
# enforces a hard ~5-minute timeout on the setup phase. The previous
# serial version ran apt → godot → templates (~800MB) → Android SDK
# (~1.3GB) → ref clones, blew the budget, got SIGTERMed at 5:00, and
# left nothing on disk. The snapshot then cached the empty state and
# every subsequent session started godot-less.
#
# Fix:
#   - Run the four big downloads in parallel (wget for godot, templates,
#     Android SDK, and ref clones are I/O-bound and don't contend).
#   - Wrap each download in `timeout 240` so a single hung mirror can't
#     burn the whole budget for the others.
#   - Make the Android NDK (the largest single download, ~1GB) opt-in
#     via WITH_NDK=1. CLAUDE.md already classifies local APK export as
#     "fall back to CI when ✗", so the default path doesn't need it.
#   - Each parallel step writes to its own log under /tmp/setup_env.*.log
#     for post-mortem.

set -uo pipefail

# All step functions run inside `bash -c` subshells via `timeout` (which
# requires an external command, not a shell function). `bash -c` does
# not inherit non-exported shell variables, so every constant the step
# functions read must be `export`ed. Forgetting this once silently
# substituted empty strings into URLs and paths during development.
export GODOT_VERSION="4.6.2-stable"
export GODOT_SHORT="4.6.2"           # used in template dir name: 4.6.2.stable
export ANDROID_BUILD_TOOLS="35.0.0"  # verify against Godot 4.6 release notes
export ANDROID_PLATFORM="android-35" # Godot 4.6 targets API 35 by default
export ANDROID_NDK="23.2.8568313"    # verify against Godot 4.6 release notes
export ANDROID_HOME="/opt/android-sdk"

# Per-step timeout (seconds). Generous enough for the slowest expected
# download on the cloud VM, tight enough that a hung mirror can't blow
# the platform's 5-minute setup budget.
export STEP_TIMEOUT="${STEP_TIMEOUT:-240}"

# Set WITH_NDK=1 to install the Android NDK too (~1GB extra, ~3min).
# Required for local APK export. Skipped by default — CI handles APKs.
export WITH_NDK="${WITH_NDK:-0}"

export LOG_DIR="/tmp"

# ---------------------------------------------------------------------------
# apt packages — foreground, fast (<60s on a fresh image, ~1s when cached).
#
# Why timeouts here: the cloud env's network policy blocks
# archive.ubuntu.com for at least some sessions (TCP connect just hangs).
# Without timeouts, `apt-get update` can sit forever and burn the whole
# 5-minute setup budget. We cap update at 60s and install at 90s, set
# explicit per-request HTTP timeouts, and treat any failure as a
# warning — most packages are already in the base image, so missing an
# update doesn't necessarily mean missing packages.
# ---------------------------------------------------------------------------
APT_PKGS=(unzip wget openjdk-21-jdk-headless ca-certificates git ripgrep \
          xvfb libgl1 curl)
APT_OPTS=(-o "Acquire::http::Timeout=10" -o "Acquire::https::Timeout=10" \
          -o "Acquire::Retries=1")

# Only check / install packages that aren't already present. Saves the
# common case from touching the network at all.
missing_pkgs=()
for pkg in "${APT_PKGS[@]}"; do
  if ! dpkg -s "${pkg}" >/dev/null 2>&1; then
    missing_pkgs+=("${pkg}")
  fi
done

if [ "${#missing_pkgs[@]}" -eq 0 ]; then
  echo "==> apt packages: all present, skipping"
else
  echo "==> apt packages: installing ${missing_pkgs[*]}"
  timeout 60 apt-get update -qq "${APT_OPTS[@]}" \
    || echo "    (apt-get update timed out or failed, continuing with cached index)"
  timeout 90 apt-get install -y -qq "${APT_OPTS[@]}" "${missing_pkgs[@]}" \
    || echo "    (apt-get install timed out or failed; missing packages may degrade visual_check.sh)"
fi

# ---------------------------------------------------------------------------
# Step functions. Each:
#   - is idempotent
#   - logs to ${LOG_DIR}/setup_env.<name>.log
#   - is wrapped in `timeout ${STEP_TIMEOUT}` at the call site
#   - exits non-zero on failure (parent collects via wait)
# ---------------------------------------------------------------------------

step_godot() {
  set -e
  exec >> "${LOG_DIR}/setup_env.godot.log" 2>&1
  if command -v godot >/dev/null 2>&1; then
    echo "godot already installed: $(godot --version 2>&1 | head -1)"
    return 0
  fi
  echo "Installing Godot ${GODOT_VERSION}"
  mkdir -p /opt/godot
  cd /opt/godot
  wget -q "https://github.com/godotengine/godot/releases/download/${GODOT_VERSION}/Godot_v${GODOT_VERSION}_linux.x86_64.zip"
  unzip -q -o "Godot_v${GODOT_VERSION}_linux.x86_64.zip"
  mv -f "Godot_v${GODOT_VERSION}_linux.x86_64" /usr/local/bin/godot
  chmod +x /usr/local/bin/godot
  rm -f "Godot_v${GODOT_VERSION}_linux.x86_64.zip"
  /usr/local/bin/godot --version
}

step_templates() {
  set -e
  exec >> "${LOG_DIR}/setup_env.templates.log" 2>&1
  local template_dir="${HOME}/.local/share/godot/export_templates/${GODOT_SHORT}.stable"
  if [ -f "${template_dir}/android_release.apk" ]; then
    echo "templates already present at ${template_dir}"
    return 0
  fi
  echo "Installing export templates"
  mkdir -p "${template_dir}"
  local tpz="/tmp/Godot_v${GODOT_VERSION}_export_templates.tpz"
  wget -q -O "${tpz}" "https://github.com/godotengine/godot/releases/download/${GODOT_VERSION}/Godot_v${GODOT_VERSION}_export_templates.tpz"
  rm -rf /tmp/templates
  mkdir -p /tmp/templates
  unzip -q -o "${tpz}" -d /tmp/templates
  mv -f /tmp/templates/templates/* "${template_dir}/"
  rm -f "${tpz}"
  rm -rf /tmp/templates
}

# Android SDK (platform-tools + platforms + build-tools). NDK only when
# WITH_NDK=1 — it dominates the install time.
step_android_sdk() {
  set -e
  exec >> "${LOG_DIR}/setup_env.android_sdk.log" 2>&1
  local need_install=0
  if [ ! -d "${ANDROID_HOME}/platforms/${ANDROID_PLATFORM}" ] \
     || [ ! -d "${ANDROID_HOME}/build-tools/${ANDROID_BUILD_TOOLS}" ]; then
    need_install=1
  fi
  if [ "${WITH_NDK}" = "1" ] && [ ! -d "${ANDROID_HOME}/ndk/${ANDROID_NDK}" ]; then
    need_install=1
  fi
  if [ "${need_install}" -eq 0 ]; then
    echo "Android SDK already present at ${ANDROID_HOME}"
    return 0
  fi
  echo "Installing Android SDK (WITH_NDK=${WITH_NDK})"
  mkdir -p "${ANDROID_HOME}/cmdline-tools"
  cd "${ANDROID_HOME}/cmdline-tools"
  if [ ! -d "latest" ]; then
    wget -q https://dl.google.com/android/repository/commandlinetools-linux-11076708_latest.zip
    unzip -q -o commandlinetools-linux-11076708_latest.zip
    mv -f cmdline-tools latest
    rm -f commandlinetools-linux-11076708_latest.zip
  fi
  export PATH="${ANDROID_HOME}/cmdline-tools/latest/bin:${ANDROID_HOME}/platform-tools:${PATH}"
  yes | sdkmanager --licenses >/dev/null
  local pkgs=(
    "platform-tools"
    "platforms;${ANDROID_PLATFORM}"
    "build-tools;${ANDROID_BUILD_TOOLS}"
  )
  if [ "${WITH_NDK}" = "1" ]; then
    pkgs+=("ndk;${ANDROID_NDK}")
  fi
  sdkmanager --install "${pkgs[@]}" >/dev/null
}

step_refs() {
  exec >> "${LOG_DIR}/setup_env.refs.log" 2>&1
  local refs_dir="/opt/refs"
  mkdir -p "${refs_dir}"
  local repos=(
    "https://github.com/abarichello/godot-ci.git godot-ci"
    "https://github.com/dulvui/godot-android-export.git godot-android-export"
    "https://github.com/htdt/godogen.git godogen"
    "https://github.com/Donchitos/Claude-Code-Game-Studios.git claude-code-game-studios"
    "https://github.com/Randroids-Dojo/Godot-Claude-Skills.git godot-claude-skills"
  )
  # Best-effort: don't `set -e` here — a single failed clone shouldn't
  # fail the whole step, since references are nice-to-have.
  for entry in "${repos[@]}"; do
    # shellcheck disable=SC2086
    set -- ${entry}
    local url="$1" name="$2" dest="${refs_dir}/$2"
    if [ -d "${dest}/.git" ]; then
      echo "ref already cloned: ${name}"
      continue
    fi
    echo "cloning ref: ${name}"
    git clone --depth 1 --quiet "${url}" "${dest}" || echo "    (clone failed: ${name})"
  done
}

# ---------------------------------------------------------------------------
# Run the four big steps in parallel, each timeout-wrapped. Collect
# results and report.
# ---------------------------------------------------------------------------
run_parallel() {
  local -a names=("$@")
  local -a pids=()
  for name in "${names[@]}"; do
    timeout "${STEP_TIMEOUT}" bash -c "$(declare -f "step_${name}"); step_${name}" &
    pids+=("$!")
  done
  local failed=0
  for i in "${!pids[@]}"; do
    local name="${names[$i]}"
    local pid="${pids[$i]}"
    if wait "${pid}"; then
      echo "    [ok]      ${name}"
    else
      local rc=$?
      echo "    [FAILED]  ${name} (exit ${rc}) — see ${LOG_DIR}/setup_env.${name}.log"
      failed=1
    fi
  done
  return ${failed}
}

echo "==> Parallel installs (timeout ${STEP_TIMEOUT}s each): godot, templates, android_sdk, refs"
run_parallel godot templates android_sdk refs
PARALLEL_RC=$?

# ---------------------------------------------------------------------------
# Post-install: keystore + editor settings + bashrc PATH. Cheap.
# ---------------------------------------------------------------------------

if [ "$(id -u)" -eq 0 ]; then
  if [ ! -f /root/debug.keystore ]; then
    echo "==> Generating debug keystore"
    keytool -keyalg RSA -genkeypair -alias androiddebugkey \
      -keypass android -keystore /root/debug.keystore \
      -storepass android -dname "CN=Android Debug,O=Android,C=US" \
      -validity 9999 -deststoretype pkcs12
  else
    echo "==> Debug keystore already exists"
  fi
else
  echo "==> Skipping debug keystore (not running as root; use setup_local.sh)"
fi

mkdir -p "${HOME}/.config/godot"
cat > "${HOME}/.config/godot/editor_settings-4.tres" <<EOF
[gd_resource type="EditorSettings" format=3]

[resource]
export/android/android_sdk_path = "${ANDROID_HOME}"
export/android/debug_keystore = "/root/debug.keystore"
export/android/debug_keystore_user = "androiddebugkey"
export/android/debug_keystore_pass = "android"
EOF

PROFILE_LINE_1="export ANDROID_HOME=${ANDROID_HOME}"
PROFILE_LINE_2="export PATH=\$ANDROID_HOME/cmdline-tools/latest/bin:\$ANDROID_HOME/platform-tools:\$PATH"
if ! grep -qF "${PROFILE_LINE_1}" /root/.bashrc 2>/dev/null; then
  {
    echo ""
    echo "# game_scratch_pad: Android SDK"
    echo "${PROFILE_LINE_1}"
    echo "${PROFILE_LINE_2}"
  } >> /root/.bashrc
fi

echo
echo "==> Versions"
if command -v godot >/dev/null 2>&1; then
  godot --version
else
  echo "godot: NOT INSTALLED (see ${LOG_DIR}/setup_env.godot.log)"
fi
java -version 2>&1 | head -1

if [ -x "$(dirname "$0")/preflight.sh" ]; then
  echo
  bash "$(dirname "$0")/preflight.sh" || true
fi

echo
if [ "${PARALLEL_RC}" -eq 0 ]; then
  echo "==> Setup complete."
else
  echo "==> Setup finished with FAILURES in one or more parallel steps."
  echo "    Inspect logs under ${LOG_DIR}/setup_env.*.log."
  echo "    The script intentionally does NOT exit non-zero so the snapshot"
  echo "    still captures whatever did succeed (e.g. godot binary even if"
  echo "    Android SDK timed out)."
fi
