extends SceneTree
func _initialize() -> void:
	var policy := OpponentPolicy.new()
	var solver := CoachSolver.new(policy)
	var input: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/v03/goal_baseline.json"))
	var missing: Array = []
	var author := "--author" in OS.get_cmdline_user_args()
	for node: Dictionary in input.decisions:
		var state := Prologue.checkpoint()
		for code: String in str(node.moves).split(" ").slice(2): state = ChessRules.apply_unchecked(state,ChessRules.find_action(state,code),true)
		var found: Array = []
		for move: Dictionary in ChessRules.legal_actions(state):
			var after := ChessRules.apply_unchecked(state,move,true)
			if ChessRules.evaluate_outcome(after) == "black_win":
				found = [ChessRules.uci(move)]
				break
			if ChessRules.evaluate_outcome(after) != "": continue
			var reply := policy.choose(after,{})
			var next := ChessRules.apply_unchecked(after,reply,true)
			if ChessRules.evaluate_outcome(next) != "": continue
			var tail := solver._mate_in_one(next)
			if not tail.is_empty():
				found = [ChessRules.uci(move),ChessRules.uci(reply)]+tail
				break
		var proof := solver.solve(state,{},100)
		if not found.is_empty() and (proof.status != "proven" or int(proof.distance) > (found.size()+1)/2):
			missing.append({"prefix":node.moves,"line":found,"state":state.to_dict(),"hint":proof.line})
			if author:
				var next := state.copy()
				for i in range(found.size()):
					var key := ChessRules.position_key(next)
					if next.turn == -1:
						if not policy.graph.variants.first.black.has(key): policy.graph.variants.first.black[key] = []
						policy.graph.variants.first.black[key].push_front({"line":found.slice(i),"distance":(found.size()-i+1)/2})
					next = ChessRules.apply_unchecked(next,ChessRules.find_action(next,found[i]),true)
	if author:
		var graph_file := FileAccess.open(OpponentPolicy.GRAPH_PATH,FileAccess.WRITE)
		graph_file.store_string(JSON.stringify(policy.graph))
		graph_file.close()
	var file := FileAccess.open("res://tests/output/coach_root_audit.json",FileAccess.WRITE)
	file.store_string(JSON.stringify({"roots":input.decisions.size(),"missing":missing,"authoring":author},"  "))
	file.close()
	print(JSON.stringify({"roots":input.decisions.size(),"missing":missing.size(),"authoring":author}))
	quit(0 if author or missing.is_empty() else 1)
