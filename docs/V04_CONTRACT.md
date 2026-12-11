# 0.4 implementation contract

Authority: `CHESS_GOAL/GOAL_Chess_v04.md`, SHA-256 `d4dde51c01489f5f5faf4e210417aaf1fdbb3a83faf8aef1b66730fc04ef94c3`. Working branch `feat/demo-04-lost-and-found`; start commit `e8f635c`. Existing camera calibration and all no-ticket keys are compatibility requirements.

## Shared board and action

- `BoardState.white_ticket` and `black_ticket` are integers 0 or 1. Each belongs to one fixed, previously captured pawn in the current authored fixture. A capture never replenishes a ticket. Promotion never creates one. Fixture metadata explicitly calls these prearranged old games.
- Default/legacy states have zero tickets. `copy()` preserves them. `to_dict()` adds each ticket key only when nonzero, preserving old zero-ticket serialization; `from_dict()` defaults missing keys to zero and validates present values. Save validation rejects malformed values.
- Return action is exactly `{"kind":"return_pawn","to":square}`. It has no fake `from`. Canonical notation is `P@h6`, independent of colour (the turn determines colour). UI, AI, history, preview and replay branch on kind before reading `from`.
- Ordinary rights, clocks and moves retain their meaning. Return spends the current side's ticket, occupies an empty rank 2–7 square, clears en passant, resets halfmove, increments fullmove for Black and changes turn. Castling rights remain unchanged. Only subsequent real two-square pawn movement creates en passant.
- All legality goes through `ChessRules`. A return may give check but may not itself mate. Its opponent's unused ticket counts among replies. Recursive hypothetical returns always consume a ticket, so depth is at most two; no recursive outcome/generator cycle.
- `position_key()` is byte-identical to 0.3.2 when both rights are zero; append a ticket suffix otherwise. No-ticket endgame tables must reject any state with an unused ticket. Repetition, material draws, checkmate, claims and automatic draws include the new rights.
- Runtime algorithms never read frozen test IDs, seed lists or evidence paths. A proof contains actual legal moves and is revalidated against full rules/state/intent. Historical white replies in the frozen corpus remain history, not new-policy requirements.

## Persistence and chapter integration

- New save schema is 4 in `user://demo_04`. Migrate by reading validated `demo_03`, then `demo_02`; preserve every old original and backup. Failed migration cannot replace a valid slot. Tests use isolated copies only.
- `profile.chapter2` holds persistent progress: `unlocked`, `visited`, `completed` (by fixture), `memories` (validated events), `kept_ticket`. No debt or first-chapter award is auto-settled by entering this chapter.
- `profile.session.chapter` is `courtesy` by default or `lost_found`. Existing `session.board`, `move_log`, `intent` and coach history remain the single authoritative live board; do not keep a second divergent board.
- `session.chapter2` holds controller context: `fixture` (`theirs`, `yours`, `both`, `free`), `stage`, `match_id`, `origin`, `event_log`, `ticket_source` (`preset`). Any schema expansion must be coordinated before other modules depend on it.
- Pure chapter progress/memory helpers go in `scripts/core/lost_found_campaign.gd`; presentation/controller integration belongs to the main agent. Settlement must replay a real terminal once per match ID. Read-only record inspection never settles or mutates a ticket, ledger, record or memory.
- Narrative evidence links only validated local records. Missing or untrusted evidence produces a blank ticket. Reopen inspection restores the exact live board, camera, selection and stage.

## Ownership while developing

- Main agent: baseline snapshots, chapter content/controller, main/input/board-view integration, authored scenes/UI/actor, reference research, final integration and build/evidence.
- Rules task: `board_state.gd`, `rules.gd`, ticket guards in `endgame_guide.gd`/`rook_guide.gd`, new `tests/v04_returns*` and independent slow reference. Report other consumers; do not edit their owned files.
- Coaching task: `chess_ai.gd`, `opponent_policy.gd`, `coach_solver.gd`, `coach_session.gd`, `coach_history.gd`, new generic proof data/tools and `tests/v04_coach*`. Coordinate table guards with rules. Keep root-owned UI/controller untouched.
- Persistence task: `save_store.gd`, pure `lost_found_campaign.gd`, new `tests/v04_save*`, baseline migration evidence. Main keeps `save_coordinator.gd`/narrative UI integration.
- Do not commit another task's unfinished changes. Do not edit the historical 0.3.2 snapshot at `builds/_verification/v032_coach`. No GPU acceptance concurrently with other Godot work. Import/register new classes through the main agent when shared source is stable.

## Milestones and evidence

M0 freezes the original corpus, six success IDs, legacy save copies and the exact appendix probe. M1 improves in-place rescue before chapter delivery. M2 finishes rules/save invariants. M3 connects all three tickets; M4 supplies the room and physical interactions; M5 covers the independent fourth game, migration and fault injection; M6 validates the final Windows executable. Detailed acceptance stays in the task book. Record results and unresolved requirements in `docs/PROGRESS.md` and `docs/evidence/v04/` without relabelling historical evidence.
