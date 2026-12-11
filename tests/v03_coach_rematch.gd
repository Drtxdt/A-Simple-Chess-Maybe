extends SceneTree
var failures: Array = []
var checks := 0
func demand(condition: bool,message: String) -> void:
	checks += 1
	if not condition: failures.append(message)
func _initialize() -> void:
	var report := {"variants":{},"failures":failures}
	var preferred := {"A":"h2g3","B":"h2g2","C":"h2g1","D":"h2g1"}
	for name: String in ["A","B","C","D"]:
		var policy := OpponentPolicy.new()
		var solver := CoachSolver.new(policy)
		var intent := {"mode":"guided","variant":name,"seed":7,"preferred_evasion":preferred[name]}
		var state := Prologue.checkpoint()
		var moves: Array = []
		var previous := 99
		for decision in range(8):
			var proof := solver.solve(state,intent)
			demand(proof.status=="proven",name+" missing hint")
			if proof.status != "proven": break
			demand(proof.distance<previous,name+" nondecreasing route")
			previous = proof.distance
			moves.append(ChessRules.uci(proof.move))
			state = ChessRules.apply_action(state,proof.move).state
			if ChessRules.evaluate_outcome(state) != "": break
			var reply := policy.choose(state,intent)
			demand(not reply.is_empty(),name+" missing white reply")
			if reply.is_empty(): break
			moves.append(ChessRules.uci(reply))
			state = ChessRules.apply_action(state,reply).state
			if ChessRules.evaluate_outcome(state) != "": break
		demand(ChessRules.evaluate_outcome(state)=="black_win",name+" no actual mate")
		if name == "D":
			demand(state.black_relic==1,"D should retain the unused conversion")
			demand(absi(state.cells[state.last_move.to])==ChessRules.ROOK,"D ordinary rook should deliver mate")
		report.variants[name] = {"moves":moves,"outcome":ChessRules.evaluate_outcome(state)}
	var old := {
		"A":["h2g3","a2h2","g3h3","h2h1c"],
		"B":["h2g2","a2a4c","d6f4","f4g3"],
		"C":["h2g1","a2a7","f7h6","a7h7c"],
		"D":["h2g1","a2a4c","d6f4","f7g5"]}
	for name: String in old:
		var policy := OpponentPolicy.new()
		var state := Prologue.checkpoint()
		var changed := false
		for i in range(old[name].size()):
			var action := ChessRules.find_action(state,old[name][i])
			if action.is_empty():
				changed = true
				break
			state = ChessRules.apply_action(state,action).state
			if i==old[name].size()-1:
				changed = ChessRules.evaluate_outcome(state) != "black_win"
				break
			var response := policy.choose(state,{"mode":"guided","variant":name})
			if response.is_empty(): break
			state = ChessRules.apply_action(state,response).state
		demand(changed,name+" can mechanically copy the old win")
	report["checks"] = checks
	var file := FileAccess.open("res://tests/output/coach_rematch.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"  "))
	file.close()
	print(JSON.stringify(report))
	quit(0 if failures.is_empty() else 1)
