extends SceneTree
## Recreate one off-book action, then always follow 0.2 H. Decline rewinds/draw claims.
## godot --headless --script tests/detour_probe.gd -- --qa --case=0
const STARTS := [
	"h2g1 e6d7 a2h2",
	"h2g2 h5h4 a2b2",
	"h2g3 h7g7 a2a3",
	"f7h6 e6f7 a2b2",
	"h2g1 e6d7 a2a7 h5g4 f7h6 g4h3 g1f1",
	"h2g3 h7g7 a2h2 e6h3 h2g2"
]
func _initialize() -> void:
	var index := 0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--case="): index = int(arg.trim_prefix("--case="))
	var s := Prologue.checkpoint()
	var h: Array = Prologue.COUNTER.duplicate()
	var trail := []
	var first_return := -1
	var start: PackedStringArray = STARTS[index].split(" ")
	var n := 0
	var black := 0
	while n < 40 and ChessRules.evaluate_outcome(s).is_empty():
		var guided := Prologue.suggestion(h)
		var choice: String = start[n] if n < start.size() else guided
		var a := ChessRules.find_action(s,choice)
		if a.is_empty() and n >= start.size():
			a = ChessAI.new().choose(s,4 if s.turn == -1 else 2,s.turn == 1,45000 if s.turn == -1 else 12000)
		if a.is_empty() or (s.turn==1 and n < start.size() and choice != guided):
			printerr("Bad test seed or missing reply")
			quit(1)
			return
		if s.turn == -1: black += 1
		var result := ChessRules.apply_action(s,a)
		if not result.ok:
			quit(1)
			return
		s = result.state
		var code := ChessRules.uci(a)
		h.append(code)
		n += 1
		var visits := int(s.repetition.get(ChessRules.position_key(s),0))
		if visits >= 2 and first_return < 0: first_return = n
		trail.append({"ply":n,"move":code,"fen":ChessRules.to_fen(s),"charge":s.black_relic,"visits":visits,"black_turns":black})
		print(index," ",n," ",code," ",visits)
	var report := {"engine":Engine.get_version_info().string,"case":index,"start":STARTS[index],"first_repeated_ply":first_return,"moves":h,"outcome":ChessRules.evaluate_outcome(s),"ply_cap":40,"trail":trail}
	DirAccess.make_dir_recursive_absolute("res://tests/output")
	var file := FileAccess.open("res://tests/output/detour_%d.json"%index,FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"  "))
	file.close()
	quit()
