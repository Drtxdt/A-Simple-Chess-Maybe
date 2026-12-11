extends "res://tests/v04_flow_recovery.gd"
## Actual main-scene child; only v04_flow_faults.py terminates its isolated process.

func run() -> void:
	var options: Dictionary = {}
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--") and "=" in arg:
			var pair := arg.trim_prefix("--").split("=", true, 1)
			options[pair[0]] = pair[1]
	if not options.has("report") or not options.has("case"):
		printerr("Use isolated v04_flow_faults.py harness")
		quit(2)
		return
	var slot := "user://flow_fault"
	if options.case == "reload":
		await scene(slot)
		var loaded: Dictionary = game.store.load_profile()
		var before: Dictionary = loaded.session.duplicate(true)
		game.profile = loaded
		await game.resume_game()
		await idle()
		var count: int = game.profile.chapter2.settled.size()
		if count > 0: check(not await game.counter.settle(), "Fresh scene ignores already-settled match")
		write_report(options.report, {"checks": checks, "failures": failures, "disk_session": before,
			"phase": game.phase, "stage": game.counter.context.get("stage", ""), "board": game.board.to_dict(),
			"display_board": game.view.state.to_dict(), "moves": game.move_log, "session_valid": LostFoundCampaign.valid_session(game.profile.session),
			"ledger": game.profile.ledger, "settlements": count, "memories": game.profile.chapter2.memories,
			"ticket_count": [game.board.white_ticket, game.board.black_ticket], "overhead": game.profile.settings.overhead,
			"inspection_open": not game.counter.inspection.is_empty()})
		game.queue_free()
		await process_frame
		quit(0 if failures.is_empty() else 1)
		return
	await fixture("both", slot)
	var origin := game.board.copy() as BoardState
	var scenario: String = options.case
	if scenario == "selected_before_commit":
		game.counter.select_return()
	elif scenario != "before_commit":
		game.qa_mode = false
		game.profile.settings.reduced_motion = false
		game.counter.select_return()
		game.counter.select_square(ChessRules.square("h6"))
		if scenario in ["black_animation", "paused_animation"]:
			await create_timer(.20).timeout
		elif scenario == "white_animation":
			var deadline := Time.get_ticks_msec() + 8000
			while game.move_log.size() < 2 or game.active_move_count == 0:
				await process_frame
				if Time.get_ticks_msec() > deadline:
					check(false, "White return presentation barrier missing")
					break
		elif scenario not in ["just_committed", "black_animation", "paused_animation"]:
			await idle()
	if scenario in ["paused_animation", "paused_after"]: game.toggle_pause()
	if scenario in ["readonly", "readonly_camera"]:
		game.select_square(ChessRules.square("e4"))
		game.counter.open_record()
		game.counter.record_step(4)
		check(game.phase == "counter_inspect", "Actual readonly board displayed before close")
		if scenario == "readonly_camera":
			game.toggle_camera()
			await game.flush_saves()
	if scenario in ["settlement_pending", "settled"]:
		game.qa_mode = true
		game.store = DelayedStore.new(slot)
		game.play_uci("e4e8")
		if scenario == "settlement_pending":
			var deadline := Time.get_ticks_msec() + 8000
			while game.save_barrier_depth == 0:
				await process_frame
				if Time.get_ticks_msec() > deadline:
					check(false, "Durable terminal barrier missing")
					break
		else: await idle()
	var marker := {"ready": failures.is_empty(), "case": scenario, "failures": failures,
		"phase": game.phase, "live_board": game.board.to_dict(), "moves": game.move_log.duplicate(),
		"active_move_count": game.active_move_count, "barrier": game.save_barrier_depth, "paused": game.paused, "returning": game.counter.returning,
		"inspection_overhead": game.counter.inspection.get("overhead", game.profile.settings.overhead),
		"origin": origin.to_dict(), "disk_profile": SaveStore.new(slot).load_profile()}
	write_report(options.report, marker)
	if options.get("close", "forced") == "graceful": await game._on_close()
	# Otherwise the parent kills this exact process after observing ready.json.
