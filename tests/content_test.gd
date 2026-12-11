extends SceneTree

func _initialize() -> void:
	var count := 0
	for entry: Dictionary in GameContent.TUTORIAL+GameContent.PRACTICE:
		var state := ChessRules.from_fen(entry.fen)
		if entry.get("relic",false): state.black_relic = 1
		var action := ChessRules.find_action(state,entry.move)
		if action.is_empty():
			printerr("Illegal content target: ",entry.name," ",entry.move)
			quit(1)
			return
		count += 1
	for entry: Dictionary in GameContent.DEATH:
		var state := ChessRules.from_fen(entry.fen)
		if int(entry.limit) == 1:
			var mates := 0
			for action: Dictionary in ChessRules.legal_actions(state):
				if ChessRules.evaluate_outcome(ChessRules.apply_unchecked(state,action)) == "black_win": mates += 1
			if mates == 0:
				printerr("No death puzzle mate: ",entry.name)
				quit(1)
				return
		count += 1
	print("Content positions verified: ",count)
	quit()
