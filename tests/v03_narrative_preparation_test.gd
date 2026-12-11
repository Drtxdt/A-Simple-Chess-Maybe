extends SceneTree
## CPU preparation and untrusted recovery contracts. These are rules-derived
## long-record fixtures; complete production playthroughs remain in M3/runtime.
const Fixtures = preload("res://tests/v03_narrative_test.gd")
const Transactions = preload("res://tests/v03_save_transaction_test.gd")
const Director = preload("res://scripts/flow/narrative_controller.gd")
var checks := 0
var failures: Array[String] = []
var games: Array = []
var metrics: Dictionary = {}
var base := "user://tests/v03_narrative_preparation_" + str(Time.get_ticks_usec())

func _initialize() -> void: call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		printerr("FAIL: ", message)

func new_game(name: String) -> Transactions.AsyncGame:
	var game := Transactions.AsyncGame.new()
	root.add_child(game)
	game.store = Transactions.DelayedStore.new(base.path_join(name))
	game.narrative = Director.new(game)
	game.narrative.ensure_match()
	games.append(game)
	return game

func recorded_loss(game: Transactions.AsyncGame) -> Dictionary:
	var anchor: Dictionary = {}
	for code: String in Fixtures.LOSS.split(" "):
		if game.board.turn == -1:
			game.coach.history.capture(game.board, game.move_log, game.coach.intent, {"evasions": 1})
			if game.move_log.size() == 4:
				var proof := CoachSolver.new().solve(game.board, game.coach.intent, 1200)
				check(proof.get("status", "") == "proven", "The early real decision has an independently proven win")
				game.coach.history.mark_proven(proof)
				anchor = game.coach.history.nearest_anchor.duplicate(true)
		var action := ChessRules.find_action(game.board, code)
		if action.is_empty():
			check(false, "Long CPU fixture contains an illegal move: " + code)
			return {}
		game.board = ChessRules.apply_action(game.board, action).state
		game.move_log.append(code)
	check(game.coach.history.snapshots.size() == CoachHistory.CAPACITY, "Real long game retains thirteen complete decision snapshots")
	check(ChessRules.evaluate_outcome(game.board) == "white_win", "Full legal log actually ends in a player loss")
	return anchor

func settle_into(game: Transactions.AsyncGame, box: Dictionary) -> void:
	box.result = await game.narrative.settle("white_win")
	box.done = true

func wait_result(box: Dictionary) -> void:
	while not box.done: await process_frame

func restore_visit(name: String, profile: Dictionary, data: Dictionary) -> Transactions.AsyncGame:
	var game := new_game(name)
	game.profile = profile.duplicate(true)
	game.phase = "death_intro"
	game.board = ChessRules.from_fen(GameContent.DEATH[0].fen)
	game.narrative.restore(data)
	return game

func run() -> void:
	var game := new_game("long_record")
	var anchor := recorded_loss(game)
	var box := {"done": false, "result": {}}
	var began := Time.get_ticks_usec()
	settle_into(game, box)
	metrics.settle_submit_ms = (Time.get_ticks_usec() - began) / 1000.0
	check(game.save_prepare_depth == 1 and game.busy and not box.done, "Record preparation yields while holding the gameplay and close barriers")
	check(game.profile.campaign.settlements.is_empty(), "Preparing a record does not publish a tentative award")
	game.profile.settings.reduced_motion = true
	game.profile.guide.seen.append("choice-during-preparation")
	var frames := 0
	var gaps: Array = []
	var previous := began
	while not box.done:
		await process_frame
		var now := Time.get_ticks_usec()
		gaps.append((now - previous) / 1000.0)
		previous = now
		frames += 1
	metrics.settle_frames = frames
	metrics.settle_max_frame_ms = gaps.max() if not gaps.is_empty() else 0.0
	metrics.preparation = game.narrative.preparation_metrics.duplicate(true)
	check(box.result.accepted and frames > 1, "Long record is validated off-thread and reports actual durable success")
	check(game.save_prepare_depth == 0 and not game.busy, "Preparation and persistence release both locks")
	check(game.profile.settings.reduced_motion and game.profile.guide.seen.has("choice-during-preparation"), "Independent settings and guidance choices survive result installation")
	var disk := SaveStore.new(game.store.root).load_profile()
	check(disk.settings.reduced_motion and disk.campaign.last_record.moves == game.move_log, "The complete true log and simultaneous setting survive a fresh disk reader")
	check(game.narrative.before_death(), "Real terminal captures its verified local recovery target")
	game.phase = "death_intro"
	game.board = ChessRules.from_fen(GameContent.DEATH[0].fen)
	var visit: Dictionary = game.narrative.to_dict()
	var profile_hash := JSON.stringify(game.profile).sha256_text()
	began = Time.get_ticks_usec()
	var receipt: Dictionary = game.narrative.offer_debt()
	metrics.live_offer_ms = (Time.get_ticks_usec() - began) / 1000.0
	check(receipt.get("destination", "") == "anchor", "Live offer consumes the already-proven anchor without reconstructing the ring")
	game.narrative.cancel_debt()
	check(JSON.stringify(game.profile).sha256_text() == profile_hash, "Opening and cancelling the cached receipt changes no profile field")
	began = Time.get_ticks_usec()
	for i in range(20): game.narrative._return_target()
	metrics.twenty_cached_targets_ms = (Time.get_ticks_usec() - began) / 1000.0
	var restored := restore_visit("restored", game.profile, JSON.parse_string(JSON.stringify(visit)))
	var waiting: Dictionary = restored.narrative.offer_debt()
	check(waiting.get("pending", false) and restored.narrative.pending_loan.is_empty(), "An unverified serialized anchor never becomes a chargeable receipt")
	restored.narrative.cancel_debt()
	var target: Dictionary = await restored.narrative.recovery_target()
	await process_frame
	check(target.destination == "anchor" and SaveStore.same_state(BoardState.from_dict(target.entry.state), BoardState.from_dict(anchor.state)), "Background replay recovers the same real prefix and proves its continuation")
	check(restored.narrative.pending_loan.is_empty() and not restored.modal_open, "Cancelling during verification cannot reopen the receipt afterward")
	check(JSON.stringify(restored.profile).sha256_text() == profile_hash, "Background verification and cancellation remain read-only")
	var staged: Dictionary = visit.duplicate(true)
	staged.death_snapshot.anchor = {}
	for entry: Dictionary in Director._return_candidates(staged.death_snapshot):
		entry["pending_proof"] = entry.get("proof", {}).duplicate(true)
		entry.proof = {}
	var pending := restore_visit("pending_proof", game.profile, staged)
	var pending_target: Dictionary = await pending.narrative.recovery_target()
	check(pending_target.destination == "anchor", "Staged pending_proof remains recoverable only after actual replay and policy proof verification")
	check(pending_target.entry.move_log == anchor.move_log, "An evicted but valid nearest anchor is preserved across staged reload")
	for corruption: String in ["state", "proof", "loss_log", "discarded_branch"]:
		var bad: Dictionary = visit.duplicate(true)
		bad.death_snapshot.coach.history = {}
		match corruption:
			"state": bad.death_snapshot.anchor.state.halfmove += 1
			"proof": bad.death_snapshot.anchor.proof.line = ["a1a2"]
			"loss_log": bad.death_snapshot.move_log.pop_back()
			"discarded_branch":
				bad.death_snapshot.coach.history = {"branches": [[bad.death_snapshot.anchor.duplicate(true)]]}
				bad.death_snapshot.anchor = {}
		var damaged := restore_visit("bad_" + corruption, game.profile, bad)
		var denied: Dictionary = await damaged.narrative.recovery_target()
		check(denied.destination == "checkpoint", "Rejects an untrusted recovery candidate: " + corruption)
	var stale := new_game("superseded")
	recorded_loss(stale)
	var obsolete := {"done": false, "result": {}}
	settle_into(stale, obsolete)
	stale.generation += 1
	stale.profile = SaveStore.fresh_profile()
	stale.narrative.restore({})
	stale.narrative.ensure_match()
	stale.phase = "arrival"
	stale.board = Prologue.opening()
	stale.move_log = []
	stale.busy = false
	await wait_result(obsolete)
	check(not obsolete.result.accepted and obsolete.result.get("reason", "") == "superseded", "A stale preparation cannot settle a newer match")
	check(stale.save_prepare_depth == 0 and stale.profile.campaign.settlements.is_empty() and stale.phase == "arrival", "Discarded worker releases its close barrier without touching new game state")
	var failed := new_game("failed_write")
	recorded_loss(failed)
	DirAccess.make_dir_recursive_absolute(failed.store.root.path_join("profile.tmp"))
	var failure := {"done": false, "result": {}}
	settle_into(failed, failure)
	failed.profile.settings.overhead = true
	await wait_result(failure)
	check(not failure.result.accepted and failure.result.get("reason", "") == "save_failed", "Background preparation does not conceal a later filesystem failure")
	check(failed.profile.campaign.settlements.is_empty() and failed.profile.settings.overhead and failed.save_prepare_depth == 0 and not failed.busy, "Failed persistence rolls back only the campaign transaction and remains retryable")
	DirAccess.remove_absolute(failed.store.root.path_join("profile.tmp"))
	check((await failed.narrative.settle("white_win")).accepted, "The same real match retries successfully after asynchronous failure")
	var report := {"scope": "CPU preparation and untrusted recovery contracts using a complete rules-legal fixture", "checks": checks, "failures": failures, "metrics": metrics}
	var file := FileAccess.open("res://tests/output/v03_narrative_preparation.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(report, "  "))
	file.close()
	print(JSON.stringify(report))
	for instance: Node in games: instance.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
