#!/bin/bash
#
# Startup gate. Two-part:
#
#   1. Project gate:  godot --headless boots the project, runs ~2 seconds
#                     of frames, and exits. Stderr is scraped for error
#                     markers, regardless of engine exit code.
#                     (Godot headless is known to return non-zero on clean
#                     shutdown — see issues #118354 and #83449.)
#
#   2. APK gate:      build/game.apk (if present) is structurally checked
#                     with `aapt dump badging`, which fails on bad
#                     manifests, signing issues, or missing metadata.
#                     Skipped with a warning if no APK exists yet — the
#                     CI workflow always builds one before invoking us.
#
# Exits 0 only if both pass.

set -uo pipefail

PROJECT_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "${PROJECT_ROOT}"

ERR_LOG="smoke.err"
OUT_LOG="smoke.out"
IMPORT_ERR="smoke.import.err"
QUIT_AFTER_FRAMES="${QUIT_AFTER_FRAMES:-120}"  # ~2 s @ 60fps

# Truncate logs from any prior run so we don't grep stale errors.
: > "${ERR_LOG}"
: > "${OUT_LOG}"
: > "${IMPORT_ERR}"

# Importing once first ensures class_name registrations are written to
# .godot/global_script_class_cache.cfg. Without this, a fresh checkout
# fails the startup gate with "Could not find type X in the current
# scope." See godotengine/godot#83449.
#
# Import output goes to a SEPARATE log because Godot prints ERROR: lines
# for non-fatal stuff during scanning (e.g. cached UID mismatches on a
# fresh checkout) that we don't want to fail the gate on.
echo "==> Pre-importing project (registers class_name entries)"
godot --headless --path . --import --quit \
  > "${OUT_LOG}" 2> "${IMPORT_ERR}" \
  || true

echo "==> Startup gate: godot --headless --quit-after ${QUIT_AFTER_FRAMES}"
godot --headless --path . --quit-after "${QUIT_AFTER_FRAMES}" \
  >> "${OUT_LOG}" 2> "${ERR_LOG}" \
  || true   # ignore exit code by design

# Error markers that mean the project is actually broken. We deliberately
# do NOT match plain "ERROR" anywhere — the engine prints benign cleanup
# warnings on exit (e.g. about resource leaks in headless mode).
PATTERNS='SCRIPT ERROR|^ERROR: |USER ERROR|leaked instance|Failed loading scene|Failed loading resource|Parse Error'

if grep -E "${PATTERNS}" "${ERR_LOG}"; then
  echo
  echo "!! Startup gate FAILED. Full stderr below:"
  echo "----"
  cat "${ERR_LOG}"
  echo "----"
  exit 1
fi
echo "    ok"

# --- APK gate -------------------------------------------------------------
APK="build/game.apk"
if [ -f "${APK}" ]; then
  echo "==> APK gate: aapt dump badging ${APK}"
  if ! command -v aapt >/dev/null 2>&1; then
    echo "    aapt not on PATH; trying \$ANDROID_HOME/build-tools..."
    AAPT="$(find "${ANDROID_HOME:-/opt/android-sdk}/build-tools" \
      -maxdepth 2 -name aapt 2>/dev/null | sort | tail -1)"
    if [ -z "${AAPT}" ] || [ ! -x "${AAPT}" ]; then
      echo "!! aapt not found anywhere — cannot validate APK structure"
      exit 1
    fi
  else
    AAPT="$(command -v aapt)"
  fi
  # Capture aapt output to a variable first, then grep. Avoids the
  # pipefail+grep-q SIGPIPE pitfall where grep exits at the first match,
  # aapt gets SIGPIPE on subsequent writes (exit 141), and pipefail
  # propagates that as a "failure" even though the match was found.
  AAPT_OUT="$("${AAPT}" dump badging "${APK}" 2>&1)"
  if ! grep -q "^package: name=" <<<"${AAPT_OUT}"; then
    echo "!! APK gate FAILED. Full aapt output:"
    echo "${AAPT_OUT}"
    exit 1
  fi
  echo "    ok"
else
  echo "==> APK gate: SKIPPED (${APK} not built; run godot --export-debug first)"
fi

echo
echo "==> Smoke test PASSED."
