extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var evasion := "h2g3"
	var white_depth := 2
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--evasion="): evasion = arg.trim_prefix("--evasion=")
		if arg.begins_with("--white-depth="): white_depth = int(arg.trim_prefix("--white-depth="))
	var state := Prologue.checkpoint()
	var history: Array = Prologue.COUNTER.duplicate()
	for move in [evasion]:
		var action := ChessRules.find_action(state,move)
		assert(not action.is_empty())
		state = ChessRules.apply_unchecked(state,action,true)
		history.append(move)
	var ai := ChessAI.new()
	var outcome := ""
	for ply in range(100):
		outcome = ChessRules.evaluate_outcome(state)
		if outcome != "": break
		var started := Time.get_ticks_msec()
		var move := ChessRules.find_action(state,Prologue.suggestion(history))
		if move.is_empty(): move = ai.choose(state,4 if state.turn == -1 else white_depth,state.turn == 1,45000 if state.turn == -1 else 12000)
		history.append(ChessRules.uci(move))
		state = ChessRules.apply_unchecked(state,move,true)
		print("PLY ",ply," ",history[-1]," ",Time.get_ticks_msec()-started,"ms ",ChessRules.to_fen(state))
	var report := {"evasion":evasion,"white_depth":white_depth,"outcome":outcome,"moves":history,"fen":ChessRules.to_fen(state)}
	DirAccess.make_dir_recursive_absolute("res://tests/output")
	var file := FileAccess.open("res://tests/output/probe_"+evasion+"_"+str(white_depth)+".json",FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"\t"))
	file.close()
	print(JSON.stringify(report))
	quit()
