#!/usr/bin/env bash
#
# Render the game once, save a screenshot, exit. Use this whenever you
# need to see what the user would see on the phone — much cheaper than
# building/sideloading an APK.
#
# Usage:
#   bash scripts/visual_check.sh                     # /tmp/snake.png, 60 frames
#   bash scripts/visual_check.sh out.png             # custom path, 60 frames
#   bash scripts/visual_check.sh out.png 120         # custom path + frames
#
# Implementation: relies on scripts/screenshot.gd (an autoload registered
# in project.godot that captures get_viewport().get_texture() after N
# frames when SCREENSHOT_PATH is set). Needs xvfb so Godot has a
# rendering target — `--headless` disables rendering entirely.

set -uo pipefail

OUT="${1:-/tmp/snake.png}"
FRAMES="${2:-60}"
QUIT_AFTER=$((FRAMES + 30))  # give the save a buffer before shutdown

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "${REPO_ROOT}"

if ! command -v xvfb-run >/dev/null 2>&1; then
  echo "!! xvfb-run not found — install with:"
  echo "     apt-get install xvfb libgl1"
  echo "   or run: bash scripts/preflight.sh  (to see full env state)"
  exit 1
fi
if ! command -v godot >/dev/null 2>&1; then
  echo "!! godot not on PATH — run scripts/setup_env.sh or scripts/setup_local.sh"
  exit 1
fi

mkdir -p "$(dirname "${OUT}")"

echo "==> render -> ${OUT} (capture at frame ${FRAMES})"
SCREENSHOT_PATH="${OUT}" \
SCREENSHOT_AFTER_FRAMES="${FRAMES}" \
xvfb-run -a godot --display-driver x11 --rendering-driver opengl3 \
  --path . --quit-after "${QUIT_AFTER}" 2>&1 | grep -E '\[screenshot\]|ERROR|SCRIPT' || true

if [ ! -s "${OUT}" ]; then
  echo "!! no PNG produced at ${OUT}"
  exit 1
fi
echo "==> saved ${OUT} ($(stat -c %s "${OUT}") bytes)"
