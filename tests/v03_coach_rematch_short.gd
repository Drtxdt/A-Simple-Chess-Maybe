extends SceneTree
## Audit the actual remembered rematch nodes for overlooked immediate/two-move wins.
var failures: Array = []
var checked := 0
var short_cases := 0

func _initialize() -> void:
	var report: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/output/coach_actual_memory.json"))
	for item: Dictionary in report.cases:
		var initial := Prologue.checkpoint()
		for code: String in item.first.slice(2): initial = ChessRules.apply_unchecked(initial,ChessRules.find_action(initial,code),true)
		var first := EncounterMemory.make_record(Prologue.checkpoint(),item.first,initial,{"variant":"first"})
		var intent := {"mode":"guided","variant":item.variant,"seed":1,"preferred_evasion":item.evasion,
			"memory_changes":EncounterMemory.changes_for(first,item.variant)}
		var policy := OpponentPolicy.new()
		var solver := CoachSolver.new(policy)
		var state := Prologue.checkpoint()
		for code: String in item.second.slice(2):
			if state.turn == -1:
				checked += 1
				var witness := short_line(state,policy,intent)
				if not witness.is_empty():
					short_cases += 1
					var proof := solver.solve(state,intent)
					if proof.status != "proven" or proof.distance > (witness.size()+1)/2:
						failures.append({"evasion":item.evasion,"variant":item.variant,"state":state.to_dict(),"witness":witness,"advice":proof.line})
			state = ChessRules.apply_unchecked(state,ChessRules.find_action(state,code),true)
	var output := {"nodes":checked,"two_or_fewer":short_cases,"failures":failures}
	var file := FileAccess.open("res://tests/output/coach_rematch_short.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(output,"  "))
	file.close()
	print(JSON.stringify(output))
	quit(0 if failures.is_empty() else 1)

func direct_mate(state: BoardState) -> String:
	for action: Dictionary in ChessRules.legal_actions(state):
		var next := ChessRules.apply_unchecked(state,action,true)
		if ChessRules.in_check(next,1) and ChessRules.evaluate_outcome(next) == "black_win": return ChessRules.uci(action)
	return ""

func short_line(state: BoardState,policy: OpponentPolicy,intent: Dictionary) -> Array:
	var mate := direct_mate(state)
	if mate != "": return [mate]
	for action: Dictionary in ChessRules.legal_actions(state):
		var after := ChessRules.apply_unchecked(state,action,true)
		if ChessRules.evaluate_outcome(after) != "": continue
		var reply := policy.choose(after,intent)
		var next := ChessRules.apply_unchecked(after,reply,true)
		if ChessRules.evaluate_outcome(next) != "": continue
		mate = direct_mate(next)
		if mate != "": return [ChessRules.uci(action),ChessRules.uci(reply),mate]
	return []
