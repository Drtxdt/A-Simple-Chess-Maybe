extends "res://tests/v05_coach_cohort.gd"
## Continue the unscored, exhausted f7h6/check stratum, preserving every
## actual random selection and every previously accepted or rejected case.
func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size()!=3 or FileAccess.file_exists(args[2]):
		quit(2)
		return
	var plan: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PLAN))
	var original: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var amendment: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[1]))
	if FileAccess.get_sha256(args[0])!=amendment.sha256 or original.rescue_evaluated or original.cases.size()!=255 or original.failures!=["f7h6/check exhausted"]:
		quit(2)
		return
	intent = plan.intent
	cohort_seed = int(plan.seed)
	rng.seed = cohort_seed
	for item: Dictionary in original.cases:
		seen[item.evasion+":"+" ".join(item.moves.slice(4))] = true
	var all_rows: Array = original.cases+original.rejected
	all_rows.sort_custom(func(a:Dictionary,b:Dictionary)->bool:return a.attempt<b.attempt)
	var draws := 0
	for item: Dictionary in all_rows:
		attempts += 1
		if attempts!=int(item.attempt):
			printerr("missing attempt")
			quit(1)
			return
		var previous := {}
		for deviation: Dictionary in item.deviations:
			var s := BoardState.from_dict(deviation.state)
			var options := ChessRules.legal_actions(s).filter(func(m:Dictionary)->bool:return ChessRules.uci(m)!=deviation.hint)
			var preferred := options.filter(func(m:Dictionary)->bool:return _style(s,m,item.style,previous))
			var pool := preferred if not preferred.is_empty() else options
			previous = pool[rng.randi_range(0,pool.size()-1)]
			draws += 1
			if ChessRules.uci(previous)!=deviation.move:
				printerr("inconsistent draw ",draws)
				quit(1)
				return
	var cases: Array = original.cases
	var rejected: Array = original.rejected
	for i in range(int(amendment.max_extra)):
		attempts += 1
		var item := _extra(int(amendment.leading))
		if item.get("rejected",false): rejected.append(item)
		else:
			cases.append(item)
			break
	if cases.size()!=256 or not failures.is_empty():
		printerr("failed extension ",failures)
		quit(1)
		return
	var report := {"seed":cohort_seed,"intent":intent,"policy_version":OpponentPolicy.COURT_POLICY,"attempts":attempts,
		"cases":cases,"rejected":rejected,"failures":failures,"rescue_evaluated":false,
		"original_sha256":amendment.sha256,"original_draws_verified":draws,"amendment":amendment,"extension_id":cases[-1].id}
	var file := FileAccess.open(args[2],FileAccess.WRITE)
	file.store_string(JSON.stringify(report))
	file.close()
	print("verified previous random selections ",draws," cases ",cases.size()," attempts ",attempts," final ",cases[-1].id)
	quit(0)

func _extra(leading:int) -> Dictionary:
	var evasion := "f7h6"
	var style := "check"
	var id := "%s-%s-%04d" % [evasion,style,attempts]
	var board := ChessRules.court_opening()
	var moves := []
	for code: String in ["e4h7",evasion]:
		board = _step(board,code,moves)
		board = _step(board,ChessRules.uci(policy.choose(board,intent)),moves)
	for shift in range(leading):
		var hint := solver.solve(board,intent,1200)
		if hint.status!="proven" or hint.distance<=1:
			failures.append("cannot take the agreed leading steps")
			return {"rejected":false}
		board = _step(board,ChessRules.uci(hint.move),moves)
		board = _step(board,ChessRules.uci(policy.choose(board,intent)),moves)
	var item := {"id":id,"evasion":evasion,"style":style,"attempt":attempts,"decision":moves.size(),"moves":moves,"deviations":[]}
	var previous := {}
	for index in range(2):
		var hint := solver.solve(board,intent,350)
		var recommendation: Dictionary = hint.move if hint.status=="proven" else hint.fallback_move
		if recommendation.is_empty():
			failures.append(id+" missing legal suggestion")
			return {"rejected":false}
		var options := ChessRules.legal_actions(board).filter(func(a:Dictionary)->bool:return ChessRules.uci(a)!=ChessRules.uci(recommendation))
		if options.is_empty():
			item.rejected = true
			item.reason = "only_one_legal_black_action"
			return item
		var preferred := options.filter(func(a:Dictionary)->bool:return _style(board,a,style,previous))
		var pool := preferred if not preferred.is_empty() else options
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
	if seen.has(evasion+":"+" ".join(moves.slice(4))):
		item.rejected = true
		item.reason = "duplicate_two_error_sequence"
		return item
	item.state = board.to_dict()
	return item
