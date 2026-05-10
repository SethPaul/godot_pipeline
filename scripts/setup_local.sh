#!/usr/bin/env bash
#
# Local user-mode bootstrap aligning a workstation with the Claude Code on
# the web environment (scripts/setup_env.sh) WITHOUT requiring root.
#
#   - Godot 4.6.2 -> ~/.local/bin/godot
#   - Export templates -> ~/.local/share/godot/export_templates/4.6.2.stable/
#   - Editor settings -> ~/.config/godot/editor_settings-4.tres
#   - Reference repos -> ~/refs/ (mirrors the web env's /opt/refs/)
#
# Android SDK and debug keystore are NOT installed locally -- those live in
# the godot-ci docker image (used by scripts/local_ci.sh) so the local
# checkout doesn't need them. Cloud env installs them to /opt/android-sdk
# under root because that's where it runs as root.
#
# Usage:
#   bash scripts/setup_local.sh
#
# Idempotent. Safe to re-run.

set -euo pipefail

GODOT_VERSION="4.6.2-stable"
GODOT_SHORT="4.6.2"

LOCAL_BIN="${HOME}/.local/bin"
LOCAL_GODOT="${LOCAL_BIN}/godot"
TEMPLATE_DIR="${HOME}/.local/share/godot/export_templates/${GODOT_SHORT}.stable"
EDITOR_SETTINGS="${HOME}/.config/godot/editor_settings-4.tres"
REFS_DIR="${HOME}/refs"

mkdir -p "${LOCAL_BIN}" "${TEMPLATE_DIR}" "${HOME}/.config/godot" "${REFS_DIR}"

echo "==> Checking required system tools (non-fatal)"
# binary -> apt package
declare -A NEEDED=(
  [unzip]=unzip
  [wget]=wget
  [xvfb-run]=xvfb
  [rg]=ripgrep
  [docker]=docker.io
)
for bin in "${!NEEDED[@]}"; do
  if ! command -v "${bin}" >/dev/null 2>&1; then
    echo "    missing: ${bin} (install with: sudo apt-get install ${NEEDED[${bin}]})"
  fi
done

# --- Godot 4.6.2 ------------------------------------------------------------
need_godot=true
if [ -x "${LOCAL_GODOT}" ]; then
  installed_ver="$("${LOCAL_GODOT}" --version 2>&1 | head -1)"
  if [[ "${installed_ver}" == *"${GODOT_SHORT}"* ]]; then
    echo "==> godot already at ${installed_ver}"
    need_godot=false
  else
    echo "==> godot at ${LOCAL_GODOT} is ${installed_ver}, replacing with ${GODOT_VERSION}"
  fi
fi
if ${need_godot}; then
  echo "==> Installing Godot ${GODOT_VERSION} -> ${LOCAL_GODOT}"
  tmp="$(mktemp -d)"
  ( cd "${tmp}" && \
    wget -q "https://github.com/godotengine/godot/releases/download/${GODOT_VERSION}/Godot_v${GODOT_VERSION}_linux.x86_64.zip" && \
    unzip -q "Godot_v${GODOT_VERSION}_linux.x86_64.zip" )
  mv "${tmp}/Godot_v${GODOT_VERSION}_linux.x86_64" "${LOCAL_GODOT}"
  chmod +x "${LOCAL_GODOT}"
  rm -rf "${tmp}"
fi

# --- Export templates -------------------------------------------------------
if [ -f "${TEMPLATE_DIR}/android_release.apk" ]; then
  echo "==> Export templates already present at ${TEMPLATE_DIR}"
else
  echo "==> Installing export templates"
  tmp="$(mktemp -d)"
  ( cd "${tmp}" && \
    wget -q "https://github.com/godotengine/godot/releases/download/${GODOT_VERSION}/Godot_v${GODOT_VERSION}_export_templates.tpz" && \
    unzip -q "Godot_v${GODOT_VERSION}_export_templates.tpz" )
  mv "${tmp}/templates"/* "${TEMPLATE_DIR}/"
  rm -rf "${tmp}"
fi

# --- Editor settings (best-effort; only fields meaningful to a local run) ---
if [ ! -f "${EDITOR_SETTINGS}" ]; then
  echo "==> Writing minimal ${EDITOR_SETTINGS}"
  cat > "${EDITOR_SETTINGS}" <<'EOF'
[gd_resource type="EditorSettings" format=3]

[resource]
EOF
fi

# --- Reference repos --------------------------------------------------------
clone_ref() {
  local url="$1"; local name="$2"; local dest="${REFS_DIR}/${name}"
  if [ -d "${dest}/.git" ]; then return 0; fi
  echo "==> Cloning reference: ${name}"
  git clone --depth 1 --quiet "${url}" "${dest}" || echo "    (clone failed, skipping)"
}
clone_ref https://github.com/abarichello/godot-ci.git godot-ci
clone_ref https://github.com/dulvui/godot-android-export.git godot-android-export
clone_ref https://github.com/htdt/godogen.git godogen
clone_ref https://github.com/Donchitos/Claude-Code-Game-Studios.git claude-code-game-studios
clone_ref https://github.com/Randroids-Dojo/Godot-Claude-Skills.git godot-claude-skills

# --- PATH check -------------------------------------------------------------
if [[ ":${PATH}:" != *":${LOCAL_BIN}:"* ]]; then
  echo
  echo "==> NOTE: ${LOCAL_BIN} is not on your PATH."
  echo "    Add this to ~/.bashrc (or equivalent):"
  echo
  echo "        export PATH=\"${LOCAL_BIN}:\$PATH\""
  echo
fi

echo
echo "==> Versions"
"${LOCAL_GODOT}" --version
echo
echo "==> Setup complete."
echo
echo "    For Android export, use docker via scripts/local_ci.sh"
echo "    (the godot-ci:4.6.2 image has the SDK pre-installed)."
echo
echo "    For headless visual smoke test:"
echo "        SCREENSHOT_PATH=/tmp/snake.png SCREENSHOT_AFTER_FRAMES=60 \\"
echo "          xvfb-run -a ${LOCAL_GODOT} --display-driver x11 \\"
echo "            --rendering-driver opengl3 --path . --quit-after 90"
