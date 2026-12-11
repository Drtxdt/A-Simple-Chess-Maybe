# 最后的礼节

Independent Godot 4.7.2 Windows prologue in `E:/my_code/Creative/chess`. PleaseRegenerate is a tooling reference, never a destination for changes.

- Read `AGENTS.md`, `docs/IMPLEMENTATION.md`, and `docs/PROGRESS.md`.
- No music, sound or voice. Chinese prompts stay short. The playable loop is memory → Qh7 → atomic Cxh7/ink reveal → mixed-rules battle → verdict or death puzzle → return/relic exercises.
- `scripts/core/rules.gd` is the only move/attack/outcome implementation. Kings are never captured. `board_state.gd` is value-like data; `chess_ai.gd` is local search; `endgame_guide.gd` supplies offline KBN/K guidance.
- `scripts/main.gd` directs the encounter and saves only settled state. `scripts/view/board_view.gd` handles picking and presentation. Dynamic pieces come from authored scenes.
- All rooms, HUD, pieces, hands and animation tracks exist in editable `.tscn` files. `tools/author_scene.py` reproduces them; synchronize changes with this source when rebuilding authored content.
- `python -X utf8 tools/verify.py` checks rules, independent fixtures, all flows and the actual shipped AI win route. `tools/build.py` produces a plugin-free offline Windows release. `tools/capture.py` verifies and photographs the actual release renderer.
- The source project enables Godot Forge for development. Production removes that autoload and plugin. QA uses isolated `user://qa` or `user://tests` saves; never overwrite a player's real profile for testing.
- Forge autosave is disabled in this session. After regenerating a scene outside the editor, rescan and `EditorInterface.reload_scene_from_path()` before Play. Read-only `exec.editor` calls can otherwise mark/save a stale editor scene. Use `files.write/edit` for loaded scripts to keep ScriptEditor synchronized.
- Some Forge single-script diagnostics lose global class context; the actual whole-project headless compile, live game error log and exported acceptance run are authoritative. Do not ignore errors from those checks.
