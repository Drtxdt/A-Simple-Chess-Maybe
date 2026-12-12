extends SceneTree
## Broad training input, independent of all three predeclared holdout seeds.
## Every legacy single-deviation row is included; two additional legal second
## moves are selected at fixed lexicographic quartiles, before any rescue test.
func _initialize() -> void:
	var policy := OpponentPolicy.new()
	var intent := {"mode":"guided","variant":"first","seed":0}
	var source := FileAccess.open("res://tests/fixtures/v03/coverage_template.csv",FileAccess.READ)
	var header := source.get_csv_line()
	var cases := []
	var rejected := []
	var seen := {}
	var rows := 0
	while not source.eof_reached():
		var row := source.get_csv_line()
		if row.size() != header.size(): continue
		rows += 1
		var item := {}
		for index in range(header.size()): item[header[index]] = row[index]
		var board := Prologue.checkpoint()
		var moves: Array = Prologue.COUNTER.duplicate()
		for code: String in str(item.history).split(" ").slice(2):
			board = ChessRules.apply_action(board,ChessRules.find_action(board,code)).state
			moves.append(code)
		board = ChessRules.apply_action(board,ChessRules.find_action(board,str(item.black))).state
		moves.append(str(item.black))
		if ChessRules.evaluate_outcome(board) == "":
			var reply := policy.choose(board,intent)
			moves.append(ChessRules.uci(reply))
			board = ChessRules.apply_action(board,reply).state
		if ChessRules.evaluate_outcome(board) != "":
			rejected.append({"id":item.id,"reason":"terminal_single","moves":moves,"outcome":ChessRules.evaluate_outcome(board)})
			continue
		_store(cases,seen,board,moves,intent,"single-"+str(item.id))
		var choices := ChessRules.legal_actions(board)
		choices.sort_custom(func(a:Dictionary,b:Dictionary)->bool:return ChessRules.uci(a)<ChessRules.uci(b))
		for quartile in [1,3]:
			var action: Dictionary = choices[mini(choices.size()-1,choices.size()*quartile/4)]
			var next := ChessRules.apply_action(board,action).state as BoardState
			var path := moves.duplicate()
			path.append(ChessRules.uci(action))
			if ChessRules.evaluate_outcome(next) == "":
				var reply := policy.choose(next,intent)
				path.append(ChessRules.uci(reply))
				next = ChessRules.apply_action(next,reply).state
			if ChessRules.evaluate_outcome(next) != "":
				rejected.append({"id":item.id,"reason":"terminal_second","moves":path,"outcome":ChessRules.evaluate_outcome(next)})
				continue
			_store(cases,seen,next,path,intent,"quartile-%d-%s" % [quartile,item.id])
		if rows%50 == 0: print("training rows ",rows," states ",cases.size())
	var output := {"design":"All 509 baseline single deviations plus the first and third lexicographic quartile of second legal actions. No rescue-conditioned acceptance and no holdout RNG.","rows":rows,"intent":intent,"policy_version":OpponentPolicy.POLICY_VERSION,"cases":cases,"rejected":rejected}
	var file := FileAccess.open("res://tests/output/v04_coach_training.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(output))
	file.close()
	print(JSON.stringify({"rows":rows,"cases":cases.size(),"rejected":rejected.size()}))
	quit()

func _store(cases: Array,seen: Dictionary,board: BoardState,moves: Array,intent: Dictionary,id: String) -> void:
	var signature := OpponentPolicy.signature(board,intent)
	if seen.has(signature): return
	seen[signature] = true
	cases.append({"id":id,"state":board.to_dict(),"moves":moves,"signature":signature})
