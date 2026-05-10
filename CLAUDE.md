# CLAUDE.md

## Project

**`godot_pipeline`** is the reference scaffold for our mobile-first
Godot 4.x game development workflow, driven from Claude Code on the web
(claude.ai/code) and the Claude mobile app, targeting Android with
on-device testing on a Pixel 8. The full edit / build / deploy loop
must work without touching a laptop — phone in, APK out.

The game checked in here is a deliberately small **classic Snake** with
on-screen D-pad controls. It exists to exercise the pipeline end-to-end
(scene + script + tests + APK + Release). Spinning up a new game starts
by cloning this repo (or copying the `scripts/`, `.github/`, `.claude/`,
`addons/gdUnit4/`, `project.godot`, `export_presets.cfg`, `.gitignore`
files) and replacing the snake game.

## Owner context (Seth)

- Comfortable with AWS infra (Lambda, OCR pipelines, RabbitMQ / Amazon MQ),
  Twilio Video, and GitHub Actions CI/CD for web apps and APIs.
- New to game-specific build environments. Godot chosen for its CLI-first
  design, broad genre fit, and human-readable scene/config files (good for
  LLM iteration and version control).
- Default team comms channel is Slack.

## Stack decisions

- **Engine:** Godot 4.6.x (currently `4.6.2-stable`). GDScript, not
  Mono/C#. Keeps the toolchain smaller and avoids the mono export
  templates step.
- **Target:** Android (Pixel 8). Web export may be enabled later for
  fast in-browser feedback; not on the critical path.
- **Headless workflow:** Godot CLI exports only. The editor is never
  opened in the cloud environment. Verification happens via `--headless`
  runs plus stderr scraping (and later, screenshot capture).
- **CI:** GitHub Actions using `barichello/godot-ci:4.6.2` Docker image
  as the build container. Debug-signed APK output.
- **Distribution:** **GitHub Releases.** Every green build on `main`
  updates a Release tagged `latest` with the APK attached. No Firebase,
  no Play Console, no extra accounts to register. Sideload on the Pixel
  8 via Chrome → Releases page → tap APK → install.
- **Signing:** Debug keystore for now. Release keystore is deferred until
  the first store-bound build.

## CI gates

Two gates must pass for a Release to publish:

1. **Build gate** — `godot --headless --export-debug "Android"` exits 0
   and produces an APK with a valid manifest (`aapt dump badging` finds
   a `package: name=` line).
2. **Startup gate** — `godot --headless --path . --quit-after 120`
   completes without `SCRIPT ERROR` / `ERROR: ` / `USER ERROR` /
   `leaked instance` markers in stderr. We **do not** rely on the engine
   exit code: Godot headless is known to return non-zero on clean
   shutdown ([#118354](https://github.com/godotengine/godot/issues/118354),
   [#83449](https://github.com/godotengine/godot/issues/83449)). The
   wrapper at `scripts/smoke_test.sh` does the right thing.

Both gates are also run locally before commit:

```bash
bash scripts/smoke_test.sh
```

## Development environment — Claude Code on the web

The cloud VM provides Ubuntu 24.04, OpenJDK 21, Gradle, 4 vCPU, 16 GB
RAM, ~30 GB disk. Custom base images aren't supported, so dependencies
are installed via the environment's **setup script**, which is
snapshot-cached for ~7 days.

Network access level: **Trusted** is sufficient. The default allowlist
covers `developer.android.com`, Google Maven, Gradle services, npm/PyPI,
Docker Hub, and GitHub.

The setup script is committed to the repo at `scripts/setup_env.sh` so
it's reviewable and versioned. Paste its contents into the env's setup
field, or run it manually with `bash scripts/setup_env.sh`. It's
idempotent. It installs:

- Godot 4.6.2 binary, export templates, debug keystore
- `xvfb` + `libgl1` (so `scripts/visual_check.sh` can render
  screenshots — Godot's `--headless` disables rendering, but xvfb
  gives it a virtual display)
- Android SDK (platforms + build-tools, no NDK by default) at
  `/opt/android-sdk` (**requires `dl.google.com` on the env's network
  allowlist** — not present in the default Trusted level; add it via
  the env config).
- Shallow clones of the prior-art repos (see "Prior art" below) into
  `/opt/refs/` so we can `rg` them when stuck.

The four big downloads (godot binary, export templates, Android SDK,
ref repos) run **in parallel**, each timeout-wrapped, so the script
fits inside the platform's hard ~5-minute setup-phase budget. The
Android NDK (~1GB, the heaviest piece) is opt-in via
`WITH_NDK=1 bash scripts/setup_env.sh` — required for **local** APK
export but not for CI builds. Without NDK, local `--export-debug` will
fail; push instead and let CI produce the APK. Per-step logs land in
`/tmp/setup_env.<step>.log` for post-mortem.

### Web env capability matrix

Run `bash scripts/preflight.sh` at the start of every session to see
the live state. Expected steady state once the env is configured:

| Capability | Status | Notes |
|---|---|---|
| Edit code, run GdUnit4 tests | ✓ | core inner loop |
| `scripts/smoke_test.sh` | ✓ | startup gate, no APK needed |
| `scripts/visual_check.sh` (render → PNG) | ✓ | needs xvfb (installed by setup_env.sh) |
| Local APK export | ✓ if `dl.google.com` allowed AND `WITH_NDK=1` setup; ✗ otherwise | fall back to CI when ✗ |
| Docker daemon | ✗ | not available in the cloud VM; `scripts/local_ci.sh` is workstation-only |
| Sideload APK to phone | ✗ | use the GitHub Releases page on the phone's browser |
| GitHub Actions CI | ✓ | watch logs from web; APK auto-publishes to the `latest` release on push |

## Repository layout

```
.
├── CLAUDE.md                   # this file
├── README.md                   # how to install on the Pixel 8 + dev quickstart
├── LICENSE
├── .gitignore
├── .claude/
│   └── settings.json           # tool permission allowlist
├── project.godot
├── export_presets.cfg          # committed; CI reads this
├── icon.svg / icon.svg.import
├── scenes/
│   └── snake_game.tscn         # the game scene (grid, HUD, on-screen D-pad)
├── scripts/
│   ├── setup_env.sh            # cloud / local environment bootstrap
│   ├── setup_local.sh          # workstation user-mode bootstrap
│   ├── smoke_test.sh           # the startup + APK gate
│   ├── preflight.sh            # session-start capability probe
│   ├── visual_check.sh         # xvfb render → /tmp/snake.png
│   ├── screenshot.gd           # autoload helper for visual_check.sh
│   ├── local_ci.sh             # docker replay of the CI workflow (workstation-only)
│   ├── snake.gd                # pure snake state (head, segments, step/grow)
│   ├── snake_game.gd           # scene controller (tick timer, render, score)
│   ├── apple.gd                # apple placement + golden-apple variant
│   └── touch_dpad.gd           # on-screen D-pad input
├── addons/
│   └── gdUnit4/                # tests framework (vendored)
├── tests/
│   ├── test_snake.gd
│   └── test_apple.gd
├── references/
│   └── INDEX.md                # what we copied from each prior-art repo
└── .github/
    └── workflows/
        └── android.yml         # build + smoke gate + Release
```

## CI/CD outline

`.github/workflows/android.yml`, on push to `main` / `claude/**` and on
`workflow_dispatch`:

1. Checkout.
2. Run inside `barichello/godot-ci:4.6.2` container.
3. Move pre-installed export templates into the expected location.
4. Materialize `editor_settings-4.tres` with the SDK path and the debug
   keystore the image already provides.
5. `godot --headless --export-debug "Android" build/game.apk`.
6. `bash scripts/smoke_test.sh` — startup gate.
7. Run GdUnit4 test suite headless.
8. Upload APK as workflow artifact (always).
9. On `main`: create-or-update GitHub Release tagged `latest` with the
   APK attached, via `softprops/action-gh-release@v2`.

No secrets needed for debug builds. `ANDROID_KEYSTORE_*` secrets stay
deferred until release signing.

## Game design — classic snake

A deliberately small reference game: enough to exercise the full
pipeline (scene + script + tests + APK + sideload) without becoming a
distraction.

- Portrait 1080×1920. Top-half playfield is a fixed grid (1 segment ≈
  60 px). HUD shows score; bottom half holds the on-screen D-pad.
- Snake starts length 4 in the middle of the grid, heading right. A
  `Timer` ticks every ~0.18 s; on tick the snake `step()`s in its
  current heading.
- D-pad buttons set the heading. Reverse-direction presses are ignored
  (no instant self-kill).
- One apple on the grid at a time. Collide with apple → score += 10,
  snake `grow(1)`, new apple placed on a free cell. **Every fifth
  apple is a "golden apple" worth 50** (visual = yellow).
- Self-collision or wall-hit → game over panel. Tap to restart.

## Iteration loop (the steady state)

0. **At session start**, run `bash scripts/preflight.sh`. This prints
   what the environment can and can't do (godot, xvfb, Android SDK,
   docker, network egress) so you don't form a plan that depends on
   missing capabilities.
1. Describe a change in Claude Code on the web (or Claude mobile).
2. Claude edits files. Verification choices, cheapest first:
   - `bash scripts/visual_check.sh` — renders the project under xvfb
     and saves `/tmp/snake.png`. Inspect the PNG to confirm what the
     user sees on the phone (~3 s).
   - `bash scripts/smoke_test.sh` — startup gate + APK gate (~5 s
     without APK, ~10 s with).
   - `godot --headless --path . -s res://addons/gdUnit4/bin/GdUnitCmdTool.gd
     -a res://tests --ignoreHeadlessMode` — full GdUnit4 suite (~1 s).
   - `godot --headless --export-debug "Android" build/game.apk` —
     local APK export (only works if `dl.google.com` is allowed in
     the env config; otherwise this fails and you push to CI instead).
3. Commit, push.
4. GitHub Actions builds + gates + replaces the `latest` Release asset
   (~3-5 minutes). Watch via the Actions tab.
5. On the Pixel 8, reopen the Releases page, reinstall the APK, retest.

`scripts/local_ci.sh` (docker-based replay of the full CI workflow) is
**workstation-only**; the cloud env has no docker daemon. On a
workstation it cuts a CI iteration from ~5 min to ~3 min.

## Testing

- **GdUnit4** for unit and scene tests, run headless:
  ```
  godot --headless --path . \
    -s res://addons/gdUnit4/bin/GdUnitCmdTool.gd \
    -a res://tests --ignoreHeadlessMode
  ```
- For visual verification, capture screenshots in headless mode and
  inspect them. Self-correction loop: render → screenshot → compare to
  intent → adjust. (Pattern from Brandon Wu's blog post — see Prior art.)

## Conventions

- GDScript style: `snake_case` for vars/functions, `PascalCase` for
  classes and node names, `ALL_CAPS` for constants.
- Keep gameplay logic in `.gd` scripts, not embedded in scene resources,
  so diffs stay reviewable.
- Every PR (and every `main` push) should produce an installable APK as
  a Release asset.
- Prefer scene composition over deep inheritance trees.

## Prior art — consult before improvising

**Operational rule: before solving a Godot build, export, CI, or
Claude-Code-on-web problem from scratch, grep this list and the linked
repos.** People have already made this work. Cite the source in commit
messages when adopting a pattern (e.g. `chore: adopt godot-ci editor
settings materialization (per abarichello/godot-ci README)`).

The setup script clones each repo below into `/opt/refs/<name>/` for
`rg`-able local browsing. `references/INDEX.md` records what we
actually adopted from each.

| Reference | URL | Use when… |
|---|---|---|
| Brandon Wu — Visual Novel with Claude Code | https://thebrandonwu.substack.com/p/building-a-visual-novel-with-claude | Designing the headless render → screenshot → inspect self-correction loop. |
| vivecuervo7 — Claude Code as Godot Editor | https://vivecuervo7.github.io/dev-blog/p/claude-code-godot/ | Structuring `.tscn` / `.gd` so Claude edits cleanly without opening the editor. |
| htdt/godogen | https://github.com/htdt/godogen | Autonomous Godot + Claude pipeline. Reference for prompt scaffolding and build/test/iterate loops. |
| abarichello/godot-ci | https://github.com/abarichello/godot-ci | The CI Docker image. Canonical Android export invocation and expected paths inside the image. |
| dulvui/godot-android-export | https://github.com/dulvui/godot-android-export | Reference `export_presets.cfg` for Android. First place to look on signing errors. |
| Donchitos/Claude-Code-Game-Studios | https://github.com/Donchitos/Claude-Code-Game-Studios | 49-agent Claude framework for game studios. Skim for sub-agent / skill structure ideas. |
| Randroids-Dojo/Godot-Claude-Skills | https://github.com/Randroids-Dojo/Godot-Claude-Skills | Pre-built Claude skills for Godot. |
| Claude Code on the web docs | https://code.claude.com/docs/en/claude-code-on-the-web | Authoritative on the cloud VM image, network egress, setup-script semantics, snapshot caching, secrets. |

## Out of scope (deferred)

- Firebase App Distribution
- Google Play account / Play Console listing
- Release signing keystore + obfuscation
- Custom app icons / splash polish
- Sound effects and music
- Multiple levels, leaderboards, persistence
- Android emulator-based startup gate (current gate is headless-only)
