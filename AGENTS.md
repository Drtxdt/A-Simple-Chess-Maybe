# The Last Courtesy · 最后的礼节

Read `AGENT.md`, `docs/IMPLEMENTATION.md` and `docs/PROGRESS.md` before changes. `AGENT.md` records the current project constraints and delivery preferences. This is an independent Godot 4.7.2 project. Work only here; PleaseRegenerate is a tooling reference.

- No music, sound effects, or voice in the prologue. Prompts are short Chinese lines; teach by play.
- Both kings always exist. Only checkmate awards a battle victory; every ability must respect king safety.
- Rules are pure data in `scripts/core`; UI, AI, hints and tests share the rules implementation.
- Build static scenes/resources at authoring time. Do not assemble the room or UI inside `_ready()`.
- Godot: `D:/Godot_v4.7.2/Godot_v4.7.2-stable_win64_console.exe`.
- Use `python -X utf8 tools/verify.py` for validation once available. Keep evidence and limitations in PROGRESS.
- Never include .env, local tooling environments, or test saves in an exported game.
