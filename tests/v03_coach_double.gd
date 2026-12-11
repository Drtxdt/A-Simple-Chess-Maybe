extends SceneTree
## Fixed-seed adversarial two-error test. No undo between the two actual moves.
## If verified guidance has run out, the second comparison uses the same legal,
## explicitly unpromised free suggestion available after declining recovery.
const SEED := 19283503
const STYLES := ["capture","check","early_cannon","king","same_piece","rook","take_cannon","random"]
var failures: Array = []
var policy: OpponentPolicy
var solver: CoachSolver
var rng := RandomNumberGenerator.new()
var intent := {"mode":"guided","variant":"first","seed":0}
var seen: Dictionary = {}
var accepted: Array = []
var rejected: Array = []
var attempts := 0
var max_decisions := 0
var in_place := 0
var restored_count := 0
var fallback_comparisons := 0

func _initialize() -> void:
	rng.seed = SEED
	policy = OpponentPolicy.new()
	solver = CoachSolver.new(policy)
	DirAccess.make_dir_recursive_absolute("res://tests/output/coach_double_traces")
	for evasion: String in ["h2g1","h2g2","h2g3","f7h6"]:
		for style: String in STYLES:
			var sampled := 0
			var capped := 0
			while sampled < 8 and capped < 512:
				capped += 1
				attempts += 1
				var record := sample(evasion,style)
				if record.get("rejected",false):
					rejected.append(record)
					continue
				accepted.append(record)
				sampled += 1
				if accepted.size()%16 == 0: print("double ",accepted.size()," rejected ",rejected.size()," failures ",failures.size())
			if sampled != 8: failures.append(evasion+"/"+style+" sample exhaustion")
	var report := {"seed":SEED,"samples":accepted.size(),"attempts":attempts,"rejected_count":rejected.size(),
		"rejected":rejected,"samples_index":accepted,"failures":failures,"max_new_black_decisions":max_decisions,
		"in_place":in_place,"rewind":restored_count,"unpromised_second_hint":fallback_comparisons,
		"undo_between_errors":0,"policy":"production OpponentPolicy and CoachSolver; no reseeding after failure"}
	var file := FileAccess.open("res://tests/output/coach_double.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"  "))
	file.close()
	print(JSON.stringify({"seed":SEED,"samples":accepted.size(),"attempts":attempts,"rejected":rejected.size(),"failures":failures,
		"max_decisions":max_decisions,"in_place":in_place,"rewind":restored_count,"unpromised_second_hint":fallback_comparisons}))
	quit(0 if accepted.size() == 256 and failures.is_empty() else 1)

func sample(evasion: String,style: String) -> Dictionary:
	var id := "%s-%s-%04d" % [evasion,style,attempts]
	var state := Prologue.checkpoint()
	var log: Array = Prologue.COUNTER.duplicate()
	var history := CoachHistory.new()
	history.capture(state,log,intent)
	history.mark_proven(solver.solve(state,intent,150))
	var trace := {"id":id,"evasion":evasion,"style":style,"seed":SEED,"attempt":attempts,"steps":[],"deviations":[],"rewinds":[]}
	state = play(state,evasion,trace,log)
	state = play(state,ChessRules.uci(policy.choose(state,intent)),trace,log)
	# Stratify the first error over the first three actual black decisions. The
	# seed is unchanged; this avoids exhausting tiny sets of checking moves at a
	# single position. Never advance through a terminal move to create a sample.
	for shift in range(attempts%3):
		var leading := solver.solve(state,intent,150)
		if leading.status != "proven" or leading.distance <= 1: break
		history.capture(state,log,intent)
		history.mark_proven(leading)
		state = play(state,ChessRules.uci(leading.move),trace,log)
		state = play(state,ChessRules.uci(policy.choose(state,intent)),trace,log)
	trace["error_start_ply"] = log.size()
	var previous_action: Dictionary = {}
	for error_index in range(2):
		history.capture(state,log,intent)
		var proof := solver.solve(state,intent,350)
		history.mark_proven(proof)
		var recommended: Dictionary = proof.move if proof.status == "proven" else proof.fallback_move
		if recommended.is_empty():
			failures.append(id+" no legal free suggestion")
			return {"id":id,"error":"missing legal suggestion"}
		var options := ChessRules.legal_actions(state)
		options = options.filter(func(a:Dictionary)->bool:return ChessRules.uci(a) != ChessRules.uci(recommended))
		if options.is_empty():
			trace["rejected"] = true
			trace["reason"] = "only_one_legal_black_action"
			return trace
		var preferred := options.filter(func(a:Dictionary)->bool:return matches_style(state,a,style,previous_action))
		var pool: Array = preferred if not preferred.is_empty() else options
		var action: Dictionary = pool[rng.randi_range(0,pool.size()-1)]
		trace.deviations.append({"index":error_index+1,"position":state.to_dict(),"hint":ChessRules.uci(recommended),
			"hint_status":proof.status,"recovery_declined":proof.status != "proven","move":ChessRules.uci(action),
			"category_available":not preferred.is_empty(),"matches_style":matches_style(state,action,style,previous_action)})
		previous_action = action
		state = play(state,ChessRules.uci(action),trace,log)
		if ChessRules.evaluate_outcome(state) == "": state = play(state,ChessRules.uci(policy.choose(state,intent)),trace,log)
		var outcome := ChessRules.evaluate_outcome(state)
		if outcome != "":
			trace["rejected"] = true
			trace["reason"] = "terminal_after_error_"+str(error_index+1)
			trace["outcome"] = outcome
			return trace
	var identity := evasion+":"+" ".join(log.slice(4))
	if seen.has(identity):
		trace["rejected"] = true
		trace["reason"] = "duplicate_two_error_sequence"
		return trace
	seen[identity] = true
	if trace.deviations[1].hint_status != "proven": fallback_comparisons += 1
	# Half of the attempts write the actual checksummed atomic SaveStore envelope
	# and load it through a fresh instance before asking for help.
	if attempts%2 == 0:
		var directory := "user://qa/coach_double/"+id
		var store := SaveStore.new(directory)
		var profile := SaveStore.fresh_profile()
		profile.relic = true
		profile.ledger.debts = 2
		profile.guide.hint_levels[OpponentPolicy.signature(state,intent)] = 2
		profile.session = {"phase":"battle","board":state.to_dict(),"coach_history":history.to_dict(),"intent":intent.duplicate(true),"move_log":log.duplicate()}
		if not store.save_profile(profile):
			failures.append(id+" failed to save actual profile: "+store.diagnostic)
			return {"id":id,"error":"disk save failed"}
		var restored := SaveStore.new(directory).load_profile()
		if restored.session.is_empty():
			failures.append(id+" disk load lost active session")
			return {"id":id,"error":"disk load failed"}
		state = BoardState.from_dict(restored.session.board)
		history = CoachHistory.from_dict(restored.session.coach_history)
		log = restored.session.move_log
		if not restored.relic or int(restored.ledger.debts) != 2 or int(restored.guide.hint_levels.get(OpponentPolicy.signature(state,intent),0)) != 2:
			failures.append(id+" disk load altered permanent reward, debt or explanation memory")
		trace["reload_after_second"] = true
		trace["reload_kind"] = "SaveStore atomic disk save and fresh instance load"
	var proof := solver.solve(state,intent,500)
	var recovery := "in_place"
	var rollback_depth := 0
	if proof.status != "proven":
		var before := JSON.stringify(history.to_dict())
		var anchor := history.latest_anchor(state,intent)
		if JSON.stringify(history.to_dict()) != before: failures.append(id+" merely previewing recovery changed history")
		if anchor.is_empty():
			failures.append(id+" no recoverable anchor")
			return {"id":id,"error":"no anchor"}
		recovery = "rewind"
		rollback_depth = (log.size()-anchor.move_log.size()+1)/2
		trace.rewinds.append({"confirmed":true,"after_error":2,"rollback_depth":rollback_depth,"from":state.to_dict(),"to":anchor})
		var restored := history.restore(anchor)
		state = BoardState.from_dict(restored.state)
		log = restored.move_log.duplicate()
		proof = solver.solve(state,intent,500)
	var decisions := 0
	var outcome := ChessRules.evaluate_outcome(state)
	while outcome == "" and decisions < 10:
		if proof.status != "proven":
			failures.append(id+" no proof after recovery")
			break
		var old_distance: int = proof.distance
		state = play(state,ChessRules.uci(proof.move),trace,log)
		decisions += 1
		outcome = ChessRules.evaluate_outcome(state)
		if outcome == "":
			state = play(state,ChessRules.uci(policy.choose(state,intent)),trace,log)
			outcome = ChessRules.evaluate_outcome(state)
		if outcome != "": break
		proof = solver.solve(state,intent,500)
		if proof.status == "proven" and proof.distance >= old_distance: failures.append(id+" proof did not decrease")
	if outcome != "black_win": failures.append(id+" no mate within 10 black decisions")
	max_decisions = maxi(max_decisions,decisions)
	if recovery == "in_place": in_place += 1
	else: restored_count += 1
	trace["result"] = {"outcome":outcome,"new_black_decisions":decisions,"recovery":recovery,"rewinds":trace.rewinds.size(),"rollback_depth":rollback_depth}
	var trace_path := "tests/output/coach_double_traces/"+id+".json"
	var file := FileAccess.open("res://"+trace_path,FileAccess.WRITE)
	file.store_string(JSON.stringify(trace))
	file.close()
	return {"id":id,"evasion":evasion,"style":style,"trace":trace_path,"result":trace.result}

func play(state: BoardState,code: String,trace: Dictionary,log: Array) -> BoardState:
	var action := ChessRules.find_action(state,code)
	if action.is_empty():
		failures.append(trace.id+" illegal action "+code)
		return state
	var next := ChessRules.apply_action(state,action).state as BoardState
	log.append(code)
	trace.steps.append({"move":code,"state":next.to_dict(),"outcome":ChessRules.evaluate_outcome(next)})
	return next

func matches_style(state: BoardState,action: Dictionary,style: String,previous: Dictionary) -> bool:
	match style:
		"capture": return state.cells[action.to] > 0
		"check": return ChessRules.in_check(ChessRules.apply_unchecked(state,action),1)
		"early_cannon": return action.kind == "cannon"
		"king": return state.cells[action.from] == -ChessRules.KING
		"same_piece": return not previous.is_empty() and action.from == previous.to
		"rook": return absi(state.cells[action.from]) in [ChessRules.ROOK,ChessRules.CANNON]
		"take_cannon": return state.cells[action.to] == ChessRules.CANNON
	return true
