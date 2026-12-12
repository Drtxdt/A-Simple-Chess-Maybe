extends SceneTree
## Production main scene and player selection handlers. QA only shortens motion;
## every white reply comes from the production policy. No terminal is injected.
var game: Node
var failures: Array[String] = []
var checks := 0
var cases: Array = []
var death_traces: Array = []
var temporary_root := ""

func _initialize() -> void: call_deferred("run")

func check(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		failures.append(why)
		printerr("FAIL: ", why)

func idle(proof: bool = true) -> bool:
	var limit := Time.get_ticks_msec() + 25000
	while game.busy or game.worker != null or game.has_pending_save() or (proof and (game.coach.worker != null or game.coach.history_worker != null)):
		await process_frame
		if Time.get_ticks_msec() > limit:
			check(false, "Timeout in " + game.phase)
			return false
	await game.flush_saves()
	await process_frame
	return true

func move(code: String, proof: bool = true) -> bool:
	var size: int = game.move_log.size()
	check(game.board.turn == -1 and not ChessRules.find_action(game.board, code).is_empty(), "Real black choice is legal: " + code)
	if game.board.turn != -1 or ChessRules.find_action(game.board, code).is_empty(): return false
	game.select_square(ChessRules.square(code.left(2)))
	if code.ends_with("c"): game.toggle_relic()
	game.select_square(ChessRules.square(code.substr(2, 2)))
	await idle(proof)
	var played: bool = game.move_log.size() > size and game.move_log[size] == code
	# Death switches boards, but preserves the settled match log in its record.
	if not played and game.phase in ["death_intro", "repayment_done"]:
		var recorded: Array = game.profile.campaign.last_record.moves
		played = recorded.size() > size and recorded[size] == code
	check(played, "Player selection actually committed " + code)
	return played

func choose(text: String) -> bool:
	for i in range(game.choices.size()):
		var button := game.get_node("UI/Root/Modal/Stack/Choice" + str(i)) as Button
		if button.text == text or button.text.begins_with(text):
			button.pressed.emit()
			return true
	check(false, "Missing concrete UI choice: " + text + " in " + game.phase)
	return false

func fresh(mode: String = "guided") -> void:
	await idle()
	game.begin_new()
	game.profile.guide.mode = mode
	game.advance()
	game.advance()
	check(game.phase == "memory_intro", "Actual arrival offers optional tutorial")
	choose("我记得，回到桌前")
	await move("e4h7")
	check(game.phase == "battle" and SaveStore.same_state(game.board, Prologue.checkpoint()), "Real opening and cannon reveal reach the checkpoint")

func guided_win(first: String = "") -> bool:
	var decisions := 0
	if not first.is_empty():
		if not await move(first): return false
		decisions += 1
	while game.phase == "battle" and decisions < 10:
		await idle()
		var proof: Dictionary = game.coach.proof
		check(proof.get("status", "") == "proven", "Current production advice is actually proven")
		if proof.get("status", "") != "proven": return false
		game.request_hint()
		game.request_hint()
		game.request_hint()
		if not await move(ChessRules.uci(proof.move)): return false
		decisions += 1
	check(game.phase == "mate_view" and ChessRules.evaluate_outcome(game.board) == "black_win", "Player reaches real mate inspection")
	return game.phase == "mate_view"

func inspect_and_verdict(fate: String) -> void:
	var before := MovePreview.signature(game.board)
	var ledger := JSON.stringify(game.profile.ledger)
	game.select_square(game.board.cells.find(ChessRules.KING))
	var report := LessonModel.mate_report(game.board)
	if not report.escapes.is_empty(): game.select_square(report.escapes[0].square)
	check(MovePreview.signature(game.board) == before and JSON.stringify(game.profile.ledger) == ledger, "Actual terminal clicks show only hypothetical defence")
	game.next_button.pressed.emit()
	check(game.phase == "verdict", "Actual Continue opens verdict after inspection")
	choose({"execute": "依契处决", "spare": "没收炮", "release": "归还炮"}[fate])
	await idle()
	check(game.phase == "rematch_offer" and game.profile.fate == fate, "Actual verdict and inverted Continue stop at voluntary offer")

func replay_contract() -> void:
	var before := MovePreview.signature(game.board)
	var before_profile := JSON.stringify(game.profile)
	var before_file := FileAccess.get_file_as_string(game.store.root.path_join("profile.json"))
	check(choose("把上一盘摆回来"), "Replay entered from real offer")
	game.get_node("UI/Root/CoachTable/Replay/Forward").pressed.emit()
	game.get_node("UI/Root/CoachTable/Replay/Forward").pressed.emit()
	game.get_node("UI/Root/CoachTable/Replay/Trial").pressed.emit()
	game.select_square(ChessRules.square("h2"))
	game.select_square(ChessRules.square("g3"))
	check(game.narrative.trial_state != null and not SaveStore.same_state(game.narrative.trial_state, Prologue.checkpoint()), "Real replay controls produce an independent trial")
	check(MovePreview.signature(game.board) == before and JSON.stringify(game.profile) == before_profile, "Replay changes neither live game nor campaign")
	game.get_node("UI/Root/CoachTable/Replay/Close").pressed.emit()
	check(FileAccess.get_file_as_string(game.store.root.path_join("profile.json")) == before_file, "Replay close preserves exact saved profile bytes")

func find_plan(target: String) -> Dictionary:
	# These are previously discovered production traces. Replay supplies only
	# black clicks. A changed reply still fails the exact full score assertion.
	if "--discover-plans" not in OS.get_cmdline_user_args():
		var plans: Array = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/v04/repayment_plans.json"))
		var plan: Dictionary = plans[death_traces.size()]
		check((plan.outcome == "white_win") == (target == "loss"),"Original loss and draw tasks are unchanged")
		return plan
	# Offline planning chooses only future black inputs. White is not injected:
	# the exact resulting plan is subsequently replayed through main's worker.
	var rng := RandomNumberGenerator.new()
	rng.seed = 147203 if target == "loss" else 147204
	var policy := OpponentPolicy.new()
	var intent: Dictionary = game.coach.intent.duplicate(true)
	for attempt in range(48):
		var board: BoardState = game.board.copy()
		var black: Array = []
		var all_moves: Array = []
		for ply in range(180):
			if target == "draw" and board.turn == -1 and ChessRules.can_claim_draw(board):
				return {"black": black, "moves": all_moves, "outcome": "claimed_draw", "attempt": attempt, "fen": ChessRules.to_fen(board)}
			var actions := ChessRules.legal_actions(board)
			if actions.is_empty(): break
			var action: Dictionary = actions[rng.randi_range(0, actions.size() - 1)] if board.turn == -1 else policy.choose(board, intent)
			if action.is_empty(): break
			if board.turn == -1: black.append(ChessRules.uci(action))
			all_moves.append(ChessRules.uci(action))
			board = ChessRules.apply_action(board, action).state
			var outcome := ChessRules.evaluate_outcome(board)
			if outcome == "white_win" and target == "loss": return {"black": black, "moves": all_moves, "outcome": outcome, "attempt": attempt, "fen": ChessRules.to_fen(board)}
			if outcome not in ["", "black_win", "white_win"] and target == "draw": return {"black": black, "moves": all_moves, "outcome": outcome, "attempt": attempt, "fen": ChessRules.to_fen(board)}
			if not outcome.is_empty(): break
		await process_frame
	return {}

func play_plan(plan: Dictionary) -> bool:
	if plan.is_empty(): return false
	var prefix: int = game.move_log.size()
	for code: String in plan.black:
		if game.phase != "battle": break
		if not await move(code, false): return false
		if game.phase == "battle" and ChessRules.can_claim_draw(game.board) and plan.outcome == "claimed_draw": break
	if plan.outcome == "claimed_draw" and game.phase == "battle": game.claim_draw()
	await idle()
	var record: Dictionary = game.profile.campaign.last_record
	check(record.get("outcome", "") == plan.outcome, "Main's actual white policy reaches planned legal terminal: " + str(plan.outcome))
	check(record.get("moves", []).slice(prefix) == plan.moves, "Actual scene score exactly matches production policy planning")
	death_traces.append({"plan": plan, "record": record.get("moves", []), "phase": game.phase})
	return record.get("outcome", "") == plan.outcome

func interruption_contract() -> void:
	await fresh()
	if not await guided_win("h2g3"): return
	game.advance()
	game.qa_mode = false
	choose("依契处决")
	var actor: Node3D = game.get_node("World/Opponent")
	var deadline := Time.get_ticks_msec() + 5000
	while actor.performance != "continue" or actor.progress < .2:
		await process_frame
		if Time.get_ticks_msec() > deadline:
			check(false, "Continue performance starts in the real actor")
			break
	game.toggle_pause()
	var progress: float = actor.progress
	var camera_position: Vector3 = game.camera.position
	await create_timer(.24, true).timeout
	check(is_equal_approx(actor.progress, progress) and game.camera.position.is_equal_approx(camera_position), "Pause freezes actual opponent hand and camera lift")
	game.toggle_pause()
	var count: int = game.profile.campaign.records.size()
	var first: Dictionary = JSON.parse_string(JSON.stringify(game.profile.campaign.first_victory))
	# A close/reopen fault is injected during the presentation, after the real
	# player victory and permanent verdict were already written by production.
	game.generation += 1
	game.show_main_menu()
	await idle()
	game.profile = SaveStore.new(temporary_root).load_profile()
	await game.resume_game()
	game.qa_mode = true
	await idle()
	check(game.phase == "rematch_offer" and game.profile.campaign.records.size() == count, "Animation interruption resumes at choice without another settlement")
	check(JSON.parse_string(JSON.stringify(game.profile.campaign.first_victory)) == first, "Interrupted execute retains the entire permanent first verdict")
	check(actor.ghost_hand, "Interrupted execute keeps the empty-chair hand")

func run() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await process_frame
	game.qa_mode = true
	temporary_root = "user://tests/v03_narrative_flow_" + str(Time.get_ticks_usec())
	game.store = SaveStore.new(temporary_root)
	if "--interruption-only" in OS.get_cmdline_user_args():
		await interruption_contract()
		var interruption := {"scope": "production_main_real_actor_pause_and_saved_animation_interruption", "checks": checks, "failures": failures}
		var output := FileAccess.open("res://tests/output/v03_narrative_interruption.json", FileAccess.WRITE)
		output.store_string(JSON.stringify(interruption, "  "))
		output.close()
		print(JSON.stringify(interruption))
		game.queue_free()
		await process_frame
		quit(0 if failures.is_empty() else 1)
		return
	for item: Dictionary in [
		{"evasion": "h2g3", "fate": "execute", "variant": "A"},
		{"evasion": "h2g2", "fate": "spare", "variant": "B"},
		{"evasion": "h2g1", "fate": "release", "variant": "C"},
		{"evasion": "f7h6", "fate": "release", "variant": "D"}]:
		await fresh()
		if not await guided_win(item.evasion): break
		var first_score: Array = game.move_log.duplicate()
		# Simulate a crash after durable settlement but before phase advancement.
		game.profile.session.phase = "battle"
		check(game.store.save_profile(game.profile), "Settled-terminal crash-window fixture written")
		game.profile = SaveStore.new(temporary_root).load_profile()
		await game.resume_game()
		await idle()
		check(game.phase == "mate_view" and game.profile.campaign.records.size() == 1, "Resume classifies already-settled terminal without another settlement")
		await inspect_and_verdict(item.fate)
		var first_award := JSON.stringify(game.profile.campaign.first_victory)
		var match_id: String = game.profile.campaign.current_match.id
		await replay_contract()
		check(game.profile.campaign.current_match.id == match_id, "Watching Continue or replay did not create the next match")
		choose("再坐一盘")
		await idle()
		check(game.coach.intent.variant == item.variant and game.profile.campaign.current_match.id != match_id, "Voluntary rematch fixes variation " + item.variant)
		if item.fate == "release": check(not game.profile.relic and game.board.black_relic == 1, "Release without permanent relic can still play the rematch")
		if not await guided_win(): break
		var second_id: String = game.profile.campaign.current_match.id
		check(game.narrative.memory_seen.has(second_id), "Real rematch performs one actually aligned memory: " + item.variant)
		check(JSON.stringify(game.profile.campaign.first_victory) == first_award, "Rematch cannot rewrite permanent first outcome")
		cases.append({"variant": item.variant, "fate": item.fate, "first": first_score, "second": game.move_log.duplicate(), "remembered": game.narrative.memory_seen.has(second_id)})
		print("NARRATIVE_FLOW branch ", item.variant, " complete")
	check(cases.size() == 4, "All four real first-victory branches and memory rematches completed")
	# Reach a real loss by player inputs against the ordinary production policy.
	await fresh("free")
	await move("h2g3")
	game.coach.set_mode("free")
	await idle()
	var loss: Dictionary = await find_plan("loss")
	check(not loss.is_empty(), "A reproducible production-policy loss was found")
	if not loss.is_empty() and await play_plan(loss):
		check(game.phase == "death_intro" and game.profile.ledger.deaths == 1, "Actual player loss enters first death room")
		var before_receipt := JSON.stringify(game.profile)
		game.toggle_pause()
		choose("先回去　·　看借据")
		check(not game.narrative.pending_loan.is_empty(), "Death's first pause already offers a concrete receipt")
		var terms: String = game.ui.get_node("Modal/Stack/Body").text
		check(terms.contains("黑 ") and terms.contains("白 ") and terms.contains("原欠 0 盘"),"Receipt shows the real pair of removed moves and the balance")
		choose("我留下解棋")
		check(JSON.stringify(game.profile) == before_receipt and game.phase == "death_intro", "First-meeting cancellation preserves exact profile and current puzzle")
		game.advance()
		await move("g6h6")
		check(game.phase == "death_fail", "A real nonmating death attempt reaches failure")
		choose("看借据，先回去")
		choose("我留下解棋")
		check(game.phase == "death_fail" and game.modal_open and game.choices.size() == 3, "Cancelling from failure restores the retry choices")
		var anchor: Dictionary = game.narrative._return_target()
		choose("看借据，先回去")
		choose("回到")
		await idle()
		check(game.phase == "battle" and game.profile.ledger.debts == 1, "Confirmed first debt returns to play once")
		if anchor.destination == "anchor": check(SaveStore.same_state(game.board, BoardState.from_dict(anchor.entry.state)), "Real death restores nearest proved local anchor")
		game.coach.set_mode("guided")
		await idle()
		if await guided_win():
			await inspect_and_verdict("release")
			choose("还他一盘")
			await idle()
			check(game.profile.campaign.current_match.repay, "Repayment requires an explicit UI choice")
			if await guided_win(): check(game.profile.ledger.debts == 0 and game.profile.ledger.repaid == 1, "A real repayment win pays one debt")
	print("NARRATIVE_FLOW death and repayment win complete")
	# Additional debt and repayment loss/draw use the same real input route.
	# No late terminal position is assigned to the scene.
	await fresh("free")
	for visit in range(2):
		game.coach.set_mode("free")
		await idle()
		var lose_again: Dictionary = await find_plan("loss")
		check(not lose_again.is_empty(), "Repay setup has a real playable loss")
		if lose_again.is_empty() or not await play_plan(lose_again): break
		game.offer_debt()
		choose("回到")
		await idle()
		if visit == 0: await game.resume_at_counter(); await idle()
	check(game.profile.ledger.debts == 2, "Two separate real death visits create two receipts")
	game.coach.set_mode("guided")
	await idle()
	if await guided_win():
		game.profile.guide.mode = "free"
		await inspect_and_verdict("spare")
		choose("还他一盘")
		await idle()
		game.coach.set_mode("free")
		await idle()
		var repayment_loss: Dictionary = await find_plan("loss")
		if await play_plan(repayment_loss):
			check(game.phase == "repayment_done" and game.profile.ledger.debts == 1, "Actual repayment loss closes directly and pays only one")
			check(game.narrative.offer_debt().is_empty(), "Repayment loss cannot borrow again")
			choose("回到桌前")
			choose("还他一盘")
			await idle()
			var draw: Dictionary = await find_plan("draw")
			check(not draw.is_empty(), "Production-policy legal draw has a player-input trace")
			if await play_plan(draw):
				check(game.phase == "repayment_done" and game.profile.ledger.debts == 0, "Actual legal draw pays last debt without verdict")
	check(death_traces.size() == 5, "Three actual deaths and both repayment outcomes")
	var report := {"scope": "production_main_scene_player_selections_and_real_white_worker", "checks": checks, "cases": cases, "death_and_repayment": death_traces, "failures": failures}
	var file := FileAccess.open("res://tests/output/v03_narrative_flow.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(report, "  "))
	file.close()
	print(JSON.stringify({"checks": checks, "branches": cases.size(), "actual_terminal_traces": death_traces.size(), "failures": failures}))
	game.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
