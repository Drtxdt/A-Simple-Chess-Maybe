extends SceneTree
func _initialize() -> void:
	var name := "before"
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--name="): name = arg.get_slice("=",1)
	var intent := {"chapter":"courtesy","fixture":"","mode":"guided","seed":404,"variant":"first"}
	var records := []
	var white := ChessRules.from_fen("4k1K1/1N6/n4b2/2N2b2/2R5/5r2/3Q4/2N2R2 w - - 17 23")
	white.white_ticket = 1
	white.black_relic = 1
	white.repetition = {ChessRules.position_key(white):1}
	var began := Time.get_ticks_usec()
	var legal := ChessRules.legal_actions(white)
	var legal_ms := float(Time.get_ticks_usec()-began)/1000.0
	began = Time.get_ticks_usec()
	var reply := OpponentPolicy.new().choose(white,intent)
	var wall := float(Time.get_ticks_usec()-began)/1000.0
	records.append({"id":602,"state":white.to_dict(),"intent":intent,"legal_count":legal.size(),"legal_ms":legal_ms,"policy_ms":wall,"reply":ChessRules.uci(reply)})
	print("profile white ",wall," ",ChessRules.uci(reply))
	var black := ChessRules.from_fen("6k1/N4c2/7Q/p1c5/1NB4K/2Qq4/8/8 b - - 100 46")
	black.white_relic = 1
	black.white_ticket = 1
	black.black_ticket = 1
	black.repetition = {ChessRules.position_key(black):1}
	began = Time.get_ticks_usec()
	legal = ChessRules.legal_actions(black)
	legal_ms = float(Time.get_ticks_usec()-began)/1000.0
	began = Time.get_ticks_usec()
	var solver := CoachSolver.new()
	var direct := solver._mate_in_one(black)
	var direct_ms := float(Time.get_ticks_usec()-began)/1000.0
	began = Time.get_ticks_usec()
	var ai := ChessAI.new()
	var fallback := ai.choose(black,2,false,12000)
	var fallback_ms := float(Time.get_ticks_usec()-began)/1000.0
	began = Time.get_ticks_usec()
	var proof := solver.solve(black,intent,3)
	wall = float(Time.get_ticks_usec()-began)/1000.0
	records.append({"id":1950,"state":black.to_dict(),"intent":intent,"legal_count":legal.size(),"legal_ms":legal_ms,"mate_in_one_ms":direct_ms,
		"mate_in_one":direct,"fallback_ms":fallback_ms,"fallback_nodes":ai.nodes,"fallback":ChessRules.uci(fallback),"solve_ms":wall,"proof":proof})
	var report := {"scope":"Headless CPU diagnostic; not GPU frame performance","records":records}
	var file := FileAccess.open("res://docs/evidence/v04/coach/slow_"+name+".json",FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"  "))
	file.close()
	print(JSON.stringify({"name":name,"white_policy_ms":records[0].policy_ms,"black_fallback_ms":fallback_ms,"black_hint_ms":wall,"fallback":ChessRules.uci(fallback)}))
	quit()
