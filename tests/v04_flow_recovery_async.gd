extends "res://tests/v04_flow_recovery.gd"
## End-modal callbacks while an actual durable SaveCoordinator ticket is pending.

func _initialize() -> void:
	report_path = "res://tests/output/v04_flow_recovery_async.json"
	call_deferred("run")

func run() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--report="): report_path = arg.trim_prefix("--report=")
	await fixture("both", base.path_join("ending_callbacks"))
	await move("P@h6")
	await move("e4e8")
	game.counter.advance()
	await game.flush_saves()
	check(game.counter.context.stage == "ending" and game.modal_open, "Actual ending modal presents ticket and another-game choices")
	game.store = DelayedStore.new(game.store.root)
	var old_epoch: int = game.generation
	game._choose(0)
	check(game.save_barrier_depth > 0, "Keeping the ticket is awaiting its own durable result")
	game._choose(modal_index("再摆一盘"))
	var new_id: String = game.counter.context.get("match_id", "")
	var accepted_new: bool = game.generation > old_epoch and game.counter.context.get("fixture", "") == "free"
	await idle()
	if accepted_new:
		check(not game.in_menu and game.counter.active() and game.counter.context.get("match_id", "") == new_id, "Older keep-ticket callback cannot close a subsequently accepted new game")
	else:
		check(game.in_menu and game.save_barrier_depth == 0, "Ending modal locks another-game input until durable keep completes")
	check(game.store.load_profile().chapter2.kept_ticket, "Durable first ending choice survives concurrent input")
	observations.append({"case": "pending_choice", "accepted_new_game_while_pending": accepted_new, "in_menu": game.in_menu})
	await fixture("both", base.path_join("ending_failure"))
	await move("P@h6")
	await move("e4e8")
	game.counter.advance()
	await game.flush_saves()
	game.store = DelayedStore.new(game.store.root)
	DirAccess.make_dir_recursive_absolute(game.store.root.path_join("profile.tmp"))
	game._choose(0)
	await idle()
	check(not game.in_menu and game.counter.context.stage == "ending" and not game.profile.chapter2.kept_ticket, "Failed keep-ticket save restores the actual ending choice without an undurable reward")
	check(not game.store.load_profile().chapter2.kept_ticket and game.profile.chapter2.settled.size() == 1, "Failed ending choice cannot alter the durable settlement")
	DirAccess.remove_absolute(game.store.root.path_join("profile.tmp"))
	game._choose(0)
	await idle()
	check(game.in_menu and game.store.load_profile().chapter2.kept_ticket, "Ending choice can be retried once storage recovers")
	check(game.profile.chapter2.settled.size() == 1 and game.profile.ledger.debts == 2, "Retry cannot settle another match or repay debt")
	write_report(report_path, {"checks": checks, "failures": failures, "accepted_new_game_while_pending": accepted_new,
		"in_menu": game.in_menu, "phase": game.phase, "context": game.counter.context, "cases": observations,
		"scope": "Actual end-modal callbacks and delayed real filesystem save; no native input or GPU claim"})
	print(JSON.stringify({"checks": checks, "failures": failures}))
	game.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
