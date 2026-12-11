# Project map

| File | Responsibility |
|---|---|
| `scripts/core/board_state.gd` | Serializable board, side to move, rights, relic charges, move counters, repetition history |
| `scripts/core/rules.gd` | Pure legal actions, attack maps, atomic cannon transformation, checkmate and draws |
| `scripts/core/chess_ai.gd` | Deterministic local opponent and search-based hints |
| `scripts/core/endgame_guide.gd` | Symmetry-normalized offline bishop/knight mate guidance |
| `scripts/core/content.gd` | Eight memory lessons, three death puzzles, four table exercises |
| `scripts/core/save_store.gd` | Versioned checksum envelope, atomic replacement and backup recovery |
| `scripts/main.gd` | Narrative phases, worker delivery, pause, verdicts, ledger and saves |
| `scripts/view/board_view.gd` | Ray/plane picking, pieces, legal dots, check lines and move animation |
| `tools/author_scene.py` | Editable scene and material authoring source |
| `tools/build.py` | Pinned engine/templates, allowlisted staging tree, native Windows export |

Board indices are a1=0 through h8=63; positive pieces are white, negative black. The seventh piece is the cannon. `apply_action` validates against the complete legal action set before committing. UI, opponent, hints, tutorials and tests all consume that same rule code.

The reversal is one legal action: convert Rb7 to a cannon, consume the one-use charge, capture Qh7 and check the black king. Presentation runs after a validated state change. The persisted checkpoint remains before an unfinished performance, so closing during animation never saves a half-transformation.

AI runs on an isolated board copy in a worker thread. A generation token discards stale work. Pausing defers the result until resumption. Guidance does not move pieces for the player. The first escape hint is Kg3; after the mixed-material phase, a complete offline KBN/K distance table handles the technical ending.

The table is derived from [Syzygy computed tablebase data](https://tablebase.lichess.ovh/) with [Fathom](https://github.com/jdart1/Fathom). It covers 3,823,321 valid normalized positions. The game reads a 5 MiB byte array; no engine DLL, Python runtime or network service is bundled for this feature. Source hashes and the extraction-tool revision are preserved in `assets/data/kbnk_provenance.json`.

The nominal prologue duration is 20–30 minutes including thought time. This is a design target, not a measured player-study result. The recorded win proves the route against this build's intentionally approachable opponent. It does not claim forced victory against optimal mixed-rules play.

The developer archive and release remove the editor bridge from `project.godot`. Explicit `--qa --acceptance` runs the packaged acceptance harness with isolated saves; `--qa --capture` also produces render evidence. Release templates ignore the editor's `--script` entry point, which is why these explicit QA entry points exist.
