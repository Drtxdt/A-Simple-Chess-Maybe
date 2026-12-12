extends SceneTree
## Freeze first; this script never attempts rescue from an accepted cut point.
const STYLES := ["capture","check","early_cannon","king","same_piece","rook","take_cannon","random"]
var policy := OpponentPolicy.new()
var solver := CoachSolver.new(policy)
var intent := {"mode":"guided","variant":"first","seed":0}
var rng := RandomNumberGenerator.new()
var seen := {}
var attempts := 0
var failures := []
var cohort_seed := 19283503

func _initialize() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--seed="): cohort_seed = int(arg.get_slice("=",1))
	if FileAccess.file_exists("res://docs/evidence/v04/coach/cohort_%d.json" % cohort_seed):
		printerr("This cohort is already frozen. Evaluate the existing file; do not replace its attempted sample list.")
		quit(1)
		return
	var plan: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://docs/evidence/v04/coach/cohort_plan.json"))
	if not plan.seeds.any(func(value:Variant)->bool:return int(value)==cohort_seed):
		printerr("Seed was not predeclared")
		quit(1)
		return
	rng.seed = cohort_seed
	var cases := []
	var rejected := []
	for evasion: String in plan.evasion_order:
		for style: String in STYLES:
			var accepted := 0
			for attempt in range(512):
				attempts += 1
				var item := _sample(evasion,style)
				if item.get("rejected",false): rejected.append(item)
				else:
					cases.append(item)
					accepted += 1
				if accepted == 8: break
			if accepted != 8: failures.append(evasion+"/"+style+" exhausted")
			print("cohort ",cohort_seed," ",evasion,"/",style," accepted ",cases.size()," attempts ",attempts)
	var report := {"seed":cohort_seed,"intent":intent,"policy_version":OpponentPolicy.POLICY_VERSION,"attempts":attempts,
		"cases":cases,"rejected":rejected,"failures":failures,"rescue_evaluated":false,
		"acceptance":"First eight unique nonterminal two-deviation sequences per evasion/style cell; no filtering on rescue success."}
	var path := "res://docs/evidence/v04/coach/cohort_%d.json" % cohort_seed
	var file := FileAccess.open(path,FileAccess.WRITE)
	file.store_string(JSON.stringify(report))
	file.close()
	print(JSON.stringify({"seed":cohort_seed,"cases":cases.size(),"attempts":attempts,"rejected":rejected.size(),"failures":failures,"rescue_evaluated":false}))
	quit(0 if cases.size()==256 and failures.is_empty() else 1)

func _step(board: BoardState,code: String,moves: Array) -> BoardState:
	var action := ChessRules.find_action(board,code)
	if action.is_empty():
		failures.append("illegal generation move "+code)
		return board
	moves.append(code)
	return ChessRules.apply_action(board,action).state

func _sample(evasion: String,style: String) -> Dictionary:
	var id := "%s-%s-%04d" % [evasion,style,attempts]
	var board := Prologue.checkpoint()
	var moves: Array = Prologue.COUNTER.duplicate()
	board = _step(board,evasion,moves)
	board = _step(board,ChessRules.uci(policy.choose(board,intent)),moves)
	for shift in range(attempts%3):
		var leading := solver.solve(board,intent,150)
		if leading.status != "proven" or leading.distance <= 1: break
		board = _step(board,ChessRules.uci(leading.move),moves)
		board = _step(board,ChessRules.uci(policy.choose(board,intent)),moves)
	var item := {"id":id,"evasion":evasion,"style":style,"attempt":attempts,"decision":moves.size(),"moves":moves,"deviations":[]}
	var previous := {}
	for index in range(2):
		var hint := solver.solve(board,intent,350)
		var recommendation: Dictionary = hint.move if hint.status == "proven" else hint.fallback_move
		if recommendation.is_empty():
			failures.append(id+" missing legal suggestion")
			item.rejected = true
			item.reason = "missing_suggestion"
			return item
		var options := ChessRules.legal_actions(board).filter(func(action:Dictionary)->bool:return ChessRules.uci(action)!=ChessRules.uci(recommendation))
		if options.is_empty():
			item.rejected = true
			item.reason = "only_one_legal_black_action"
			return item
		var preferred := options.filter(func(action:Dictionary)->bool:return _style(board,action,style,previous))
		var pool: Array = preferred if not preferred.is_empty() else options
		var action: Dictionary = pool[rng.randi_range(0,pool.size()-1)]
		item.deviations.append({"index":index+1,"state":board.to_dict(),"hint":ChessRules.uci(recommendation),"hint_status":hint.status,
			"move":ChessRules.uci(action),"category_available":not preferred.is_empty(),"matches_style":_style(board,action,style,previous)})
		previous = action
		board = _step(board,ChessRules.uci(action),moves)
		if ChessRules.evaluate_outcome(board)=="": board = _step(board,ChessRules.uci(policy.choose(board,intent)),moves)
		var outcome := ChessRules.evaluate_outcome(board)
		if outcome != "":
			item.rejected = true
			item.reason = "terminal_after_error_%d" % (index+1)
			item.outcome = outcome
			item.state = board.to_dict()
			return item
	var identity := evasion+":"+" ".join(moves.slice(4))
	if seen.has(identity):
		item.rejected = true
		item.reason = "duplicate_two_error_sequence"
		return item
	seen[identity] = true
	item.state = board.to_dict()
	return item

func _style(board: BoardState,action: Dictionary,style: String,previous: Dictionary) -> bool:
	match style:
		"capture": return board.cells[action.to] > 0
		"check": return ChessRules.in_check(ChessRules.apply_unchecked(board,action),1)
		"early_cannon": return action.kind == "cannon"
		"king": return board.cells[action.from] == -ChessRules.KING
		"same_piece": return not previous.is_empty() and action.from == previous.to
		"rook": return absi(board.cells[action.from]) in [ChessRules.ROOK,ChessRules.CANNON]
		"take_cannon": return board.cells[action.to] == ChessRules.CANNON
	return true
