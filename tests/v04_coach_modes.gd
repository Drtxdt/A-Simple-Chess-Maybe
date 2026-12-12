extends SceneTree
## Compare modes on every historical single-deviation white decision. Historical
## prefixes are replayed unchanged; only the next actual response is compared.
func _initialize() -> void:
	var policy := OpponentPolicy.new()
	var source := FileAccess.open("res://tests/fixtures/v03/coverage_template.csv",FileAccess.READ)
	var header := source.get_csv_line()
	var results := []
	var errors := []
	var different := 0
	var fallback_checked := 0
	var terminal := 0
	while not source.eof_reached():
		var row := source.get_csv_line()
		if row.size()!=header.size(): continue
		var item := {}
		for index in range(header.size()): item[header[index]] = row[index]
		var board := Prologue.checkpoint()
		for code: String in str(item.history).split(" ").slice(2): board = ChessRules.apply_action(board,ChessRules.find_action(board,code)).state
		board = ChessRules.apply_action(board,ChessRules.find_action(board,str(item.black))).state
		if ChessRules.evaluate_outcome(board)!="":
			terminal += 1
			results.append({"id":item.id,"terminal_before_white":ChessRules.evaluate_outcome(board)})
			continue
		var guided_intent := {"mode":"guided","variant":"first","seed":0}
		var free_intent := {"mode":"free","variant":"first","seed":0}
		var guided := policy.choose(board,guided_intent)
		var free := policy.choose(board,free_intent)
		var part: Dictionary = policy.graph.variants.first
		var key := ChessRules.position_key(board)
		var expected := ChessRules.find_action(board,str(part.get("base_white",{}).get(key,"")))
		if expected.is_empty() and (board.cells.has(-ChessRules.QUEEN) or board.cells.has(ChessRules.ROOK)): expected = ChessRules.find_action(board,OpeningFreedom.reply(board,false))
		if expected.is_empty(): expected = ChessAI.new().choose(board,2,true,12000)
		if ChessRules.uci(expected)!=ChessRules.uci(free): errors.append(item.id+" changed legacy free selection")
		if not ChessRules.legal_actions(board).has(guided) or not ChessRules.legal_actions(board).has(free): errors.append(item.id+" illegal mode reply")
		var changed := ChessRules.uci(guided)!=ChessRules.uci(free)
		different += int(changed)
		var entry := {"id":item.id,"state":board.to_dict(),"guided":ChessRules.uci(guided),"free":ChessRules.uci(free),"different":changed,
			"guided_outcome":ChessRules.evaluate_outcome(ChessRules.apply_action(board,guided).state),"free_outcome":ChessRules.evaluate_outcome(ChessRules.apply_action(board,free).state)}
		if not part.white.has(key):
			var scorer := ChessAI.new()
			scorer.limit = 1000000
			scorer.track_fivefold = board.repetition.values().any(func(count:Variant)->bool:return int(count)>=4)
			var best := -100001
			var chosen := -100001
			for action: Dictionary in ChessRules.legal_actions(board):
				var next := ChessRules.apply_unchecked(board,action,scorer.track_fivefold)
				var score := -scorer._search(next,1,-100001,100001,1)
				var visits := int(board.repetition.get(ChessRules.position_key(next),0))
				if visits>0 and score!=0 and absi(score)<99900: score -= mini(visits,2)*ChessAI.REPEAT_PENALTY
				best = maxi(best,score)
				if ChessRules.uci(action)==ChessRules.uci(guided): chosen = score
			if chosen<best-140 or (best>=99900 and chosen!=best) or (best>-99900 and chosen<=-99900): errors.append(item.id+" guided fallback left its permitted evaluation band")
			entry["guided_score"] = chosen
			entry["best_score"] = best
			fallback_checked += 1
		results.append(entry)
	var report := {"cases":results.size(),"terminal_before_white":terminal,"different_replies":different,"guided_fallback_band_checks":fallback_checked,
		"free_policy":"Legacy authored base_white and original depth-two novice selector; no teaching tie preference.","results":results,"failures":errors}
	var file := FileAccess.open("res://tests/output/v04_coach_modes.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(report))
	file.close()
	print(JSON.stringify({"cases":results.size(),"terminal_before_white":terminal,"different_replies":different,"guided_fallback_band_checks":fallback_checked,"failures":errors}))
	quit(0 if errors.is_empty() and results.size()==509 else 1)
