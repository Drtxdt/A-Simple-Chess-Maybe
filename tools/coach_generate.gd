extends SceneTree
## Offline authoring of fixed white intentions and legal black continuations.
## This is not loaded by the game. Every resulting promise is replayed at runtime.
var data: Dictionary
var part: Dictionary
var policy: OpponentPolicy
var variant := "first"
var deadline := 0
var visits := 0
var memo: Dictionary = {}
var mates: Dictionary = {}
var legal_cache: Dictionary = {}
var records: Array = []
var case_budget := 900
var resume := false

func _initialize() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--budget="): case_budget = int(arg.trim_prefix("--budget="))
		if arg == "--resume": resume = true
	data = OpponentPolicy.new().graph if resume else OpponentPolicy.seed_graph()
	part = data.variants[variant]
	policy = OpponentPolicy.new(data)
	var baseline: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/v03/goal_baseline.json"))
	var count := 0
	var found := 0
	var terminal := 0
	var started := Time.get_ticks_msec()
	for node: Dictionary in baseline.decisions:
		var state := _reconstruct(node.moves)
		for option: Dictionary in node.options:
			count += 1
			deadline = Time.get_ticks_msec()+case_budget
			memo.clear()
			var next := ChessRules.apply_unchecked(state,ChessRules.find_action(state,option.black),true)
			var outcome := ChessRules.evaluate_outcome(next)
			var line: Array = []
			if outcome == "":
				for depth in range(1,5):
					line = _white(next,depth)
					if not line.is_empty() or Time.get_ticks_msec() >= deadline: break
				if not line.is_empty():
					_register(next,line)
					found += 1
				else:
					var answer := policy.choose(next,{"variant":variant})
					if not answer.is_empty(): part.white[ChessRules.position_key(next)] = ChessRules.uci(answer)
			else: terminal += 1
			records.append({"prefix":node.moves,"black":option.black,"line":line,"outcome":outcome})
			if count%25 == 0:
				print("authored ",count," in-place ",found," terminal ",terminal," elapsed ",(Time.get_ticks_msec()-started)/1000.,"s")
				_save()
	_save()
	print(JSON.stringify({"cases":count,"found":found,"terminal":terminal,"seconds":(Time.get_ticks_msec()-started)/1000.,"nodes":visits,"white":part.white.size(),"black":part.black.size()}))
	quit()

func _reconstruct(prefix: String) -> BoardState:
	var state := Prologue.checkpoint()
	for code: String in prefix.split(" ").slice(2):
		state = ChessRules.apply_unchecked(state,ChessRules.find_action(state,code),true)
	return state

func _moves(state: BoardState) -> Array:
	var key := ChessRules.position_key(state)
	if not legal_cache.has(key): legal_cache[key] = ChessRules.legal_actions(state)
	return legal_cache[key]

func _mate(state: BoardState) -> Array:
	var key := ChessRules.position_key(state)
	if mates.has(key):
		var value: String = mates[key]
		if value == "": return []
		var next := ChessRules.apply_unchecked(state,ChessRules.find_action(state,value),true)
		return [value] if ChessRules.evaluate_outcome(next) == "black_win" else []
	for action: Dictionary in _moves(state):
		visits += 1
		var next := ChessRules.apply_unchecked(state,action,true)
		if ChessRules.in_check(next,1) and ChessRules.evaluate_outcome(next) == "black_win":
			mates[key] = ChessRules.uci(action)
			return [ChessRules.uci(action)]
	mates[key] = ""
	return []

func _known(state: BoardState,depth: int) -> Array:
	var options: Array = part.black.get(ChessRules.position_key(state),[])
	for entry: Dictionary in options:
		if int(entry.distance) <= depth and CoachSolver.new(policy).verify_line(state,{"variant":variant},entry.line):
			return entry.line.duplicate()
	return []

func _black(state: BoardState,depth: int) -> Array:
	if Time.get_ticks_msec() >= deadline or ChessRules.evaluate_outcome(state) != "": return []
	var direct := _mate(state)
	if not direct.is_empty(): return direct
	var known := _known(state,depth)
	if not known.is_empty(): return known
	if depth <= 1: return []
	var key := OpponentPolicy.signature(state,{"variant":variant})+":"+str(depth)
	if memo.has(key): return []
	var actions: Array = _moves(state).duplicate()
	actions.sort_custom(func(a:Dictionary,b:Dictionary)->bool:return CoachSolver._priority(state,a)>CoachSolver._priority(state,b))
	for action: Dictionary in actions:
		if Time.get_ticks_msec() >= deadline: break
		var next := ChessRules.apply_unchecked(state,action,true)
		if ChessRules.evaluate_outcome(next) != "": continue
		var tail := _white(next,depth-1)
		if not tail.is_empty(): return [ChessRules.uci(action)]+tail
	memo[key] = true
	return []

func _white(state: BoardState,depth: int) -> Array:
	if Time.get_ticks_msec() >= deadline or ChessRules.evaluate_outcome(state) != "": return []
	var key := ChessRules.position_key(state)
	var actions: Array = []
	if part.white.has(key):
		var fixed := ChessRules.find_action(state,str(part.white[key]))
		if fixed.is_empty(): return []
		actions = [fixed]
	else:
		actions = _moves(state).duplicate()
		# Defend checks/capture when possible; coaching does not forbid either.
		actions.sort_custom(func(a:Dictionary,b:Dictionary)->bool:return _white_priority(state,a)>_white_priority(state,b))
	for action: Dictionary in actions:
		if Time.get_ticks_msec() >= deadline: break
		var next := ChessRules.apply_unchecked(state,action,true)
		if ChessRules.evaluate_outcome(next) != "": continue
		var tail := _black(next,depth)
		if not tail.is_empty(): return [ChessRules.uci(action)]+tail
	return []

func _white_priority(state: BoardState,action: Dictionary) -> int:
	var after := ChessRules.apply_unchecked(state,action)
	return absi(state.cells[action.to])*50 + (100 if ChessRules.in_check(after,-1) else 0) + (5 if absi(state.cells[action.from]) == ChessRules.KING else 0)

func _register(state: BoardState,line: Array) -> void:
	var board := state.copy()
	for i in range(line.size()):
		var key := ChessRules.position_key(board)
		if board.turn == 1:
			assert(not part.white.has(key) or part.white[key] == line[i])
			part.white[key] = line[i]
		else:
			var entry := {"line":line.slice(i),"distance":(line.size()-i+1)/2}
			if not part.black.has(key): part.black[key] = []
			if not part.black[key].any(func(v:Dictionary)->bool:return v.line == entry.line): part.black[key].push_front(entry)
		board = ChessRules.apply_unchecked(board,ChessRules.find_action(board,line[i]),true)
	assert(ChessRules.evaluate_outcome(board) == "black_win")
	policy.answer_cache.clear()

func _save() -> void:
	var file := FileAccess.open(OpponentPolicy.GRAPH_PATH,FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()
	file = FileAccess.open("res://tests/output/coach_authoring.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(records))
	file.close()
