extends SceneTree
## Pure-rule witnesses. Prefix choices are fixtures, not forced responses.
var failures: Array[String] = []
var checks := 0
var traces := {}
var policy := OpponentPolicy.new()
var solver := CoachSolver.new(policy)

func expect(ok: bool, context: String) -> bool:
	checks += 1
	if not ok:
		failures.append(context)
		printerr("FAIL: ",context)
	return ok

func follow(prefix: Array, rematch := false) -> void:
	var state := OpeningFreedom.plain_opening()
	var history: Array = []
	var intent := {"variant":"D" if rematch else "first"}
	if rematch:
		var earlier := state.copy()
		var line := ["e4b7","h5g4","b7g2","g4f5","a2f2"]
		for code: String in line:
			if code == "g4f5":
				expect(ChessRules.uci(policy.choose(earlier,intent)) == code,"Variant alone invented a memory")
			earlier = ChessRules.apply_action(earlier,ChessRules.find_action(earlier,code)).state
		var record := EncounterMemory.make_record(state,line,earlier)
		intent.memory_changes = EncounterMemory.changes_for(record,"D")
		expect(intent.memory_changes.size() == 1, "Missing real f2 memory")
		record.hash = "corrupt"
		expect(EncounterMemory.changes_for(record,"D").is_empty(),"Invented memory from damaged evidence")
	for ply in range(7):
		if not ChessRules.evaluate_outcome(state).is_empty(): break
		var before := state.to_dict()
		var old := history.duplicate()
		var name: String = prefix[ply] if ply < prefix.size() else OpeningFreedom.suggestion(history,rematch)
		if not expect(not name.is_empty(), "Missing witness after "+str(history)): return
		if ply >= prefix.size():
			if state.turn == 1:
				var chosen := policy.choose(state,intent)
				expect(not chosen.is_empty() and ChessRules.uci(chosen) == name,"Production reply mismatch at "+str(history)+" expected "+name+" actual "+str(chosen))
			else:
				var witnessed := false
				for candidate: Dictionary in OpeningFreedom.candidates(state):
					if candidate.line[0] == name and solver.verify_line(state,intent,candidate.line):
						witnessed = true
						break
				expect(witnessed,"No advice verified by production opponent at "+str(history))
		expect(state.to_dict() == before and old == history,"Probe mutated state or history")
		var action := ChessRules.find_action(state,name)
		if not expect(not action.is_empty(),"Illegal "+name+" after "+str(history)): return
		var result := ChessRules.apply_action(state,action)
		if not expect(result.ok,"Refused "+name): return
		state = result.state
		history.append(name)
		expect(state.white_relic == 0 and state.black_relic == 0 and not state.cells.has(7) and not state.cells.has(-7),"Unexpected power")
		expect(state.cells.count(6) == 1 and state.cells.count(-6) == 1,"Either king absent")
		if history[0] == "e4b7":
			expect(not state.cells.has(ChessRules.ROOK),"Missing rook respawned")
			if ply == 0:
				expect(result.capture == ChessRules.ROOK and not result.check,"Qxb7 captures without check")
			elif ply == 2 and history[1] == "h5g4" and history[2] == "b7g2":
				expect(result.check,"Qg2 gives check")
	expect(ChessRules.evaluate_outcome(state) == "black_win" and ChessRules.in_check(state,1) and ChessRules.legal_actions(state).is_empty(),"Not a real mate "+str(history))
	expect(history.size() <= (7 if prefix.size()==3 else 5),"Witness too long "+str(history))
	expect(OpeningFreedom.suggestion(history,rematch) == "","Advice after end")
	traces[" ".join(prefix)+(" rematch" if rematch else "")] = " ".join(history)

func check_rebuild() -> void:
	var intent := {"variant":"first","mode":"guided","seed":0}
	var history := CoachHistory.new()
	var path := ["e4b7","h5g4","b7g2","g4f5"]
	var state := OpeningFreedom.plain_opening()
	for i in range(path.size()):
		state = ChessRules.apply_action(state,ChessRules.find_action(state,path[i])).state
		if state.turn == -1:
			history.capture(state,path.slice(0,i+1),intent,{"theme":"hall"})
	var payload: Dictionary = JSON.parse_string(JSON.stringify(history.to_dict()))
	var restored := CoachSession.rebuild_history(payload,intent)
	expect(restored.rebuild.trusted and restored.snapshots.size()==2 and restored.rebuild.proven==2,"Ordinary anchors not rebuilt")
	expect(restored.checkpoint.get("move_log",[]) == path.slice(0,2),"Checkpoint incorrectly switched to cannon")
	payload.snapshots[-1].move_log[1] = "b7h7c"
	expect(not CoachSession.rebuild_history(payload,intent).rebuild.trusted,"Forged cannon history trusted")

func _initialize() -> void:
	var start := OpeningFreedom.plain_opening()
	var starts := ChessRules.legal_actions(start).map(ChessRules.uci)
	expect(starts.size()==56,"Unexpected initial choices")
	expect(not OpeningFreedom.is_plain([]) and not OpeningFreedom.is_plain(["bogus"]),"Invalid branch")
	for first: String in starts:
		if first == "e4h7":
			expect(not OpeningFreedom.is_plain([first]) and OpeningFreedom.suggestion([first]).is_empty(),"Canon changed")
		else:
			expect(OpeningFreedom.is_plain([first]),"Should be playable "+first)
			follow([first])
	follow(["e4b7"],true)
	var taken: BoardState = ChessRules.apply_action(start,ChessRules.find_action(start,"e4b7")).state
	var answers := ChessRules.legal_actions(taken)
	expect(answers.size() == 13,"White options after capture")
	for response: Dictionary in answers:
		follow(["e4b7",ChessRules.uci(response)])
		var s := ChessRules.apply_unchecked(taken,response,true)
		for m: Dictionary in ChessRules.legal_actions(s):
			var t := ChessRules.apply_unchecked(s,m,true)
			if ChessRules.in_check(t,1):
				expect(not ChessRules.legal_actions(t).is_empty(),"Unexpected faster mate "+str(m))
	var chase: BoardState = ChessRules.apply_action(taken,ChessRules.find_action(taken,"h5g4")).state
	var alternatives := ChessRules.legal_actions(chase)
	expect(alternatives.size() == 51,"Unexpected black second move count "+str(alternatives.size()))
	for second: Dictionary in alternatives:
		follow(["e4b7","h5g4",ChessRules.uci(second)])
	var net: BoardState = ChessRules.apply_action(chase,ChessRules.find_action(chase,"b7g2")).state
	var escapes := ChessRules.legal_actions(net).map(ChessRules.uci)
	escapes.sort()
	expect(escapes == ["g4f5","g4h4","g4h5"],"Wrong escapes "+str(escapes))
	for escape: String in escapes: follow(["e4b7","h5g4","b7g2",escape])
	expect(OpeningFreedom.suggestion(["e4b7","h5g4","b7g2","g4f5","a2a3"]).is_empty(),"Old advice after deviation")
	expect(OpeningFreedom.suggestion(["a2g2","e6f7"]).is_empty(),"Old advice from another history")
	check_rebuild()
	var report := {"checks":checks,"failures":failures,"openings":starts.size(),"rook_capture_replies":answers.size(),"next_black_options":alternatives.size(),"witnesses":traces}
	DirAccess.make_dir_recursive_absolute("res://tests/output")
	var f := FileAccess.open("res://tests/output/opening_freedom.json",FileAccess.WRITE)
	f.store_string(JSON.stringify(report,"  "))
	f.close()
	print(JSON.stringify({"checks":checks,"failures":failures}))
	print("Opening freedom: ",checks," checks, ",failures.size()," failures. ",starts.size()," openings, ",answers.size()," replies to Qxb7, ",alternatives.size()," choices after Kg4.")
	quit(0 if failures.is_empty() else 1)
