extends SceneTree
## Real filesystem and writer-thread regressions. This suite tests persistence
## fixtures; gameplay victory/input acceptance lives in v03_narrative_flow.
const Queue = preload("res://scripts/flow/save_coordinator.gd")
const Memory = preload("res://scripts/core/encounter_memory.gd")
var failures: Array[String] = []
var checks := 0
var base := "user://tests/v03_save_queue_" + str(Time.get_ticks_usec())
var child_results: Array = []

class SlowStore extends SaveStore:
	var delay_ms := 90
	var written_debts: Array = []
	func _init(directory: String) -> void: super(directory)
	func save_profile(profile: Dictionary) -> bool:
		OS.delay_msec(delay_ms)
		var ok := super.save_profile(profile)
		if ok: written_debts.append(int(profile.ledger.debts))
		return ok

func _initialize() -> void: call_deferred("run")

func check(value: bool, why: String) -> void:
	checks += 1
	if not value:
		failures.append(why)
		printerr("FAIL: ", why)

func with_debt(value: int) -> Dictionary:
	var profile := SaveStore.fresh_profile()
	profile.ledger.debts = value
	return profile

func recorded() -> Dictionary:
	var profile := Memory.begin_match(SaveStore.fresh_profile())
	var moves: Array = "h2g3 h7g7 a2a4 g7g6 a4h4".split(" ")
	var state := Prologue.checkpoint()
	for code: String in moves: state = ChessRules.apply_action(state, ChessRules.find_action(state, code)).state
	return Memory.settle_match(profile, state, moves, Prologue.checkpoint()).profile

func child_close() -> void:
	var slot := ""
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--slot="): slot = arg.trim_prefix("--slot=")
	var game: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await process_frame
	game.qa_mode = true
	game.store = SlowStore.new(slot)
	game.begin_new()
	game.profile.ledger.debts = 1
	game.queue_game_save()
	game._poll_saves()
	game.profile.ledger.debts = 2
	game.queue_game_save()
	var fail_first := "--fail-first" in OS.get_cmdline_user_args()
	if fail_first: DirAccess.make_dir_recursive_absolute(slot.path_join("profile.tmp"))
	await game._on_close()
	if fail_first and not game.closing:
		if not game.modal_open: quit(2); return
		DirAccess.remove_absolute(slot.path_join("profile.tmp"))
		await game._on_close()

func run() -> void:
	if "--close-child" in OS.get_cmdline_user_args():
		await child_close()
		return
	var store := SlowStore.new(base.path_join("fifo"))
	var saves := Queue.new()
	var profile := with_debt(1)
	var first := saves.enqueue(profile, store, false, 1)
	profile.ledger.debts = 2
	var superseded := saves.enqueue(profile, store, false, 1)
	profile.ledger.debts = 3
	var last := saves.enqueue(profile, store, false, 1)
	profile.ledger.debts = 4
	var frames := 0
	while saves.busy():
		saves.tick()
		frames += 1
		await process_frame
	check(frames > 2, "Writer delay yields live main-loop frames")
	check(saves.outcome(first).success and saves.outcome(last).success, "Started and latest automatic snapshots really write")
	check(saves.outcome(superseded).reason == "superseded" and not saves.outcome(superseded).written, "Coalesced automatic work is never reported as durable")
	check(store.written_debts == [1, 3], "Only not-started automatic snapshots are coalesced")
	check(SaveStore.new(store.root).load_profile().ledger.debts == 3, "Snapshot has no alias to later mutable profile edits")
	var fourth := saves.enqueue(with_debt(4), store, true, 1)
	var fifth := saves.enqueue(with_debt(5), store, false, 1)
	var sixth := saves.enqueue(with_debt(6), store, true, 1)
	var seventh := saves.enqueue(with_debt(7), store, false, 1)
	check(await saves.wait_for(sixth, self), "A durable ticket waits for its own completed write")
	check(saves.outcome(fourth).success and saves.outcome(fifth).reason == "superseded", "Durable work survives subsequent automatic coalescing")
	check(await saves.wait_for(seventh, self), "Latest queued automatic write can be explicitly awaited")
	check(store.written_debts == [1, 3, 4, 6, 7], "Writer order is strictly serial")
	var old_epoch := saves.enqueue(with_debt(8), store, false, 2)
	var new_epoch := saves.enqueue(with_debt(9), store, true, 3)
	var stale := saves.enqueue(with_debt(88), store, true, 2)
	check(not await saves.wait_for(stale, self), "An obsolete generation cannot enqueue after the new game")
	check(await saves.wait_for(new_epoch, self) and saves.outcome(old_epoch).success, "An already-running old write finishes before the new game write")
	check(SaveStore.new(store.root).load_profile().ledger.debts == 9, "Late old callbacks cannot overwrite the newest game")
	var another := SlowStore.new(base.path_join("other_slot"))
	saves.enqueue(with_debt(10), store, true, 3)
	var switched := saves.enqueue(with_debt(11), another, true, 0)
	check(await saves.wait_for(switched, self), "Writer takes the current SaveStore on every request")
	check(SaveStore.new(store.root).load_profile().ledger.debts == 10 and SaveStore.new(another.root).load_profile().ledger.debts == 11, "Switching test/profile slots never redirects an older write")
	# A directory at the temporary-file path produces a genuine I/O failure.
	var blocked_path := another.root.path_join("profile.tmp")
	DirAccess.make_dir_recursive_absolute(blocked_path)
	var blocked := saves.enqueue(with_debt(12), another, true, 0)
	check(not await saves.wait_for(blocked, self), "Real filesystem failure is returned by the durable ticket")
	check(SaveStore.new(another.root).load_profile().ledger.debts == 11, "Failed write preserves the previous primary")
	DirAccess.remove_absolute(blocked_path)
	check(await saves.wait_for(saves.enqueue(with_debt(12), another, true, 0), self), "The same logical snapshot can retry after write failure")
	var backup_before := FileAccess.get_file_as_string(another.root.path_join("profile.backup.json"))
	var corrupt := FileAccess.open(another.root.path_join("profile.json"), FileAccess.WRITE)
	corrupt.store_string("half of an interrupted envelope")
	corrupt.close()
	check(await saves.wait_for(saves.enqueue(with_debt(13), another, true, 0), self), "External primary corruption cannot poison the verified-envelope cache")
	check(FileAccess.get_file_as_string(another.root.path_join("profile.backup.json")) == backup_before, "Corrupt external primary never replaces the last valid backup")
	check(SaveStore.new(another.root).load_profile().ledger.debts == 13, "Replacement primary is valid after external corruption")
	# Cache keys cover complete nested contents, and reads/writes are mutexed.
	var good := recorded()
	var record_store := SaveStore.new(base.path_join("records"))
	check(record_store.save_profile(good), "Valid real record primes the cache")
	for field: String in ["white_positions", "intent", "outcome", "facts"]:
		var bad := good.duplicate(true)
		var record: Dictionary = bad.campaign.last_record
		record[field] = "bad type" if field != "outcome" else "invented_win"
		record.hash = Memory.record_hash(record)
		var result := await saves.wait_for(saves.enqueue(bad, record_store, true, 1), self)
		check(not result, "Rehashed wrong record schema is rejected: " + field)
	var bad_member := good.duplicate(true)
	bad_member.campaign.last_record.white_positions[0] = 7
	bad_member.campaign.last_record.hash = Memory.record_hash(bad_member.campaign.last_record)
	check(not await saves.wait_for(saves.enqueue(bad_member, record_store, true, 1), self), "Bad typed white-position member cannot reach memory iteration")
	check(await saves.wait_for(saves.enqueue(good, record_store, true, 1), self), "A malformed cached candidate does not poison later valid writes")
	var parallel := Queue.new()
	var parallel_store := SaveStore.new(base.path_join("parallel_cache"))
	var one := saves.enqueue(good, record_store, true, 1)
	var two := parallel.enqueue(good, parallel_store, true, 0)
	for i in range(12):
		check(SaveStore._valid_record(good.campaign.last_record), "Main-thread cache read remains valid alongside worker validation")
		saves.tick()
		parallel.tick()
		await process_frame
	check(await saves.wait_for(one, self) and await parallel.wait_for(two, self), "Two writer instances share record-validation cache safely")
	var sync := saves.enqueue(with_debt(14), another, true, 0)
	check(saves.flush_sync() and saves.outcome(sync).success, "Explicit synchronous compatibility barrier drains actual work")
	for failure in [false, true]:
		var slot := base.path_join("close_retry" if failure else "close")
		var args := PackedStringArray(["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", "res://tests/v03_save_queue_test.gd", "--", "--qa", "--legacy-contract", "--close-child", "--slot=" + slot])
		if failure: args.append("--fail-first")
		var output: Array = []
		var code := OS.execute(OS.get_executable_path(), args, output, true)
		check(code == 0, "Actual main close completes after durable " + ("retry" if failure else "flush"))
		check(SaveStore.new(slot).load_profile().ledger.debts == 2, "Actual close persisted latest immutable snapshot")
		check(not str(output).contains("SCRIPT ERROR") and not str(output).contains("ObjectDB instances leaked"), "Actual close does not leave writer callbacks or threads alive")
		child_results.append({"retry": failure, "exit": code})
	var report := {"checks": checks, "failures": failures, "live_frames_during_write": frames, "snapshot_ms": saves.snapshot_ms, "write_ms": saves.write_ms, "close_children": child_results}
	var file := FileAccess.open("res://tests/output/v03_save_queue.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(report, "  "))
	file.close()
	print(JSON.stringify({"checks": checks, "failures": failures, "close_children": child_results}))
	quit(0 if failures.is_empty() else 1)
