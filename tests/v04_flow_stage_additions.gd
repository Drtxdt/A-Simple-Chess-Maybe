extends "res://tests/v04_flow_stages.gd"
## Ending ticket alignment and ordinary Qxb7 captured-rook presentation.

func _initialize() -> void:
	report_path = "res://tests/output/v04_flow_stage_additions.json"
	call_deferred("run")

func transform_state(value: Transform3D) -> Array:
	return [vector(value.basis.x), vector(value.basis.y), vector(value.basis.z), vector(value.origin)]

func camera_state() -> Array:
	return transform_state(game.camera.transform)

func rook_state() -> Dictionary:
	var prop: Node3D = game.get_node("World/CapturedRook")
	var actor: OpponentActor = game.get_node("World/Opponent")
	return {"visible": prop.visible, "position": vector(prop.position), "rotation": vector(prop.rotation),
		"actor_progress": actor.progress, "actor_performance": actor.performance}

func first_chapter_facts() -> Dictionary:
	return {"board": game.board.to_dict(), "moves": game.move_log.duplicate(), "ledger": game.profile.ledger.duplicate(true),
		"campaign": game.profile.campaign.duplicate(true), "fate": game.profile.fate}

func returned_piece_state() -> Dictionary:
	var positions := {}
	for square: int in game.view.returned_squares:
		if game.view.pieces.has(square): positions[str(square)] = vector(game.view.pieces[square].position)
	return {"positions": positions, "progress": game.counter.actor.progress, "performance": game.counter.actor.performance}

func returned_pieces_at_board() -> bool:
	for square: int in game.view.returned_squares:
		if not game.view.pieces.has(square) or not game.view.pieces[square].position.is_equal_approx(BoardView.point(square)): return false
	return true

func farewell(reduced: bool, slot: String = "") -> void:
	await ending(reduced, slot)
	game.next_button.pressed.emit()
	await idle()
	var another_game := modal_index("再摆一盘")
	var match_id: String = game.counter.context.match_id
	game._choose(modal_index("把兵放回去"))
	check(game.busy and game.save_barrier_depth > 0, "Farewell choice waits for its own durable save")
	game._choose(another_game)
	var deadline := Time.get_ticks_msec() + 8000
	while game.counter.actor.performance.is_empty() or game.modal_open:
		await process_frame
		if Time.get_ticks_msec() > deadline:
			check(false, "Farewell carry did not start after durable save")
			break
	check(game.counter.context.get("match_id", "") == match_id and stage() == "ending" and game.busy, "Farewell locks other-game input while its original scene owns the gesture")
	var saved: Dictionary = game.store.load_profile()
	check(saved.session.chapter2.stage == "ending" and saved.chapter2.settled.size() == 1 and not saved.chapter2.kept_ticket, "Farewell movement starts only from a durable unkept terminal")

func aligned_ending(slot: String = "") -> void:
	await ending(false, slot)
	game.next_button.pressed.emit()
	await idle()
	game.profile.settings.reduced_motion = true
	game.apply_camera(false)
	check(stage() == "ending" and game.modal_open, "Ending choice offers the alignment entry")
	game._choose(modal_index("对齐票根"))
	check(game.phase == "counter_inspect" and not game.counter.inspection.is_empty() and not game.modal_open, "Actual alignment button opens the ticket record without a blocking modal")
	check(game.line_label.is_visible_in_tree() and game.rule_label.is_visible_in_tree() and game.piece_label.text == "对准缺口", "Physical alignment shows both the cue and Enter alternative even after the final receipt")
	game.counter.record_step(2)
	game.toggle_camera()
	await process_frame
	check(not SaveStore.same_state(game.board, game.view.state), "Alignment displays its record while the terminal board remains authoritative")

func ordinary_verdict(reduced: bool, slot: String = "") -> void:
	if is_instance_valid(game):
		game.queue_free()
		await process_frame
	await scene(base.path_join("ordinary_" + str(reduced)) if slot.is_empty() else slot)
	game.profile = SaveStore.fresh_profile()
	game.begin_new()
	game.profile.ledger.debts = 2
	game.start_opening()
	await idle()
	await move("e4b7")
	await move("b7g2")
	var mates: Array = ChessRules.legal_actions(game.board).filter(func(action: Dictionary) -> bool:
		return ChessRules.evaluate_outcome(ChessRules.apply_action(game.board, action).state) == "black_win")
	check(not mates.is_empty(), "Actual first Qxb7 line reaches a legal mate without changing the fixture")
	if mates.is_empty(): return
	await move(ChessRules.uci(mates[0]))
	check(game.phase == "mate_view" and game.narrative.is_ordinary() and game.profile.campaign.settlements.size() == 1, "Real ordinary first victory is durable before the prop performance")
	game.advance()
	check(game.phase == "verdict", "Explicit advance opens first-victory verdict")
	var verdict: Dictionary = await game.narrative.verdict("release")
	check(verdict.get("accepted", false) and game.profile.fate == "release", "First verdict is durable before ordinary continuation")
	game.profile.settings.reduced_motion = reduced
	game.qa_mode = false
	game.narrative.play_other_continue("release")
	check(game.phase == "other_continue" and game.busy and game.get_node("World/CapturedRook").visible, "Actual ordinary continuation starts the authored captured-rook prop")

func wait_phase_end(expected: String, seconds: float = 20.0) -> bool:
	var deadline := Time.get_ticks_msec() + int(seconds * 1000.0)
	while game.phase == expected:
		await process_frame
		if Time.get_ticks_msec() > deadline:
			check(false, "Phase timeout: " + expected)
			return false
	return true

func run() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--report="): report_path = arg.trim_prefix("--report=")
	await aligned_ending(base.path_join("alignment"))
	var previous: Dictionary = game.counter.inspection.duplicate(true)
	var facts := persistent_facts()
	var saved_session: Dictionary = game.store.load_profile().session.duplicate(true)
	check(not game._capture_session() and not game.queue_game_save(), "Ending alignment cannot replace the live terminal session")
	game.counter.close_record()
	await game.flush_saves()
	check(stage() == "ending" and game.phase == previous.phase and game.modal_open, "Closing alignment restores the ending and its full choices")
	check(game.status.text == "两张存根" and not game.line_label.is_visible_in_tree(),"Ending restores its own header and does not repeat the farewell")
	check(game.camera.transform.is_equal_approx(previous.camera) and game.profile.settings.overhead == previous.overhead, "Alignment close restores exact camera transform and preference")
	check(game.selected == previous.selected and same(game.selected_moves, previous.moves), "Alignment close restores the prior selection")
	check(SaveStore.same_state(game.board, game.view.state) and paper_at_rest(), "Alignment close restores the terminal display and both paper halves")
	check(same(facts, persistent_facts()) and same(saved_session, game.store.load_profile().session), "Alignment exit preserves all game facts and the durable terminal session")
	game._choose(modal_index("对齐票根"))
	game.counter.record_step(4)
	game.counter.close_record()
	check(same(facts, persistent_facts()) and game.profile.chapter2.settled.size() == 1 and not game.profile.chapter2.kept_ticket, "Repeated alignment grants neither another settlement nor a kept ticket")
	for reduced: bool in [false, true]:
		await ordinary_verdict(reduced)
		var started := Time.get_ticks_msec()
		var before := first_chapter_facts()
		if not reduced:
			var initial := rook_state()
			await create_timer(.95).timeout
			check(rook_state().visible and not same(initial.position, rook_state().position), "Captured rook follows the actual hand during lift")
			game.toggle_pause()
			var frozen := rook_state()
			await create_timer(.3).timeout
			check(game.paused and same(frozen, rook_state()), "Pause freezes the lifted rook and actor progress")
			game.toggle_pause()
			await create_timer(.8).timeout
			var flipped := rook_state()
			check(flipped.visible and flipped.rotation[2] > 0.0 and flipped.rotation[2] < PI, "Captured rook visibly progresses through a real half-turn")
			game.toggle_pause()
			await create_timer(.3).timeout
			check(same(flipped, rook_state()), "Pause freezes the half-turn without changing its position")
			game.toggle_pause()
		await wait_phase_end("other_continue")
		await idle()
		check(game.phase == "rematch_offer" and not game.busy and not rook_state().visible, "Ordinary continuation cleans up the prop and offers the next choice")
		check(same(before, first_chapter_facts()), "Prop continuation leaves the real terminal, rights, award and debt unchanged")
		var displayed_known: bool = game.profile.campaign.last_record.states.any(func(raw: Dictionary) -> bool:
			return SaveStore.same_state(BoardState.from_dict(raw), game.view.state))
		check(displayed_known, "Continuation's read-only replay frame belongs to the verified ordinary record")
		var disk: Dictionary = game.store.load_profile()
		check(disk.session.phase == "rematch_offer" and disk.campaign.settlements.size() == 1 and disk.ledger.debts == 2, "Ordinary continuation end is durable without another settlement")
		check(game.board.white_ticket == 0 and game.board.black_ticket == 0 and game.board.white_relic == 0, "Prop underside cannot create a board cannon or ticket right")
		observations.append({"case": "ordinary_rook", "reduced_motion": reduced, "elapsed_seconds": (Time.get_ticks_msec() - started) / 1000.0,
			"moves": game.move_log.duplicate(), "prop": rook_state()})
	for reduced: bool in [false, true]:
		await farewell(reduced, base.path_join("farewell_" + str(reduced)))
		var started := Time.get_ticks_msec()
		var before := persistent_facts()
		await create_timer(.23 if reduced else .63).timeout
		check(not returned_pieces_at_board() and game.busy, "Farewell carries a real repaired pawn while retaining the settled logical board")
		game.toggle_pause()
		var frozen := returned_piece_state()
		await create_timer(.25).timeout
		check(game.paused and same(frozen, returned_piece_state()), "Pause freezes the farewell pawn and hand in normal and reduced modes")
		check(same(before, persistent_facts()), "Paused farewell cannot change rights, event log, debt or settlement")
		game.toggle_pause()
		await idle()
		var saved: Dictionary = game.store.load_profile()
		check(game.in_menu and not game.busy and saved.session.chapter2.stage == "ending", "Farewell finishes at the menu with a recoverable ending session")
		check(same(before.board, saved.session.board) and same(before.moves, saved.session.move_log) and same(before.events, saved.session.chapter2.event_log), "Farewell leaves the recorded terminal and interaction evidence exact")
		check(same(before.ledger, saved.ledger) and same(before.campaign, saved.campaign) and same(before.chapter2, saved.chapter2), "Farewell issues no implicit reward or repayment")
		observations.append({"case": "farewell", "reduced_motion": reduced, "elapsed_seconds": (Time.get_ticks_msec() - started) / 1000.0,
			"saved_stage": saved.session.chapter2.stage, "saved_moves": saved.session.move_log})
	write_report(report_path, {"checks": checks, "failures": failures, "cases": observations,
		"scope": "Actual ending alignment choice and actual ordinary Qxb7 first victory/verdict/prop sequence, headless button/controller calls and isolated saves. No native input, GPU or visual fidelity claim."})
	print(JSON.stringify({"checks": checks, "failures": failures}))
	game.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
