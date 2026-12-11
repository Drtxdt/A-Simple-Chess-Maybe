extends SceneTree
## Independent of AI. Test known candidate positions against actual 0.2 ChessRules.
## Starting position is the checked position after the reveal and one temporary black loan.
var failures := []
var proof := []
var mates := 0

func require(ok: bool, msg: String) -> bool:
	if not ok:
		failures.append(msg)
		printerr("FAIL ",msg)
	return ok

func step(s: BoardState, u: String) -> BoardState:
	var a := ChessRules.find_action(s,u)
	if not require(not a.is_empty(),"Illegal "+u+" from "+ChessRules.to_fen(s)): return s
	var result := ChessRules.apply_action(s,a)
	if not require(result.ok,"Refused "+u): return s
	var t: BoardState = result.state
	require(t.cells.count(6)==1 and t.cells.count(-6)==1,"Both kings "+u)
	return t

func play(uci: String) -> BoardState:
	var s := Prologue.checkpoint()
	for u: String in uci.split(" ",false):
		require(ChessRules.evaluate_outcome(s).is_empty(),"Already ended before "+u)
		s = step(s,u)
	return s

func replies(s: BoardState) -> Array:
	var legal := ChessRules.legal_actions(s).map(ChessRules.uci)
	legal.sort()
	return legal

func mate(s: BoardState, u: String) -> void:
	var t := step(s,u)
	var success := t.turn == 1 and ChessRules.in_check(t,1) and replies(t).is_empty() and ChessRules.evaluate_outcome(t)=="black_win"
	if require(success,"Not mate "+u+" from "+ChessRules.to_fen(s)): mates += 1

func lock_line(prefix: String, lock: String, old: Array) -> void:
	var s := play(prefix)
	var row := {"prefix":prefix,"fen":ChessRules.to_fen(s),"old":{},"new":lock,"finish":"g2g5"}
	for u: String in old:
		var t := step(s,u)
		row.old[u] = replies(t)
		require(ChessRules.in_check(t,1) and replies(t)==["h5g6"],"Check, with sole escape h5g6 after "+u+": "+str(replies(t)))
	var l := step(s,lock)
	var list := replies(l)
	row["all_defences"] = list
	require(list==["g1a1","g1b1","g1c1","g1d1","g1e1","g1f1","g1h1"],"Unexpected defences "+str(list))
	for u: String in list: mate(step(l,u),"g2g5")
	proof.append(row)

func double_line(check: String, finals: Array) -> void:
	var prefix := "h2g2 h5h4 a2a4c h7h5 "+check
	var s := play(prefix)
	var options := replies(s)
	require(options==["e6c4","e6g4"],"Unexpected interposition "+str(options))
	for u: String in options:
		var t := step(s,u)
		for final: String in finals:
			mate(t,final)
			var last := step(t,final)
			require(ChessRules.attackers(last,ChessRules.square("h4"),-1).size()==2,"Expected double check "+final)
	proof.append({"prefix":prefix,"fen":ChessRules.to_fen(s),"all_defences":options,"answers_per_defence":finals})

func _initialize() -> void:
	lock_line("h2g3 h7g7 a2h2 e6h3 g3h3 g7g1","h2g2",["h2h1c","h3g3"])
	lock_line("f7h6 e6f7 h2h3 h7g7 h6f7 g7g1","a2g2",["a2h2c"])
	double_line("d6f4",["f4g3","f4g5"])
	double_line("d6b4",["b4e1","b4e7"])
	var prefix := "h2g1 h5h4 a2a4c h7h5 d6f4"
	var s := play(prefix)
	mate(step(s,"h4h3"),"f7g5")
	proof.append({"prefix":prefix,"fen":ChessRules.to_fen(s),"all_defences":replies(s),"tested_only":"h4h3 f7g5"})
	var report := {"engine":Engine.get_version_info().string,"start":"Prologue.checkpoint()","verified_mate_sequences":mates,"positions":proof,"failures":failures}
	DirAccess.make_dir_recursive_absolute("res://tests/output")
	var file := FileAccess.open("res://tests/output/rematch_proof.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"  "))
	file.close()
	print("Mate sequences: ",mates," | Failures: ",failures.size())
	quit(0 if failures.is_empty() else 1)
