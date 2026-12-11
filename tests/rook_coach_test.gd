extends SceneTree
## Regression of H using the same opponent, clock and history as a live game.
const POSITION := "3r4/8/8/8/5k2/8/4K3/8 "
var checks := 0
var failures: Array[String] = []
var lines := []

func expect(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		failures.append(why)
		printerr("FAIL ",why)

func exercise(turn: String, loan: int, mode: String, count: int) -> void:
	var s := ChessRules.from_fen(POSITION+turn+" - - 0 1")
	s.black_relic = loan
	s.repetition = {ChessRules.position_key(s):count}
	var intent := {"mode":mode,"variant":"first","seed":0}
	var last := 17
	var row := {"turn":turn,"loan":loan,"mode":mode,"visits":count,"moves":[],"max_ms":0}
	for ply in range(13):
		if not ChessRules.evaluate_outcome(s).is_empty(): break
		var before := JSON.stringify(s.to_dict())
		var action: Dictionary
		if s.turn == 1:
			action = OpponentPolicy.new().choose(s,intent)
		else:
			var samples := [CoachSession.decision_sample(s,intent)]
			var checking := CoachSession.stall_reason(s,samples,{},{})
			expect(not checking.offer_recovery and checking.kind != "draw_move","unwanted interruption while checking")
			var solver := CoachSolver.new()
			var result := solver.solve(s,intent,1200)
			row.max_ms = maxi(row.max_ms,result.elapsed_ms)
			expect(result.status == "proven" and not result.timed_out and result.get("source","") == "krk","missing exact rook proof")
			expect(result.distance < last and result.distance > 0,"not progressing")
			expect(solver.verify_line(s,intent,result.line),"claimed win failed replay")
			expect(not result.reason.is_empty(),"no rook lesson")
			expect(ChessAI.new().choose(s,2,false) == result.move,"free suggestion disagrees")
			var advice := CoachSession.stall_reason(s,samples,result,{})
			expect(not advice.offer_recovery and advice.kind in ["rook_finish","mate_in_one"],"winning position advised a draw or undo")
			last = result.distance
			action = result.move
		expect(before==JSON.stringify(s.to_dict()),"analysis changed board")
		if action.is_empty():
			expect(false,"missing move")
			return
		var validated := ChessRules.apply_action(s,action)
		expect(validated.ok,"illegal move")
		if not validated.ok: return
		row.moves.append(ChessRules.uci(action))
		expect(RookGuide.distance(validated.state) < RookGuide.distance(s),"nondecreasing distance")
		s = BoardState.from_dict(JSON.parse_string(JSON.stringify(validated.state.to_dict())))
		expect(s.black_relic == loan,"hint wasted conversion")
	expect(ChessRules.evaluate_outcome(s)=="black_win","did not mate")
	row["outcome"] = ChessRules.evaluate_outcome(s)
	lines.append(row)

func _initialize() -> void:
	for turn in ["w","b"]:
		for loan in [0,1]:
			for mode in ["guided","free"]:
				for count in [1,2]:
					exercise(turn,loan,mode,count)
	var state := ChessRules.from_fen(POSITION+"b - - 0 1")
	state.black_relic = 1
	state.repetition = {ChessRules.position_key(state):1}
	var conversion := ChessRules.find_action(state,"d8e8c")
	expect(not conversion.is_empty(),"player conversion must remain legal")
	var preview := MovePreview.inspect(state,conversion)
	expect(preview.outcome=="dead_position" and preview.text.contains("和棋") and preview.text.contains("车"),"show conversion cost before commitment")
	expect(state.black_relic==1 and state.cells.has(-ChessRules.ROOK),"preview spent conversion")
	var converted := ChessRules.apply_action(state,conversion)
	expect(converted.ok and ChessRules.evaluate_outcome(converted.state)=="dead_position","voluntary dead position")
	var solver := CoachSolver.new()
	expect(solver.solve(converted.state).status=="terminal","converted draw cannot win")
	state.halfmove = 149
	expect(solver.solve(state,{},15).status != "proven","75 moves cannot be bypassed")
	state.halfmove = 150
	expect(solver.solve(state).status == "terminal","automatic draw")
	state.halfmove = 0
	state.repetition[ChessRules.position_key(state)] = 5
	expect(solver.solve(state).status=="terminal","fivefold")
	var report := {"checks":checks,"lines":lines,"failures":failures}
	DirAccess.make_dir_recursive_absolute("res://tests/output")
	var file := FileAccess.open("res://tests/output/rook_coach.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"  "))
	file.close()
	print(JSON.stringify({"checks":checks,"lines":lines.size(),"failures":failures}))
	quit(0 if failures.is_empty() else 1)
