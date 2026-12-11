extends SceneTree
## Compare H and the real white selector, accepting advice but declining rewind.
## Run with -- --qa 0..3 where bit 0 grants a conversion and bit 1 starts white.
func _initialize() -> void:
	var num := int(OS.get_cmdline_user_args()[-1])
	var fen := "3r4/8/8/8/5k2/8/4K3/8 "+("b" if num<2 else "w")+" - - 0 1"
	var s := ChessRules.from_fen(fen)
	s.black_relic = num%2
	s.repetition = {ChessRules.position_key(s):1}
	var intent := {"mode":"guided","variant":"first","seed":0}
	var steps := []
	var repeated := []
	for i in range(40):
		if not ChessRules.evaluate_outcome(s).is_empty(): break
		var a: Dictionary
		var entry := {}
		if s.turn == 1:
			a = OpponentPolicy.new().choose(s,intent)
		else:
			var proof := CoachSolver.new().solve(s,intent,1200)
			var stall := CoachSession.stall_reason(s,[],proof,{})
			entry = {"proof":proof.status,"stall":stall.kind,"time_ms":proof.elapsed_ms,"timeout":proof.timed_out}
			if proof.status == "proven":
				a = proof.move
			elif stall.kind in ["mate_in_one","draw_move","draw_claim","forced_defence"]:
				a = stall.action
			else:
				a = proof.fallback_move
		if a.is_empty(): break
		entry.move = ChessRules.uci(a)
		s = ChessRules.apply_action(s,a).state
		var n := int(s.repetition.get(ChessRules.position_key(s),0))
		if n > 1: repeated.append([i+1,n])
		steps.append(entry)
		print(i+1," ",entry," ",n)
	var report := {"fen":fen,"loan":num%2,"steps":steps,"outcome":ChessRules.evaluate_outcome(s),"repeated":repeated}
	DirAccess.make_dir_recursive_absolute("res://tests/output")
	var file := FileAccess.open("res://tests/output/rook_probe_%d.json"%num,FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"  "))
	file.close()
	print(JSON.stringify(report))
	quit()
