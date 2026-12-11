extends SceneTree
## Test every defender's response from the pictured position, with or without
## the right to borrow. No AI is assumed for the bare king.
const POSITION := "3r4/8/8/8/5k2/8/4K3/8 "
var failures := []
var paths := 0
var longest := 0
var edges := 0
var visited := {}

func verify(s: BoardState, ply: int) -> void:
	var terminal := ChessRules.evaluate_outcome(s)
	visited[ChessRules.position_key(s)] = true
	if terminal == "black_win":
		paths += 1
		longest = maxi(longest,ply)
		return
	if not terminal.is_empty() or ply >= 13:
		failures.append(ChessRules.to_fen(s))
		return
	var moves := ChessRules.legal_actions(s) if s.turn == 1 else [RookGuide.choose(s)]
	var d := RookGuide.distance(s)
	if moves.is_empty():
		failures.append("missing response")
		return
	for move: Dictionary in moves:
		if move.is_empty():
			failures.append("missing hint")
			return
		var result := ChessRules.apply_action(s,move)
		edges += 1
		if not result.ok or RookGuide.distance(result.state) >= d or RookGuide.distance(result.state) < 0:
			failures.append(ChessRules.to_fen(s)+" "+ChessRules.uci(move))
			return
		verify(result.state,ply+1)

func _initialize() -> void:
	var roots := []
	for turn in ["b","w"]:
		for borrowed in [0,1]:
			var s := ChessRules.from_fen(POSITION+turn+" - - 0 1")
			s.black_relic = borrowed
			s.repetition = {ChessRules.position_key(s):1}
			paths = 0
			longest = 0
			edges = 0
			visited.clear()
			verify(s,0)
			if paths == 0 or longest != (13 if turn == "b" else 12):
				failures.append("unexpected distance")
			roots.append({"turn":turn,"loan":borrowed,"paths":paths,"max_plies":longest,"edges":edges,"positions":visited.size()})
	var report := {"roots":roots,"failures":failures}
	DirAccess.make_dir_recursive_absolute("res://tests/output")
	var file := FileAccess.open("res://tests/output/rook_branches.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"  "))
	file.close()
	print(JSON.stringify(report))
	quit(0 if failures.is_empty() else 1)
