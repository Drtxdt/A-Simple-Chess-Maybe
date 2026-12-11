# Frozen 0.2 comparison

`run.py` extracts the pinned `1223710` core and offline table into `tests/runtime/`, imports it with the hash-pinned Godot engine, and executes the three migrated diagnostics. Default results go to `tests/output/v03_baseline/`. `--workers 1` disables concurrent probes.

`reference_core.zip` contains only the historical core, its data, a minimal headless project and a hash manifest. `.gdignore` prevents duplicate historical scripts entering the current project import. These files belong in the reproducible source package, never the playable export.

The six detours deliberately retain the old strategy. New 0.3 strategy and interaction acceptance must use production 0.3 code in separate suites. A successful baseline run means the old observation was reproduced, not that the long games were fixed.
