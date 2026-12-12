extends SceneTree
## Offline training only. Enumerate the full legal breadth of two decisions
## following each authored practice root. Reads neither test cuts nor results.
const INTENT := {"mode":"guided","variant":"first","seed":0}
var policy := OpponentPolicy.new()
var cases := []
var terminals := []
var roots := []
var errors := []

func _initialize() -> void:
	var index := 0
	var count := 1
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--index="): index = int(arg.get_slice("=",1))
		if arg.begins_with("--count="): count = int(arg.get_slice("=",1))
	var source := FileAccess.open("res://tests/fixtures/v03/coverage_template.csv",FileAccess.READ)
	source.get_csv_line()
	while not source.eof_reached():
		var row := source.get_csv_line()
		if row.size() < 3: continue
		if not roots.has(row[2]): roots.append(row[2])
	# Also include today's natural continuation from all legal check evasions,
	# in case production replies differ from any historical practice path.
	var solver := CoachSolver.new(policy)
	for action: Dictionary in ChessRules.legal_actions(Prologue.checkpoint()):
		var moves: Array = Prologue.COUNTER.duplicate()
		var board := _play(Prologue.checkpoint(),action,moves)
		for depth in range(3):
			if ChessRules.evaluate_outcome(board) != "": break
			var path := " ".join(moves)
			if not roots.has(path): roots.append(path)
			var proof := solver.solve(board,INTENT,1200)
			if proof.status != "proven" or proof.distance <= 1: break
			board = _play(board,proof.move,moves)
	var serial := 0
	for path: String in roots:
		var board := Prologue.checkpoint()
		var moves := Array(path.split(" "))
		for code: String in moves.slice(2):
			var a := ChessRules.find_action(board,code)
			if a.is_empty():
				errors.append(path)
				break
			board = ChessRules.apply_action(board,a).state
		for action: Dictionary in ChessRules.legal_actions(board):
			serial += 1
			if (serial - 1) % count != index: continue
			var branch := moves.duplicate()
			var after := _play(board,action,branch)
			if _terminal(after,branch): continue
			for next_action: Dictionary in ChessRules.legal_actions(after):
				var line := branch.duplicate()
				var next := _play(after,next_action,line)
				if _terminal(next,line): continue
				cases.append({"id":" ".join(line),"state":next.to_dict(),"position":ChessRules.position_key(next)})
		print(index," ",path," ",cases.size()," states")
	var data := {"intent":INTENT,"roots":roots,"actions":serial,"terminals":terminals,"cases":cases,"errors":errors}
	var target := FileAccess.open("res://tests/output/expand_%02d.json" % index,FileAccess.WRITE)
	target.store_string(JSON.stringify(data))
	target.close()
	print(JSON.stringify({"index":index,"actions":serial,"cases":cases.size(),"terminals":terminals.size(),"errors":errors}))
	quit(0 if errors.is_empty() else 1)

func _play(board: BoardState,action: Dictionary,moves: Array) -> BoardState:
	moves.append(ChessRules.uci(action))
	var after := ChessRules.apply_action(board,action).state as BoardState
	if ChessRules.evaluate_outcome(after) != "": return after
	var reply := policy.choose(after,INTENT)
	moves.append(ChessRules.uci(reply))
	return ChessRules.apply_action(after,reply).state

func _terminal(board: BoardState,moves: Array) -> bool:
	var outcome := ChessRules.evaluate_outcome(board)
	if outcome == "": return false
	terminals.append({"moves":moves,"outcome":outcome})
	return true
