extends SceneTree
## Isolated director contracts. Real board rules, campaign transactions, history,
## SaveStore disk roundtrips and authored replay buttons; actor is a timing stub.
## Native main/input/animation acceptance is deliberately a separate suite.

const Director = preload("res://scripts/flow/narrative_controller.gd")
const Memory = preload("res://scripts/core/encounter_memory.gd")
const FIRST := "h2g3 h7g7 a2a4 g7g6 a4h4"
# A rules-legal recorded loss found with seed 147203; policy is not under test in
# this isolated suite. The proven recovery point is the fourth real half-move.
const LOSS := "h2g3 h7g7 d6e7 e6a2 f7d8 a2d5 g3f4 g7g4 e7d6 g4g5 d6c7 h5g6 c7b6 g5f5 f4e5 d5c4 b6a5 f5a5 d8c6 a5d5 e5e6 d5d4 e6d7 c4b5 d7c8 b5c6 c8b8 c6d5 b8c7 g6f5 c7c8 f5e6 c8c7 d4e4 c7d8 e6d6 d8c8 e4d4 c8d8 d5e4 d8e8 d6e6 e8d8 e4d5 d8c8 d4e4 c8d8 e4e5 d8c8 e6d6 c8d8 d5e4 d8e8 d6e6 e8f8 e6f6 f8e8 e4f5 e8d8 f6e6 d8c8 f5e4 c8d8 e5d5 d8c8 e6d6 c8b7 d6c5 b7b8 c5b6 b8a8 d5b5"
var failures: Array[String] = []
var checks := 0
var games: Array = []

class ViewStub extends RefCounted:
	var shown: BoardState
	var preview: BoardState
	var marks: Array = []
	func present(state: BoardState) -> void: shown = state.copy(); preview = null
	func clear_preview() -> void: preview = null
	func highlight(_source: int, _moves: Array) -> void: marks.clear()
	func marker(square: int, _color: Color, _ring: bool = false, _size: float = 1.0) -> void: marks.append(square)
	func line(_from: int, _to: int, _color: Color = Color.WHITE) -> void: pass
	func danger(source: int, target: int) -> void: marks.append([source, target])
	func show_preview(state: BoardState, _action: Dictionary, _analysis: Dictionary) -> void: preview = state.copy()

class CoachStub extends RefCounted:
	var intent := {"mode": "guided", "variant": "first", "seed": 0}
	var history := CoachHistory.new()
	var hint_level := 2
	func reset() -> void: history = CoachHistory.new()
	func to_dict() -> Dictionary: return {"intent": intent.duplicate(true), "history": history.to_dict(), "hint_level": hint_level}
	func restore(data: Dictionary) -> void:
		intent = data.get("intent", intent).duplicate(true)
		history = CoachHistory.from_dict(data.get("history", {}))
		hint_level = int(data.get("hint_level", 0))

class ActorStub extends Node3D:
	func set_impression(_show: bool) -> void: pass
	var ghost_hand := false
	var continue_visible := false
	var motion: Tween
	func show_continue(show: bool, executed: bool = false) -> void: continue_visible = show; ghost_hand = show and executed
	func play_memory(_kind: String, duration: float) -> Tween:
		motion = create_tween()
		motion.tween_interval(duration)
		return motion
	func cancel_performance() -> void:
		if motion and motion.is_valid(): motion.kill()

class GameStub extends Node:
	var profile := SaveStore.fresh_profile()
	var board := Prologue.checkpoint()
	var move_log := Prologue.COUNTER.duplicate()
	var phase := "battle"
	var theme_name := "ink"
	var busy := false
	var in_menu := false
	var paused := false
	var modal_open := false
	var qa_mode := true
	var generation := 0
	var save_prepare_depth := 0
	var campaign_evasions := 0
	var view := ViewStub.new()
	var coach := CoachStub.new()
	var narrative: RefCounted
	var options: Array = []
	var words := ""
	var saved: Array = []
	var store: SaveStore
	var save_ok := true
	var fail_save := false
	func save_game() -> bool:
		if phase == "replay" or in_menu or fail_save: return false
		profile.session = {"phase": phase, "theme": theme_name, "board": board.to_dict(), "move_log": move_log.duplicate(), "coach": coach.to_dict(), "narrative": narrative.to_dict()}
		saved.append(profile.duplicate(true))
		if store: save_ok = store.save_profile(profile)
		return save_ok
	func show_modal(_title: String, text: String, entries: Array) -> void: modal_open = true; words = text; options = entries
	func hide_modal() -> void: modal_open = false; options = []
	func _refresh_controls() -> void: pass
	func show_phase() -> void: hide_modal(); narrative.refresh()
	func clear_selection() -> void: view.clear_preview()
	func say(_speaker: String, text: String) -> void: words = text
	func toast(text: String) -> void: words = text
	func set_theme(theme: String) -> void: theme_name = theme
	func show_main_menu() -> void: in_menu = true; show_modal("title", "", [])
	func start_opponent() -> void: pass
	func _exit_tree() -> void:
		if narrative: narrative.shutdown()

func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures.append(message)
		printerr("FAIL: ", message)

func new_game() -> GameStub:
	var game := GameStub.new()
	root.add_child(game)
	var world := Node3D.new()
	world.name = "World"
	game.add_child(world)
	var actor := ActorStub.new()
	actor.name = "Opponent"
	world.add_child(actor)
	var camera := Camera3D.new()
	camera.name = "Camera"
	world.add_child(camera)
	var ui := Control.new()
	ui.name = "UI"
	game.add_child(ui)
	var root_ui := Control.new()
	root_ui.name = "Root"
	ui.add_child(root_ui)
	var panel: Control = load("res://scenes/ui/coach_table.tscn").instantiate()
	root_ui.add_child(panel)
	game.narrative = Director.new(game)
	game.narrative.ensure_match()
	games.append(game)
	return game

func play(game: GameStub, line: String) -> void:
	for code: String in line.split(" "):
		var action := ChessRules.find_action(game.board, code)
		check(not action.is_empty(), "Legal fixture: " + code)
		if action.is_empty(): return
		game.board = ChessRules.apply_action(game.board, action).state
		game.move_log.append(code)

func win(game: GameStub, fate: String = "release") -> void:
	play(game, FIRST)
	check((await game.narrative.settle("black_win")).accepted, "Real first mate settles")
	game.phase = "mate_view"
	check(game.narrative.advance_mate(), "Terminal inspection advances explicitly")
	check((await game.narrative.verdict(fate)).accepted, "Verdict stored before performance")

func migrated_origin(game: GameStub, fen: String) -> void:
	game.board = ChessRules.from_fen(fen)
	game.move_log = ["a2a3", "h7h8"]
	game.profile.session = {"history_trusted": false}
	game.narrative.ensure_match()
	check(game.narrative.recording_offset == 2, "Untrusted old log retained outside new recording")

func death_visit(game: GameStub, repay: bool = false) -> void:
	game.narrative.begin_match(repay)
	migrated_origin(game, "7k/8/5KQ1/8/8/8/8/8 w - - 0 1")
	play(game, "g6g7")
	check((await game.narrative.settle("white_win")).accepted, "Imported live board can reach an authentic new terminal")
	if repay: return
	check(game.narrative.before_death(), "Death snapshots coaching before replacing board")
	game.profile.ledger.deaths += 1
	game.profile.ledger.debt_unlocked = true
	game.phase = "death_intro"
	game.board = ChessRules.from_fen(GameContent.DEATH[0].fen)
	game.save_game()

func _initialize() -> void: call_deferred("run")

func run() -> void:
	var game := new_game()
	var original_board := game.board.to_dict()
	var original_match: Dictionary = game.profile.campaign.current_match.duplicate(true)
	game.narrative.ensure_match()
	check(game.board.to_dict() == original_board and game.profile.campaign.current_match == original_match, "Ensuring a match neither resets the board nor rerolls intent")
	check(not (await game.narrative.settle("black_win")).accepted and game.profile.campaign.first_victory.is_empty(), "Buttons cannot award an ongoing board")
	check(not (await game.narrative.settle("claimed_draw", true)).accepted, "Nonclaimable positions cannot be settled as draws")
	play(game, FIRST)
	check(not (await game.narrative.settle("white_win")).accepted, "Declared result must match rules")
	check((await game.narrative.settle("black_win")).accepted, "Real terminal and authentic complete log accepted")
	check(not (await game.narrative.settle("black_win")).accepted, "Repeated terminal callback is idempotent")
	var first_record: Dictionary = game.profile.campaign.first_victory.duplicate(true)
	game.phase = "mate_view"
	var before_inspect := JSON.stringify(game.profile)
	var terminal_signature := MovePreview.signature(game.board)
	var report: Dictionary = game.narrative.inspect_mate(game.board.cells.find(ChessRules.KING))
	check(report.outcome == "black_win" and report.legal_defences.is_empty(), "Mate inspection derives actual terminal defences")
	for escape: Dictionary in report.escapes: game.narrative.inspect_mate(escape.square)
	for square: int in report.attackers: game.narrative.inspect_mate(square)
	for square in range(64):
		if game.board.cells[square] > 0: game.narrative.inspect_mate(square)
	check(MovePreview.signature(game.board) == terminal_signature and JSON.stringify(game.profile) == before_inspect, "All terminal inspection and defence ghosts are read-only")
	check(game.narrative.advance_mate() and game.phase == "verdict", "Only explicit Continue enters verdict")
	check((await game.narrative.verdict("execute")).accepted and game.profile.fate == "execute", "Execute verdict persisted")
	check(not (await game.narrative.verdict("release")).accepted and game.profile.fate == "execute", "Double verdict cannot overwrite permanent outcome")
	var id: String = game.profile.campaign.current_match.id
	await game.narrative.play_other_continue("execute")
	check(game.phase == "rematch_offer" and game.profile.campaign.current_match.id == id, "Other Continue only offers, never starts next match")
	check(game.get_node("World/Opponent").ghost_hand, "Execute performance leaves only ghost hand")
	check(game.options.any(func(item: Array) -> bool: return item[0] == "到这里就好"), "Rematch has an explicit refusal")
	check(not game.narrative.skip_other_continue(), "First presentation cannot be skipped as a third")
	var before_replay := JSON.stringify(game.profile)
	var narrative_before := JSON.stringify(game.narrative.to_dict())
	var real_log := game.move_log.duplicate()
	check(game.narrative.open_replay(), "Actual saved record opens")
	game.get_node("UI/Root/CoachTable/Replay/Forward").pressed.emit()
	check(game.narrative.replay_ply == 1, "Authored replay button is wired")
	game.narrative.replay_step(1)
	game.narrative.toggle_replay_trial()
	game.narrative.replay_click(ChessRules.square("h2"))
	var trial_move: Dictionary = game.narrative.replay_click(ChessRules.square("g3"))
	check(trial_move.get("ok", false), "Replay starts an independent legal trial from chosen ply")
	check(MovePreview.signature(game.board) == terminal_signature and game.move_log == real_log, "Replay trial never replaces live board or move log")
	game.narrative.replay_step(100)
	game.narrative.toggle_replay_trial()
	check(game.narrative.trial_state == null, "A final replay board cannot be played past terminal")
	game.narrative.close_replay()
	check(JSON.stringify(game.profile) == before_replay and JSON.stringify(game.narrative.to_dict()) == narrative_before, "Closing replay leaves all campaign and director state unchanged")
	var forged: Dictionary = game.profile.campaign.last_record.duplicate(true)
	forged.states[2].cells[0] = ChessRules.QUEEN
	forged.hash = Memory.record_hash(forged)
	check(not game.narrative.open_replay(forged), "Rehashed but unreplayable history cannot be presented as real")
	check(game.narrative.start_rematch(), "Explicit acceptance starts next match")
	check(game.profile.campaign.current_match.intent.variant == "A", "Actual ordinary first victory selects factual A memory")
	check(game.profile.campaign.first_victory.record == first_record.record, "Starting rematch preserves original first victory record")
	play(game, "h2g3 h7g7 a2a4")
	var action := ChessRules.find_action(game.board, "g7g8")
	var remembered: Dictionary = game.narrative.memory_for(action)
	check(remembered.get("old_move", "") == "g7g6" and remembered.get("new_move", "") == "g7g8", "Memory aligns to the real old position and actual new action")
	check(game.narrative.memory_for(action).is_empty(), "One memory emphasis per match")
	var restored = Director.new(game)
	restored.restore(JSON.parse_string(JSON.stringify(game.narrative.to_dict())))
	check(restored.memory_for(action).is_empty(), "Saving and restoring cannot repeat memory emphasis")
	game.profile.ledger.debts = 2
	game.phase = "rematch_offer"
	var before_decline: String = game.profile.campaign.current_match.id
	game.narrative.decline_rematch()
	check(game.profile.ledger.debts == 2 and game.profile.campaign.current_match.id == before_decline, "Declining neither repays nor starts a match")

	for fate: String in ["spare", "release"]:
		var branch := new_game()
		await win(branch, fate)
		await branch.narrative.play_other_continue(fate)
		check(not branch.get_node("World/Opponent").ghost_hand and branch.phase == "rematch_offer", fate + " uses departing living hand")
		check(branch.profile.relic == (fate != "release"), fate + " maintains permanent reward choice")

	var debt := new_game()
	debt.store = SaveStore.new("user://tests/v03_narrative_" + str(Time.get_ticks_usec()))
	await death_visit(debt)
	check(debt.profile.campaign.last_record.moves == ["g6g7"], "Untrusted old history is not fabricated into the new record")
	var frozen := JSON.stringify(debt.profile)
	var disk_before := FileAccess.get_file_as_string(debt.store.root.path_join("profile.json"))
	var receipt: Dictionary = debt.narrative.offer_debt()
	check(receipt.get("destination", "") == "checkpoint", "Missing proven anchor is disclosed as checkpoint return")
	debt.narrative.cancel_debt()
	check(JSON.stringify(debt.profile) == frozen and FileAccess.get_file_as_string(debt.store.root.path_join("profile.json")) == disk_before, "Prepare and cancel leave both profile and disk bytes unchanged")
	check(not (await debt.narrative.return_from_death()), "Unwon and unborrowed death cannot return")
	debt.narrative.offer_debt()
	var old_intent: Dictionary = debt.profile.campaign.current_match.intent.duplicate(true)
	var old_id: String = debt.profile.campaign.current_match.id
	var credit: Dictionary = (await debt.narrative.confirm_debt())
	check(credit.accepted and credit.returned and debt.profile.ledger.debts == 1 and debt.phase == "battle", "Confirmed receipt returns and charges exactly once")
	check(debt.profile.campaign.current_match.id != old_id and debt.profile.campaign.current_match.intent == old_intent, "Return changes settlement identity but keeps fixed intent")
	check(SaveStore.same_state(debt.board, Prologue.checkpoint()) and debt.move_log == Prologue.COUNTER, "Fallback return restores all checkpoint rights and log")
	check(not (await debt.narrative.confirm_debt()).accepted and not (await debt.narrative.return_from_death()), "Repeated return and confirm callbacks are harmless")
	check(debt.save_ok, "Director schema survives actual SaveStore writes")
	var disk := SaveStore.new(debt.store.root).load_profile()
	check(disk.ledger.debts == 1 and disk.campaign.current_match.id == debt.profile.campaign.current_match.id, "Fresh store reads committed receipt and new match")
	# Restore the durable intermediate receipt, before the return happened.
	var intermediate: Dictionary = debt.saved[-2]
	var interrupted := new_game()
	interrupted.profile = intermediate.duplicate(true)
	interrupted.board = BoardState.from_dict(intermediate.session.board)
	interrupted.move_log = intermediate.session.move_log.duplicate()
	interrupted.phase = intermediate.session.phase
	interrupted.narrative.restore(intermediate.session.narrative)
	check((await interrupted.narrative.return_from_death()) and interrupted.profile.ledger.debts == 1, "Interrupted confirmed loan resumes without another debt")

	var honest := new_game()
	await death_visit(honest)
	honest.phase = "death"
	honest.board = ChessRules.apply_action(honest.board, ChessRules.find_action(honest.board, "g6g7")).state
	honest.phase = "revival"
	check((await honest.narrative.return_from_death()) and honest.profile.ledger.debts == 0, "Actual orthodox death puzzle win returns without borrowing")

	var repayment := new_game()
	repayment.profile.ledger.debts = 2
	await death_visit(repayment, true)
	check(repayment.phase == "repayment_done" and repayment.profile.ledger.debts == 1, "Actual repayment loss finishes directly and repays one")
	check(not repayment.narrative.before_death() and repayment.narrative.offer_debt().is_empty(), "Repayment loss cannot open borrowing loop")
	check(not (await repayment.narrative.verdict("execute")).accepted, "Repayment loss gives no victory or verdict")
	var draw := new_game()
	draw.profile.ledger.debts = 2
	draw.narrative.begin_match(true)
	migrated_origin(draw, "7K/8/8/8/8/8/Rk6/8 b - - 0 1")
	play(draw, "b2a2")
	check((await draw.narrative.settle("dead_position")).accepted and draw.profile.ledger.debts == 1 and draw.phase == "repayment_done", "Actual legal draw repays once and ends")
	check(draw.profile.campaign.first_victory.is_empty() and not (await draw.narrative.verdict("spare")).accepted, "Draw never awards first victory")
	var claimed := new_game()
	claimed.profile.ledger.debts = 1
	claimed.narrative.begin_match(true)
	migrated_origin(claimed, "7K/8/8/8/8/8/8/kr6 b - - 99 1")
	play(claimed, "b1b2")
	check(not (await claimed.narrative.settle("claimed_draw")).accepted, "Claimable position waits for explicit draw claim")
	check((await claimed.narrative.settle("claimed_draw", true)).accepted and claimed.profile.ledger.debts == 0, "Explicit legal draw claim settles repayment")
	var anchored := new_game()
	play(anchored, "h2g3 h7g7")
	var anchor_state := anchored.board.copy()
	var anchor_log := anchored.move_log.duplicate()
	anchored.coach.history.capture(anchored.board, anchored.move_log, anchored.coach.intent, {"evasions": 1})
	var proof := CoachSolver.new().solve(anchored.board, anchored.coach.intent, 1200)
	check(proof.get("status", "") == "proven", "Recovery fixture has an actually verified local win")
	anchored.coach.history.mark_proven(proof)
	play(anchored, " ".join(Array(LOSS.split(" ")).slice(2)))
	check((await anchored.narrative.settle("white_win")).accepted, "Full legal 74-half-move game really ends in player loss")
	check(anchored.narrative.before_death(), "Actual full-log loss captures local proven coaching")
	anchored.board = ChessRules.from_fen(GameContent.DEATH[0].fen)
	anchored.phase = "death_intro"
	var local_receipt: Dictionary = anchored.narrative.offer_debt()
	check(local_receipt.get("destination", "") == "anchor", "Receipt names the real local proven anchor")
	check((await anchored.narrative.confirm_debt()).accepted, "Local-anchor loan accepted")
	check(SaveStore.same_state(anchored.board, anchor_state) and anchored.move_log == anchor_log, "Death return restores actual local board, rights, clocks and log")
	check(anchored.campaign_evasions == 1 and anchored.coach.hint_level == 2, "Death return restores guidance context without resetting learned hint level")
	var retry_save := new_game()
	play(retry_save, FIRST)
	var unsettled := JSON.stringify(retry_save.profile)
	retry_save.fail_save = true
	check(not (await retry_save.narrative.settle("black_win")).accepted and JSON.stringify(retry_save.profile) == unsettled, "Settlement write failure rolls back memory state")
	retry_save.fail_save = false
	check((await retry_save.narrative.settle("black_win")).accepted, "Failed settlement can retry with same match identity")
	retry_save.phase = "verdict"
	var undecided := JSON.stringify(retry_save.profile)
	retry_save.fail_save = true
	check(not (await retry_save.narrative.verdict("execute")).accepted and retry_save.phase == "verdict" and JSON.stringify(retry_save.profile) == undecided, "Failed verdict save leaves the choice concrete and retryable")
	retry_save.fail_save = false
	check((await retry_save.narrative.verdict("execute")).accepted, "Verdict retry succeeds without double award")
	var failed_loan := new_game()
	await death_visit(failed_loan)
	failed_loan.narrative.offer_debt()
	var unborrowed := JSON.stringify(failed_loan.profile)
	failed_loan.fail_save = true
	check(not (await failed_loan.narrative.confirm_debt()).accepted and JSON.stringify(failed_loan.profile) == unborrowed and not failed_loan.narrative.pending_loan.is_empty(), "Failed receipt save keeps the original profile and pending confirmation")
	failed_loan.fail_save = false
	check((await failed_loan.narrative.confirm_debt()).accepted and failed_loan.profile.ledger.debts == 1, "Receipt save retry charges once and returns")

	var stage := new_game()
	await win(stage)
	stage.narrative.restore(stage.narrative.to_dict())
	check(stage.phase == "rematch_offer" and stage.profile.fate == "release", "Interrupted verdict presentation resumes at choice without undoing fate")
	stage.narrative.continue_started = ["one", "two", stage.profile.campaign.current_match.id]
	stage.phase = "other_continue"
	check(stage.narrative.skip_other_continue(), "Third presentation exposes skip without changing match")

	var report_out := {"scope": "isolated_director_with_real_rules_save_and_authored_replay_controls", "checks": checks, "failures": failures}
	DirAccess.make_dir_recursive_absolute("res://tests/output")
	var file := FileAccess.open("res://tests/output/v03_narrative.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(report_out, "  "))
	file.close()
	print(JSON.stringify(report_out))
	for instance: Node in games: instance.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)

