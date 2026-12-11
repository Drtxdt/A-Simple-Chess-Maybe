extends SceneTree
## Independent exhaustive witness check: each baseline deviation is applied;
## every candidate black move is followed by the production white response.
## No AI evaluation score substitutes for terminal adjudication.
var failures: Array = []
var witnesses: Array = []
var policy: OpponentPolicy
var solver: CoachSolver
var intent := {"mode":"guided","variant":"first","seed":0}
var checked := 0
var short_cases := 0
var repair := false

func _initialize() -> void:
	repair = "--author" in OS.get_cmdline_user_args()
	policy = OpponentPolicy.new()
	solver = CoachSolver.new(policy)
	var baseline: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/v03/goal_baseline.json"))
	for node: Dictionary in baseline.decisions:
		var base := Prologue.checkpoint()
		for code: String in str(node.moves).split(" ").slice(2): base = ChessRules.apply_unchecked(base,ChessRules.find_action(base,code),true)
		for option: Dictionary in node.options:
			var state := ChessRules.apply_unchecked(base,ChessRules.find_action(base,option.black),true)
			if ChessRules.evaluate_outcome(state) != "": continue
			state = ChessRules.apply_unchecked(state,policy.choose(state,intent),true)
			if ChessRules.evaluate_outcome(state) != "": continue
			checked += 1
			var witness := short_witness(state)
			if witness.is_empty(): continue
			short_cases += 1
			var proof := solver.solve(state,intent,100)
			if proof.status != "proven" or proof.distance > 2:
				var item := {"prefix":node.moves,"deviation":option.black,"state":state.to_dict(),"line":witness}
				witnesses.append(item)
				if repair: register_line(state,witness)
				else: failures.append(str(node.moves)+" "+str(option.black)+" missing two-move promise")
			if checked%25 == 0: print("two-ply ",checked," short ",short_cases," missing ",witnesses.size())
	if repair:
		var graph_file := FileAccess.open(OpponentPolicy.GRAPH_PATH,FileAccess.WRITE)
		graph_file.store_string(JSON.stringify(policy.graph))
		graph_file.close()
	var report := {"checked":checked,"two_or_fewer":short_cases,"witnesses":witnesses,"failures":failures,"authoring":repair}
	var file := FileAccess.open("res://tests/output/coach_two_ply.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"  "))
	file.close()
	print(JSON.stringify({"checked":checked,"two_or_fewer":short_cases,"witnesses":witnesses.size(),"failures":failures,"authoring":repair}))
	quit(0 if failures.is_empty() else 1)

func direct_mate(state: BoardState) -> String:
	for move: Dictionary in ChessRules.legal_actions(state):
		var next := ChessRules.apply_unchecked(state,move,true)
		if ChessRules.in_check(next,1) and ChessRules.evaluate_outcome(next) == "black_win": return ChessRules.uci(move)
	return ""

func short_witness(state: BoardState) -> Array:
	var direct := direct_mate(state)
	if direct != "": return [direct]
	for move: Dictionary in ChessRules.legal_actions(state):
		var after := ChessRules.apply_unchecked(state,move,true)
		if ChessRules.evaluate_outcome(after) != "": continue
		var reply := policy.choose(after,intent)
		var next := ChessRules.apply_unchecked(after,reply,true)
		if ChessRules.evaluate_outcome(next) != "": continue
		var mate := direct_mate(next)
		if mate != "": return [ChessRules.uci(move),ChessRules.uci(reply),mate]
	return []

func register_line(state: BoardState,line: Array) -> void:
	var part: Dictionary = policy.graph.variants.first
	var next := state.copy()
	for i in range(line.size()):
		var key := ChessRules.position_key(next)
		if next.turn == -1:
			if not part.black.has(key): part.black[key] = []
			part.black[key].push_front({"line":line.slice(i),"distance":(line.size()-i+1)/2})
		else:
			assert(ChessRules.uci(policy.choose(next,intent)) == line[i])
			part.white[key] = line[i]
		next = ChessRules.apply_unchecked(next,ChessRules.find_action(next,line[i]),true)
	assert(ChessRules.evaluate_outcome(next)=="black_win")
