extends "res://tests/v04_flow_stage_additions.gd"
## Child process for v04_flow_stage_faults.py; never opens a player's save directory.

func run() -> void:
	var options: Dictionary = {}
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--") and "=" in arg:
			var pair := arg.trim_prefix("--").split("=", true, 1)
			options[pair[0]] = pair[1]
	if not options.has("report") or not options.has("case"):
		printerr("Use isolated v04_flow_stage_faults.py harness")
		quit(2)
		return
	var slot := "user://flow_stage_fault"
	if options.case == "reload":
		await scene(slot)
		var loaded: Dictionary = game.store.load_profile()
		var disk_session: Dictionary = loaded.session.duplicate(true)
		var chapter := str(disk_session.get("chapter", "courtesy"))
		game.profile = loaded
		await game.resume_game()
		var restored_stage := stage()
		var restored_progress: float = game.counter.context.get("transition_progress", 0.0)
		var restored_elapsed: float = game.counter.transition_elapsed
		var originals: Dictionary = game.counter.transition_materials.duplicate()
		await idle()
		if restored_stage == "transition": verify_material_cleanup(originals, "Reloaded transition")
		var count: int = game.profile.chapter2.settled.size()
		if chapter == "lost_found" and count > 0: check(not await game.counter.settle(), "Restored ending rejects duplicate settlement")
		if chapter == "courtesy": check(not (await game.narrative.settle("black_win")).get("accepted", false), "Restored ordinary presentation cannot settle the first victory twice")
		write_report(options.report, {"checks": checks, "failures": failures, "disk_session": disk_session,
			"first_restored_stage": restored_stage, "first_restored_progress": restored_progress, "first_restored_elapsed": restored_elapsed,
			"stage": stage(), "phase": game.phase, "facts": persistent_facts() if chapter == "lost_found" else first_chapter_facts(), "display_board": game.view.state.to_dict(),
			"session_valid": LostFoundCampaign.valid_session(game.profile.session) if chapter == "lost_found" else SaveStore.valid_board(game.profile.session.board), "paused": game.paused, "held": game.counter.transition_held,
			"material_count": game.counter.transition_materials.size(), "paper": paper_state(), "paper_at_rest": paper_at_rest(),
			"busy": game.busy, "modal_open": game.modal_open, "camera": camera_state(), "overhead": game.profile.settings.overhead,
			"inspection_open": not game.counter.inspection.is_empty(), "rook": rook_state(), "returned_piece": returned_piece_state(), "returned_pieces_at_board": returned_pieces_at_board()})
		game.queue_free()
		await process_frame
		quit(0 if failures.is_empty() else 1)
		return
	var scenario: String = options.case
	var reduced := "reduced" in scenario
	if scenario == "ending_inspect":
		await aligned_ending(slot)
		await game.flush_saves()
	elif scenario.begins_with("farewell"):
		await farewell(reduced, slot)
		await create_timer(.23 if reduced else .63).timeout
		if "paused" in scenario: game.toggle_pause()
		check(stage() == "ending" and game.busy and not returned_pieces_at_board(), "Boundary is inside the actual farewell pawn carry")
	elif scenario.begins_with("rook"):
		await ordinary_verdict(false, slot)
		var delay := 2.65 if scenario == "rook_hold" else (1.8 if "flip" in scenario else .95)
		await create_timer(delay).timeout
		if "paused" in scenario: game.toggle_pause()
		check(game.phase == "other_continue" and rook_state().visible, "Boundary is inside the actual captured-rook performance")
		await game.flush_saves()
	elif scenario.begins_with("transition"):
		await transition(reduced, slot)
		await create_timer(.65).timeout
		if scenario == "transition_held": game.hint_button.pressed.emit()
		if scenario == "transition_paused": game.toggle_pause()
		if scenario == "transition_checkpoint":
			# Explicitly captures an in-progress session to test persisted progress validation.
			# Normal transition paths do not claim a periodic autosave on every frame.
			check(game.queue_game_save(), "Mid-transition snapshot accepted")
			await game.flush_saves()
		check(stage() == "transition" and game.busy, "Boundary is inside material transition")
	else:
		await ending(reduced, slot)
		var delay := 2.95 if scenario == "ending_align" else (5.15 if scenario == "ending_return" else .65)
		await create_timer(delay).timeout
		if scenario == "ending_paused": game.toggle_pause()
		if scenario == "ending_skipped":
			game.next_button.pressed.emit()
			await idle()
		else: check(stage() == "ending_animation" and game.busy, "Boundary is inside actual paper animation")
		await game.flush_saves()
	var marker := {"ready": failures.is_empty(), "failures": failures, "case": scenario, "stage": stage(),
		"phase": game.phase, "facts": first_chapter_facts() if scenario.begins_with("rook") else persistent_facts(), "paused": game.paused, "held": game.counter.transition_held,
		"transition_elapsed": game.counter.transition_elapsed, "transition_progress": game.counter.context.get("transition_progress", 0.0),
		"material_count": game.counter.transition_materials.size(), "paper": paper_state(), "busy": game.busy,
		"disk_session": SaveStore.new(slot).load_profile().session, "reduced_motion": game.profile.settings.reduced_motion,
		"inspection_open": not game.counter.inspection.is_empty(), "inspection_overhead": game.counter.inspection.get("overhead", game.profile.settings.overhead),
		"camera_before": transform_state(game.counter.inspection.get("camera", game.camera.transform)), "camera": camera_state(), "rook": rook_state(),
		"returned_piece": returned_piece_state(), "returned_pieces_at_board": returned_pieces_at_board()}
	write_report(options.report, marker)
	if options.get("close", "forced") == "graceful": await game._on_close()
	# Forced-close parent kills only this owned process after the atomic ready marker.
