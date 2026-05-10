# References — prior art

This file records the prior-art repos called out in `CLAUDE.md` and what
we adopted from each. The setup script (`scripts/setup_env.sh`) clones
all of them into `/opt/refs/<name>/` for `rg`-able local browsing.

**Operational rule: when stuck, grep these first.** Cite the source in
commit messages when adopting a pattern.

| Reference | URL | Purpose | What we copied |
|---|---|---|---|
| Brandon Wu — Visual Novel with Claude Code | https://thebrandonwu.substack.com/p/building-a-visual-novel-with-claude | Headless render → screenshot → inspect self-correction loop. | _(none yet — pattern reserved for future visual regression work)_ |
| vivecuervo7 — Claude Code as Godot Editor | https://vivecuervo7.github.io/dev-blog/p/claude-code-godot/ | Editing `.tscn` / `.gd` cleanly without opening the editor. | _(conventions inform our scene/script layout)_ |
| htdt/godogen | https://github.com/htdt/godogen | Autonomous Godot + Claude pipeline. | _(reference for future agent loops)_ |
| abarichello/godot-ci | https://github.com/abarichello/godot-ci | The CI Docker image. | The export-templates materialization pattern in `.github/workflows/android.yml` follows this repo's `.gitlab-ci.yml`. |
| dulvui/godot-android-export | https://github.com/dulvui/godot-android-export | Reference `export_presets.cfg` for Android. | Field names + signing block layout in our `export_presets.cfg`. |
| Donchitos/Claude-Code-Game-Studios | https://github.com/Donchitos/Claude-Code-Game-Studios | 49-agent Claude framework for game studios. | _(skim only)_ |
| Randroids-Dojo/Godot-Claude-Skills | https://github.com/Randroids-Dojo/Godot-Claude-Skills | Pre-built Claude skills for Godot. | _(consider if we want a `godot-export` skill instead of bash wrappers)_ |
| Claude Code on the web docs | https://code.claude.com/docs/en/claude-code-on-the-web | Authoritative on the cloud VM image, network egress, setup-script semantics. | The setup-script-in-env-config pattern. |

When a new pattern is adopted, append a note here in the "What we
copied" column with the file/commit reference.
