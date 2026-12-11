# 0.3 code map

Godot 4.7.2, Windows x64, offline and silent. `scenes/main.tscn` is the entry scene. `scripts/main.gd` owns the live board, profile, input and progression; separate controllers own guidance, lessons, presentation and campaign transactions. Playing and rebuilding require no API key.

## Rules and opponent

| Module under `scripts/core/` | Responsibility |
| --- | --- |
| `board_state.gd`, `rules.gd` | Serializable pieces, both kings, rights, clocks, repetition and charges; the sole authority for legality, attacks, cannon screens, special moves, mate and draws. |
| `prologue.gd` | Legal opening, atomic `b7h7c` counter and post-cannon checkpoint. The temporary rook conversion is actual position state. |
| `opponent_policy.gd` | One deterministic white selector shared by play, preview, proofs and tests. Uses fixed intent and `assets/data/coach_graph.json`; free mode uses base responses. Off-graph positions call ChessAI at two plies with the production budget. |
| `chess_ai.gd`, `endgame_guide.gd` | Bounded local search, repetition-aware ordering and the offline KBN/K data used by the applicable search path. Battle white always enters through OpponentPolicy. |
| `coach_solver.gd`, `move_preview.gd` | Tactical priorities, verified graph continuations, bounded search and legal trial consequences. A proven line is replayed against the same white policy; unresolved search is not a promised win. |
| `coach_history.gd`, `coach_session.gd` | Thirteen decision snapshots (twelve completed rounds plus the current decision), checkpoint, proven anchor and read-only discarded branches. Actual log/proof reconstruction and concrete soft-stall analysis. |
| `encounter_memory.gd` | Replayable actual records, causal rematch changes, immutable first victory, idempotent settlement/verdict/loan/repayment transactions. |
| `content.gd`, `lesson_model.gd` | Eight lessons, four exercises with transfer variants, actual rule objectives, terminal inspection and hypothetical defence. |

Policy signatures include rules version, position, clocks, repetition, mode, fixed variant/seed, memory changes and preferred first evasion. Rematch variants A–D have separate graph partitions. Pausing or rewinding does not reroll intent.

## Runtime controllers

All paths below are under `scripts/flow/`.

- `coach_controller.gd` owns three hint levels, independent trial boards, modes and explicit recovery choices. Separate workers solve and rebuild history. Generation/signature checks reject obsolete results; serialized proofs stay quarantined as `pending_proof` until verified.
- `lesson_controller.gd` owns lesson context, transfer exercises, the real white reply and follow-up in the promotion fork, and a reference board that returns to the exact live session.
- `reveal_controller.gd` coordinates the four-second opening transition and one legal counter commit. Board, pieces, actor, light and environment share its clock; pause/skip cannot apply the move twice.
- `narrative_controller.gd` handles true-mate inspection, durable verdict, opposing Continue, explicit rematch/repayment choice, real memory hesitation, death receipts and read-only replay. Ordinary draws grant no verdict; repayment loss cannot create another borrowing cycle.
- `save_coordinator.gd` is the single background file writer. It receives immutable profile snapshots, coalesces only pending automatic writes, and preserves ordered durable tickets. Queued does not mean saved.

Long terminal records are prepared off-thread, then durably saved. A live death visit caches its verified anchor; a restored visit checks the real defeat log, prefix and proof in the background. Preparing/cancelling a receipt changes nothing. Replay and its trial use disposable boards and cannot change the live game or ledger.

Main holds accepted moves and transactions behind busy/generation barriers. Closing completes accepted move/reveal continuations, waits for preparation and durable writes, then captures a coherent session. Failed writes remain retryable. Ordinary turns queue saves; `save_game_durable` and `flush_saves` await real disk results. Synchronous `save_game` remains for diagnostics.

## Persistence

`core/save_store.gd` uses a v3 SHA-256 envelope, atomic temporary-file replacement and verified backup recovery in `user://demo_03`; QA uses isolated slots. One-time `demo_02` migration preserves the original files. Trusted logs rebuild history; an untrusted log retains its validated current board without invented decisions. Narrative starts a new recording boundary for subsequent real moves.

Permanent campaign records, first victory, settlements, receipts and debt stay outside position undo. Canonical `session.coach_history` and `session.intent` avoid duplicate history. Recovery restores rights, clocks, repetition, moves and conversion charges. Validation caches cover complete content; changed files and malformed nested data still undergo checks.

## Presentation and authored resources

`view/board_view.gd` presents real positions, transforms projected picking, draws previews and synchronizes continuous moves with the hand. Presentation epochs stop old animations from overwriting a newer position. `view/opponent_actor.gd` owns articulated actions and inverted Continue; execution leaves an empty-seat ink hand. `view/render_warmup.gd` draws actual worlds and interaction materials behind the loading page before the title opens.

Hall, ink and death use distinct authored meshes/materials/scenes. `tools/carving.py`, `tools/author_scene.py` and `tools/author_coach_ui.py` reproduce resources; runtime instantiates authored assets rather than assembling the room or UI in `_ready`. Licenses and tablebase provenance are in `assets/CREDITS.md` and `assets/data/kbnk_provenance.json`.

## Verification and packaging

`tools/verify.py` runs 33 default source suites plus a separate interruption run. This includes the native-discovered case where a player wins a B/C-intent match through the cannon self-block; the actual defeat takes precedence over the preset variant rotation. `tools/coach_verify.py --full` runs the 509 single-deviation and 256 consecutive-double-error acceptance plus independent trace replay. Under `scripts/qa/`, `runtime_acceptance.gd` exercises ordinary production flow, `display_matrix.gd` records rendering/layout coverage, and `package_audit.gd` inspects the exported resource pack. Native input and human playtesting are separate scopes. Reports identify their source/build under `docs/evidence/v03/`.

`tools/build.py` checks pinned engine/template hashes and exports a fresh allowlisted staging tree with the editor bridge removed. `tools/package_source.py` creates the rebuildable source ZIP and per-file manifest, excluding secrets, caches, saves, handoff materials and editor plugins. The optional source-editor Forge addon is absent from both deliveries. See [REBUILD.md](REBUILD.md) for commands and evidence limitations.
