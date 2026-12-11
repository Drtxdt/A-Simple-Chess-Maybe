# 0.4 save migration and pure chapter evidence

This directory contains storage/core evidence only. It does not claim scene input, camera restoration, native gameplay, GPU presentation or production close-coordinator acceptance. The main integration must run those against its final source and EXE.

## Retained originals and M0

`manifest.json` identifies four pre-existing isolated test slots and all eight primary/backup files copied byte for byte into `originals/` before production SaveStore changes. No player's real APPDATA was read or written. No file in `builds/_verification/v032_coach` was modified.

- `v02`: old schema-1 slot used by the 0.2 Windows export acceptance. Its original report links the EXE/run but did not record a save hash; this freeze is the first recorded save hash.
- `v031`: actual 0.3.1 native camera session. Its old launch report independently binds both original save hashes.
- `v032`: actual 0.3.2 packaged acceptance slot. The old report links the command/EXE; save hashes begin at this freeze.
- `v032_ordinary`: the 0.3.2 packaged ordinary-opening input fixture, preserving its actual origin and record.

`tests/v04_save_baseline.gd` ran in a separate minimal project copied from the immutable 0.3.2 core. `restore_032.json` records 49 passing checks for decoding, actual disk restoration and unchanged original bytes. That script intentionally requires schema 3 and is not a new-version default regression.

## Implemented contract

SaveStore defaults to schema 4 at `user://demo_04`. A valid new primary or backup wins. Otherwise migration tries the validated `demo_03` primary/backup before `demo_02`, preserves the source files, leaves the first chapter's ledgers/verdicts/intent/history intact, and records the chosen source hash. A failed write does not return an undurable migrated award as accepted progress. A stale migration marker or incomplete temporary file cannot suppress retry.

Board validation accepts `return_pawn` only without a source square, with a real pawn on the destination, its ticket spent and its clocks/en-passant coherent. Records are replayed from their full origin and compared with every stored state, white decision, terminal fact, rights and clock. Recomputing a checksum for an invented move or intermediate state does not make it trusted.

`LostFoundCampaign` owns the single authored fixture origin source. It returns deep-copy transactions and never writes files or repays first-chapter debt. The caller must persist an accepted returned profile before presenting progress:

| API | Caller contract |
| --- | --- |
| `unlock(profile)` | Use after a real first-victory verdict is durable; validated old verdicts also unlock. |
| `begin_match(profile, fixture, origin, match_id, intent)` | Explicit new game/fixture entry; requires a new ID and verified authored origin. Creates the one authoritative `session.board/move_log/intent` plus controller context; stage starts `playing`. |
| `update_position(profile, state, moves, stage)` | After a real accepted move or explicitly confirmed history restoration. Replays from origin, rebuilds action observations and removes input receipts outside the retained history prefix. |
| `observe_interaction(profile, subject, state)` | Only from an actual pointer/keyboard pickup callback. Subject is `black_pawn`, `black_ticket` or `white_ticket`; preview, hint and cancellation must not call it. It binds one first-touch receipt to the exact board/match and creates no permanent memory yet. |
| `settle_match(profile, state, moves, claimed_draw)` | First update the authoritative session to these exact state/moves. Requires a real replayed terminal or legal explicitly claimed draw. Each match settles once. |
| `keep_ticket(profile, match_id)` | Explicit ending choice after that match's verified settlement. |
| `ticket_record(profile)` | Read-only deep copy of a verified discarded branch, otherwise the actual first-victory record. Missing/untrusted evidence returns `{}`. |
| `memories_for(profile, fixture, origin)` | Only prior settled matches at a verified authored origin. It does not create memory. |

The root agent approved `chapter2.records` (at most 12 full records) and `chapter2.settled` (persistent compact replay witnesses). Eviction removes memories whose full record is gone but retains enough origin/moves/final/intent evidence to validate old settled IDs and prevent duplicate settlement. Touch receipts are separate from actual return actions: `player_touched_first` includes its real subject and `source=input`; `player_returned_first`, `queen_left_f2` and `unused_ticket` derive only from actual replay. A chess replay alone cannot establish that a physical touch happened; the controller's real input callback is that API's trust boundary.

## Executed checks

- `migration_04.json`: 91 checks passed on the retained originals, migration priority, corrupt primary/backup, failed destination write, stale marker, idempotence and no implicit debt repayment.
- `campaign_04.json`: 328 checks passed, including all three prescribed ticket lines, the independent fourth game's two different-first-move wins, its actual ticket-preserving threefold draw, real non-knight promotion continuation, full return/ordinary-right persistence, duplicate settlement, forged history/event rejection, read-only evidence, touch receipts, undo and 14 settlements across the 12-record retention boundary.
- `v03_persistence_regression.json`: 149 old persistence checks passed. In the independent copy, only the obsolete literal schema-3 assertion was changed to `SaveStore.VERSION`.
- `v03_memory_regression.json`: 272 old memory checks passed, including 23 real mating continuations.
- `faults_04.json`: 12 independent processes passed (six forced kills and six clean exits). Every reload had the full pre-return or post-return board/ticket state, with unchanged debt and no premature memory/settlement. `presentation`/`paused` labels hold the accepted snapshot; this is storage fault evidence, not scene animation coverage.

`validation_inputs.json` binds the isolated project's actual source/test bytes. `faults_04.json` separately records its copied input hashes, child command lines and slots. Root/other-agent edits made after a copy are not covered by it.

The root-selected fourth origin is `6k1/5ppp/8/2b5/6nq/8/5PPP/r4NKB b - - 0 1`, both tickets 1 and both relics 0. Stored win witnesses are `g7g6 h2h3 h4f2` (both tickets retained) and `P@e2 g2g3 h4h2` (Black's ticket used). A separately witnessed no-return draw is `g8h8 g2g3 h8g8 g1g2`, then twice `g8h8 g2g1 h8g8 g1g2`. The final board has a real threefold claim but no automatic outcome; the test requires explicit claim, verifies the durable draw and rejects a second settlement. These witnesses do not claim every player move draws or wins.

Source-only registration: `v04_save_migration.gd`, `v04_save_campaign.gd`. Run process faults explicitly with `D:/python/python.exe -X utf8 tests/v04_save_faults.py`; the child `v04_save_fault.gd` is not a standalone default test. All generated test profiles remain under `tests/runtime/` and must stay outside exported resources.
