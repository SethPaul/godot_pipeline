# godot_pipeline

Reference scaffold for our mobile-first Godot 4.6 workflow, driven from
Claude Code on the web and the Claude mobile app, ending with an
installable APK on a Pixel 8.

The game shipped here is intentionally minimal: **classic Snake** with
an on-screen D-pad. It exists to exercise the pipeline end-to-end
(scene + script + GdUnit4 tests + Android export + auto-published
GitHub Release). To start a new game, copy the pipeline files
(`scripts/`, `.github/`, `.claude/`, `addons/gdUnit4/`, `project.godot`,
`export_presets.cfg`, `.gitignore`) into a fresh repo and replace the
snake scene/scripts/tests.

See [CLAUDE.md](./CLAUDE.md) for the full design + workflow doc.

## Install on Pixel 8

1. On your Pixel, open
   `https://github.com/SethPaul/godot_pipeline/releases/tag/latest`
   in Chrome.
2. Tap the `game.apk` asset to download.
3. The first time only, accept Chrome's prompt to allow installing
   unknown apps from Chrome (Settings → Special app access → Install
   unknown apps → Chrome → Allow).
4. Open the APK from the download notification. Tap **Install**.
5. Open the new `godot_pipeline` app.

To update later: do steps 1–2 and 4. The new APK replaces the old one
in place.

## Dev quickstart (cloud session)

One-time per environment snapshot (~weekly), or on a fresh Ubuntu host:

```bash
bash scripts/setup_env.sh
```

Build + smoke-test the project locally:

```bash
mkdir -p build
godot --headless --export-debug "Android" build/game.apk
bash scripts/smoke_test.sh
```

Then commit and push to `main`. GitHub Actions takes ~3–5 minutes to
produce the new Release.

## Run tests

```bash
godot --headless --path . \
  -s res://addons/gdUnit4/bin/GdUnitCmdTool.gd \
  -a res://tests --ignoreHeadlessMode
```
