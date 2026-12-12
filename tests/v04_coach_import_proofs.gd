extends SceneTree
## Authoring boundary: native output has no authority. Only exact legal replay
## against this build's opponent may enter the shipped, full-signature cache.
func _initialize() -> void:
	var input := "res://tests/output/v04_coach_proposals.json"
	var shard := ""
	var write := false
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--input="): input = arg.get_slice("=",1)
		if arg.begins_with("--shard="): shard = arg.get_slice("=",1)
		if arg == "--write-resource": write = true
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(input))
	var solver := CoachSolver.new()
	var proofs := {}
	var candidates := {}
	if shard != "" and (write or not shard.begins_with("res://tests/output/")):
		quit(1)
		return
	if shard == "" and FileAccess.file_exists(CoachSolver.PROOF_PATH):
		var old: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CoachSolver.PROOF_PATH))
		if old.get("format",0) == 2 and old.get("policy_version","") == OpponentPolicy.POLICY_VERSION and old.get("rules_version","") == OpponentPolicy.STATE_RULE_VERSION:
			proofs = old.get("proofs",{}).duplicate(true)
			candidates = old.get("candidates",{}).duplicate(true)
	var verified := []
	var rejected := []
	var empty := 0
	var count := 0
	for item: Dictionary in data.cases:
		count += 1
		if count % 100 == 0: print(count," checked, ",verified.size()," accepted, ",rejected.size()," rejected")
		var line: Array = item.line
		if line.is_empty():
			empty += 1
			continue
		var board: BoardState
		if item.has("state"):
			board = BoardState.from_dict(item.state)
		elif shard != "":
			# Rebuild the exact training cut from legal historical notation.
			# No serialised state or cached result is trusted by restore.
			var moves := Array(str(item.id).split(" "))
			if moves.slice(0,2) == Prologue.COUNTER:
				board = Prologue.checkpoint()
				for code: String in moves.slice(2):
					var action := ChessRules.find_action(board,code)
					if action.is_empty() or ChessRules.evaluate_outcome(board) != "":
						board = null
						break
					board = ChessRules.apply_unchecked(board,action,true)
		var steps := []
		var suffixes := []
		var valid := line.size() <= 19 and board != null and board.turn == -1
		if not valid:
			rejected.append({"id":item.id,"reason":"over ten decisions or invalid initial state","line":line})
			continue
		for index in range(line.size()):
			var code: String = line[index]
			var legal := ChessRules.legal_actions(board)
			var action := {}
			for option: Dictionary in legal:
				if ChessRules.uci(option) == code:
					action = option
					break
			if action.is_empty() or ChessRules.evaluate_outcome(board,legal) != "":
				valid = false
				rejected.append({"id":item.id,"reason":"illegal or terminal prefix","move":code,"steps":steps})
				break
			if board.turn == 1:
				var expected := ChessRules.uci(solver.policy.choose(board,item.intent))
				if expected != code:
					valid = false
					rejected.append({"id":item.id,"reason":"policy mismatch","move":code,"expected":expected,"state":board.to_dict(),"steps":steps})
					break
			else:
				suffixes.append({"key":OpponentPolicy.signature(board,item.intent).sha256_text(),
					"position":ChessRules.position_key(board),"tail":line.slice(index)})
			# This exact action came from production legal_actions, never a
			# native action payload. No second move generator is used here.
			board = ChessRules.apply_unchecked(board,action,true)
			if shard == "": steps.append({"move":code,"state":board.to_dict(),"signature":OpponentPolicy.signature(board,item.intent),"outcome":ChessRules.evaluate_outcome(board)})
			else: steps.append(code)
		if not valid: continue
		if ChessRules.evaluate_outcome(board) != "black_win":
			rejected.append({"id":item.id,"reason":"not checkmate","steps":steps})
			continue
		for suffix: Dictionary in suffixes:
			if not proofs.has(suffix.key) or proofs[suffix.key].size() > suffix.tail.size(): proofs[suffix.key] = suffix.tail
			if not candidates.has(suffix.position): candidates[suffix.position] = []
			if not candidates[suffix.position].has(suffix.tail): candidates[suffix.position].append(suffix.tail)
		if shard == "":
			verified.append({"id":item.id,"initial":item.state,"intent":item.intent,"line":line,"steps":steps})
		else:
			verified.append({"moves":item.id,"line":line,"outcome":ChessRules.evaluate_outcome(board)})
	if write:
		for position: String in candidates: candidates[position].sort_custom(func(a:Array,b:Array)->bool:return a.size()<b.size())
		var resource := {"format":2,"signature_encoding":"sha256_of_full_OpponentPolicy_signature","rules_version":OpponentPolicy.STATE_RULE_VERSION,"policy_version":OpponentPolicy.POLICY_VERSION,"proofs":proofs,"candidates":candidates}
		var file := FileAccess.open(CoachSolver.PROOF_PATH,FileAccess.WRITE)
		file.store_string(JSON.stringify(resource))
		file.close()
	var report := {"input":input,"verified":verified,"rejected":rejected,"empty":empty,"stored_suffixes":proofs.size(),"wrote_resource":write}
	if shard != "":
		report["proofs"] = proofs
		report["candidates"] = candidates
		report["rules_version"] = OpponentPolicy.STATE_RULE_VERSION
		report["policy_version"] = OpponentPolicy.POLICY_VERSION
	var result := FileAccess.open(shard if shard != "" else "res://tests/output/v04_coach_proof_replay.json",FileAccess.WRITE)
	result.store_string(JSON.stringify(report))
	result.close()
	print(JSON.stringify({"verified":verified.size(),"rejected":rejected.size(),"empty":empty,"suffixes":proofs.size(),"wrote_resource":write}))
	quit(0 if rejected.is_empty() else 1)
