# Main-scene save and recovery review

This is the first 0.4 M5/M6 code-review pass over the actual `main.tscn`, main/controller input paths, animation coroutines, production White worker, history recovery and SaveCoordinator. All Godot runs were headless and used copied projects plus isolated APPDATA/LOCALAPPDATA under `tests/runtime/`. No production source was edited by the test owner. The main agent fixed the two findings below. No player's profile, GPU, native mouse/keyboard, display setting or final packaged EXE is covered by these results.

## Findings and fixes

1. **Trial pickup wrote a real touch receipt.** `select_return()` originally called `observe("black_pawn")` before checking trial mode. Opening trial, selecting the shelf pawn and previewing `P@h6` left the true board/log/ticket unchanged but added `source=input` to the persistent session. `review1/recovery.json` retains the 42-check run with this one failure. The main agent deferred the receipt to a real committed return and clears pending touch on cancellation. `review2/recovery.json` and final `review3/recovery.json` pass 43 checks, including both trial and actual pickup cancellation.

2. **An old ending callback closed a newly accepted game.** While the ending's keep-ticket write was delayed, its modal still accepted “再下一盘”. The new free game started, then the old keep callback unconditionally returned to the title. `review2/async_before.json` retains the actual modal-callback failure. The main agent added an input lock plus generation/match ownership checks, and rolls back a failed keep choice. `review3/async_after.json` passes 16 checks for the repaired concurrent choice, a real temporary-file failure, the retry and unchanged settlement/debt counts.

The before-fix main/controller text is retained in the corresponding review directories as `*_snapshot.gd.txt`. Each snapshot manifest binds actual copied source bytes. Only the development autoload/editor-plugin sections were removed from the copied project configuration.

## Passing scope

`review3/recovery.json`: 43 checks against the actual main scene:

- Read-only first-victory replay does not capture its disposable board; exiting restores live/displayed board, camera pose, overhead preference, selection and stage.
- Trial and cancelled pickup do not create real touch events. Repeated return commits spend one ticket and preserve the real White reply.
- Actual history confirmation restores the chapter origin and both tickets; cancellation does not mutate the game. The undone return event is removed, and the restored session really survives disk save.
- A real knight-promotion mate is settled once. Menu/reload and duplicate callbacks do not duplicate settlement or debt.
- A failed terminal write retains the retryable terminal without a durable award; repairing storage permits one successful retry.

`review2/faults.json`: 20 actual main-process runs (10 forced terminations and 10 graceful `_on_close()` paths) and 20 fresh-scene restarts. Boundaries cover the untouched pre-commit board, just-committed return, Black's actual return animation, White's actual return animation, after presentation, paused animation, paused stable board, read-only inspection, a pending terminal durable write and an already-settled game. Animation cases run with `qa_mode=false` and normal presentation timing before the boundary; fresh restart may use QA speed. The harness checks actual move counts, active move/barrier flags and pause state before accepting each boundary.

Two additional paired cases are separate to retain the completed original matrix:

- `review2_selection/faults.json`: two runs close/kill after the real pawn is selected but before commit. Both restore the untouched board and no real touch receipt.
- `review2_camera/faults.json`: two runs close/kill during read-only replay after changing its camera. Both restore the live board and original overhead preference.

Thus **24 actual scene fault cases pass**, alongside the final **43 recovery + 16 asynchronous ending checks**. Each forced child was terminated only after its own readiness marker; only the owned child process was killed. The restart uses the actual main scene and production rules, never a manually assigned expected board. `source_inputs`, isolated slots, observed complete state and expected boundary data are retained in each fault report. These are correctness checks, not a performance benchmark.

An earlier partial `review1/faults.json` covers eight completed cases only. Its harness attempt stopped on a readiness-file read race, not a game failure; the harness now publishes markers atomically, retries Windows sharing delays and always cleans up its owned child. It is not counted in the passing 24-case matrix.

## Reproduction and remaining integration

Source-only default candidates are `tests/v04_flow_recovery.gd` and `tests/v04_flow_recovery_async.gd`. Invoke them with `--qa` and isolated APPDATA. `tests/v04_flow_fault.gd` is a child only. Run the full 24-case matrix with:

```powershell
D:/python/python.exe -X utf8 tests/v04_flow_faults.py
```

The harness creates an independent project from the current production directories. `--project` may reuse only a copy below `tests/runtime/`; `--case` selects individual boundaries for a narrow rerun. Reports accept an explicit `--evidence` directory.

The main task still needs final-source/default-suite registration, actual packaged-EXE regression, native input and visual checks. Later source edits are not implicitly covered by an older snapshot's green results. The final ending fix was rechecked in review3 by the complete recovery test plus the targeted async test; the earlier fault matrix does not execute that ending callback.
