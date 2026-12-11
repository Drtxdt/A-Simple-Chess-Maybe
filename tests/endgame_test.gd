extends SceneTree

func _initialize() -> void:
	var guide := EndgameGuide.new()
	var cases: Array = JSON.parse_string(FileAccess.get_file_as_string("res://tests/endgame_oracles.json"))
	var failures: Array[String] = []
	for item: Dictionary in cases:
		var state := ChessRules.from_fen(item.fen)
		if guide.distance(state) != int(item.distance): failures.append(item.fen)
		if state.turn == -1 and item.distance > 0:
			var action := guide.choose(state)
			if action.is_empty() or ChessRules.find_action(state,ChessRules.uci(action)).is_empty(): failures.append("No legal guidance: "+item.fen)
			elif guide.distance(ChessRules.apply_unchecked(state,action)) > int(item.distance): failures.append("Distance did not improve: "+item.fen)
	var report := {"positions":cases.size(),"failures":failures}
	var file := FileAccess.open("res://tests/output/endgame.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"\t"))
	file.close()
	print(JSON.stringify(report))
	quit(0 if failures.is_empty() else 1)
