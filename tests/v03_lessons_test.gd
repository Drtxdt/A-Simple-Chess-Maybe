extends SceneTree

const Lessons = preload("res://scripts/core/lesson_model.gd")
var checks := 0
var failures: Array[String] = []
var evidence: Array = []

func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures.append(message)
		printerr("FAIL: ", message)

func attempt(uci: String) -> Dictionary:
	return {"from": ChessRules.square(uci.left(2)), "to": ChessRules.square(uci.substr(2, 2)),
		"kind": "cannon" if uci.ends_with("c") else "move",
		"promotion": ChessRules.LETTERS.find(uci[4]) if uci.length() == 5 and not uci.ends_with("c") else 0}

func result_for(before: BoardState, uci: String, item: Dictionary, context: Dictionary = {}) -> Dictionary:
	var action := ChessRules.find_action(before, uci)
	check(not action.is_empty(), "Legal authored move " + uci)
	if action.is_empty(): return {"legal": false, "success": false, "status": "invalid", "details": {}, "context": {}, "reply": {}}
	var after: BoardState = ChessRules.apply_action(before, action).state
	return Lessons.evaluate(before, action, after, item, context)

func test_tutorial() -> void:
	check(GameContent.TUTORIAL.size() == 8, "Eight compact lessons retained")
	check(GameContent.TUTORIAL[0].objective == "king_safe" and GameContent.TUTORIAL[1].objective == "escape_check" and GameContent.TUTORIAL[2].objective == "mate", "Royal safety and actual mate taught first")
	for index in range(GameContent.TUTORIAL.size()):
		var item := Lessons.get_lesson(index)
		var board := Lessons.state_for(item)
		check(SaveStore.valid_board(board.to_dict()), "Tutorial has valid kings and rights " + item.name)
		check(not board.cells.has(ChessRules.CANNON) and not board.cells.has(-ChessRules.CANNON), "Tutorial does not spoil the cannon " + item.name)
		check(result_for(board, item.move, item).success, "Tutorial hint achieves actual goal " + item.name)
	var king_item := Lessons.get_lesson(0)
	var king_board := Lessons.state_for(king_item)
	var protected_capture := Lessons.explain_attempt(king_board, attempt("e5d4"), king_item)
	check(not protected_capture.legal and protected_capture.details.guards.has(ChessRules.square("e3")), "First lesson explains the guarding white king")
	check(result_for(king_board, "e5f6", king_item).success, "Another safe king move also passes")
	var evasion := Lessons.get_lesson(1)
	check(result_for(Lessons.state_for(evasion), "e1f1", evasion).success, "Move king instead of bishop also evades")
	var mate_item := Lessons.get_lesson(2)
	var check_only := result_for(Lessons.state_for(mate_item), "g6h6", mate_item)
	check(check_only.legal and not check_only.success and check_only.details.legal_defences.size() > 0, "A check with escapes does not pass mate lesson")
	var mate_board := ChessRules.apply_action(Lessons.state_for(mate_item), attempt(mate_item.move)).state as BoardState
	var report := Lessons.mate_report(mate_board)
	check(report.outcome == "black_win" and report.escapes.all(func(row: Dictionary) -> bool: return not row.safe), "Terminal inspector explains every adjacent square")
	var untouched := JSON.stringify(mate_board.to_dict())
	var shadow := Lessons.trial_defence(mate_board, attempt("h8g8"))
	check(shadow.get("readonly", false) and not shadow.legal and not shadow.guards.is_empty(), "Terminal king can be tried only as an unsafe shadow")
	check(JSON.stringify(mate_board.to_dict()) == untouched, "Terminal inspection never changes the game")
	var pawn_item := Lessons.get_lesson(7)
	for uci: String in ["d6d5", "d6e5", "f6f5", "f6e5"]:
		check(result_for(Lessons.state_for(pawn_item), uci, pawn_item).success, "Pawn forward and capture alternatives " + uci)
	var queen_item := Lessons.get_lesson(6)
	check(not ChessRules.in_check(Lessons.state_for(queen_item), 1), "Queen lesson fixes the old wrong-turn king check")

func test_cannon(variant: int) -> void:
	var item := Lessons.get_exercise(0, variant)
	var board := Lessons.state_for(item)
	var baseline := JSON.stringify(board.to_dict())
	var answer := result_for(board, item.move, item)
	check(answer.success and answer.details.screen_count == 1 and answer.details.converted, "Cannon actual capture with one screen " + str(variant))
	check(JSON.stringify(board.to_dict()) == baseline, "Cannon evaluation is pure")
	var wrong := result_for(board, item.wrong_move, item)
	check(wrong.legal and not wrong.success, "Ordinary rook move is legal but does not teach conversion")
	if variant == 0:
		var ordinary := ChessRules.apply_action(board, ChessRules.find_action(board, "b2b3")).state as BoardState
		var converted := ChessRules.apply_action(board, ChessRules.find_action(board, "b2b3c")).state as BoardState
		check(ordinary.cells[ChessRules.square("b3")] == -4 and converted.cells[ChessRules.square("b3")] == -7, "Same landing square retains chosen shape")
		check(ordinary.black_relic == 1 and converted.black_relic == 0, "Only committed conversion consumes one loan")
		check(ChessRules.find_action(board, "b2h2").is_empty(), "Normal rook cannot cross the screen")
	else:
		check(result_for(board, "d2g2c", item).success, "Transfer accepts another actual big-piece capture")
	evidence.append({"exercise": item.id, "variant": variant, "details": answer.details})

func test_promotion(variant: int) -> void:
	var item := Lessons.get_exercise(1, variant)
	var board := Lessons.state_for(item)
	var answer := result_for(board, item.move, item)
	check(answer.status == "continue" and not answer.success, "Promotion alone does not prematurely finish practice")
	if answer.status != "continue": return
	var promoted := ChessRules.apply_action(board, ChessRules.find_action(board, item.move)).state as BoardState
	var proofs: Array = answer.details.all_reply_proofs
	check(proofs.size() == ChessRules.legal_actions(promoted).size() and not proofs.is_empty(), "Every legal defence to the promotion fork verified")
	for proof: Dictionary in proofs:
		var after_reply := ChessRules.apply_action(promoted, proof.reply).state as BoardState
		var context: Dictionary = answer.context.duplicate(true)
		context.reply = proof.reply
		var capture_result := result_for(after_reply, ChessRules.uci(proof.capture), item, context)
		check(capture_result.success, "Actual following knight capture completes practice " + ChessRules.uci(proof.reply))
	var shown_reply := ChessRules.apply_action(promoted, answer.reply).state as BoardState
	var profile := SaveStore.fresh_profile()
	profile.session = {"phase": "practice", "board": shown_reply.to_dict(), "move_log": [item.move, ChessRules.uci(answer.reply)], "lesson_context": answer.context}
	var store := SaveStore.new("user://tests/v03_lessons_" + str(Time.get_ticks_usec()))
	check(store.save_profile(profile), "Fork followup saves after the actual white reply")
	var restored := SaveStore.new(store.root).load_profile()
	check(result_for(BoardState.from_dict(restored.session.board), answer.next_hint, item, restored.session.lesson_context).success, "Reloaded fork context accepts the actual followup capture")
	check(restored.practice.is_empty() and restored.fate == "" and restored.ledger.debts == 0, "Exercise preview does not award a victory or record a debt")
	for suffix: String in ["q", "r", "b"]:
		var other := result_for(board, str(item.move).left(4) + suffix, item)
		check(other.status != "continue" and not other.success, "Only the knight creates this forcing fork " + suffix)
		check(not other.reply.is_empty(), "Wrong promotion has a validated cannon escape example")
		var alternative := ChessRules.apply_action(board, ChessRules.find_action(board, str(item.move).left(4) + suffix)).state as BoardState
		check(not ChessRules.find_action(alternative, ChessRules.uci(other.reply)).is_empty(), "Counterexample reply is legal")
	evidence.append({"exercise": item.id, "variant": variant, "reply_count": proofs.size(), "reply": ChessRules.uci(answer.reply), "followup": answer.next_hint})

func test_castle(variant: int) -> void:
	var item := Lessons.get_exercise(2, variant)
	var board := Lessons.state_for(item)
	var answer := result_for(board, item.move, item)
	check(answer.success and answer.details.king_path.size() == 3, "Both castling destinations produce coordination")
	check(answer.details.king_path.all(func(row: Dictionary) -> bool: return not row.attacked), "Start crossing and landing squares actually safe")
	check(not answer.details.new_targets.is_empty(), "Rook obtains a concrete new attack")
	check(not result_for(board, item.wrong_move, item).success, "Ordinary king move is not coordinated castling")
	var spent := board.copy()
	spent.castling = 0
	check(ChessRules.find_action(spent, item.move).is_empty(), "Used castling rights cannot be replayed")
	if variant == 0:
		var crossed := board.copy()
		crossed.cells[ChessRules.square("a3")] = ChessRules.BISHOP
		check(not ChessRules.in_check(crossed, -1) and ChessRules.is_attacked(crossed, ChessRules.square("f8"), 1), "Crossing-only attack fixture")
		check(ChessRules.find_action(crossed, item.move).is_empty(), "Cannot castle through attack even if destination safe")
		var checked := board.copy()
		checked.cells[ChessRules.square("e3")] = ChessRules.ROOK
		check(ChessRules.in_check(checked, -1) and ChessRules.find_action(checked, item.move).is_empty(), "Cannot castle out of check")
	evidence.append({"exercise": item.id, "variant": variant, "details": answer.details})

func test_en_passant(variant: int) -> void:
	var item := Lessons.get_exercise(3, variant)
	var board := Lessons.state_for(item)
	var answer := result_for(board, item.move, item)
	check(answer.success and answer.details.vacated.size() == 2, "Both pawn positions leave the cannon line")
	check(answer.details.before_lines[0].screens.size() == 2 and answer.details.after_lines[0].screens.is_empty(), "Two screens become zero, never one")
	var wrong := Lessons.explain_attempt(board, attempt(item.wrong_move), item)
	check(not wrong.legal and wrong.details.after_lines[0].screens.size() == 1 and wrong.details.after_lines[0].attacking, "Just advancing own pawn exposes exact single-screen cannon check")
	var alternative := result_for(board, item.safe_alternative, item)
	check(alternative.legal and not alternative.success and alternative.details.en_passant_expired, "Moving king is legal but expires the opportunity")
	var expired := board.copy()
	expired.en_passant = -1
	check(ChessRules.find_action(expired, item.move).is_empty(), "Expired en passant cannot be fabricated")
	check(not Lessons.explain_attempt(expired, attempt(item.move), item).legal, "Expired right has explicit explanation")
	evidence.append({"exercise": item.id, "variant": variant, "details": answer.details})

func _initialize() -> void:
	test_tutorial()
	for variant in range(2):
		for index in range(4):
			var item := Lessons.get_exercise(index, variant)
			check(SaveStore.valid_board(Lessons.state_for(item).to_dict()), "Exercise state legal " + item.name)
			check(item.has("wrong_move"), "Each exercise has an explicit misconception")
		test_cannon(variant)
		test_promotion(variant)
		test_castle(variant)
		test_en_passant(variant)
	var report := {"checks": checks, "failures": failures, "evidence": evidence, "engine": Engine.get_version_info().string}
	DirAccess.make_dir_recursive_absolute("res://tests/output")
	var file := FileAccess.open("res://tests/output/v03_lessons.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(report, "  "))
	file.close()
	print(JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)
