class_name EndgameGuide
extends RefCounted
## Complete, offline bishop-and-knight mating guidance. No change to legality.

const TRIANGLE := [0, 1, 2, 3, 9, 10, 11, 18, 19, 27]
var distances: PackedByteArray

func _init() -> void:
	if FileAccess.file_exists("res://assets/data/kbnk.bin"):
		distances = FileAccess.get_file_as_bytes("res://assets/data/kbnk.bin")

func supports(state: BoardState) -> bool:
	if state.white_box != 0 or state.black_box != 0: return false
	if not state.seat.is_empty() or state.white_ticket != 0 or state.black_ticket != 0: return false
	if distances.size() != 5242880 or state.turn != -1:
		return false
	var pieces: Array[int] = []
	for piece in state.cells:
		if piece != 0: pieces.append(piece)
	pieces.sort()
	return pieces == [-6,-3,-2,6]

func _transform(index: int, flip_x: bool, flip_y: bool, diagonal: bool) -> int:
	var x := index % 8
	var y := index / 8
	if flip_x: x = 7-x
	if flip_y: y = 7-y
	return x*8+y if diagonal else y*8+x

func distance(state: BoardState) -> int:
	if state.white_box != 0 or state.black_box != 0: return 0
	if not state.seat.is_empty() or state.white_ticket != 0 or state.black_ticket != 0: return 0
	var wk := state.cells.find(6)
	var bk := state.cells.find(-6)
	var bishop := state.cells.find(-3)
	var knight := state.cells.find(-2)
	if mini(mini(wk,bk),mini(bishop,knight)) < 0: return 0
	var flip_x := wk%8 > 3
	var flip_y := wk/8 > 3
	var normalized := _transform(wk,flip_x,flip_y,false)
	var diagonal := normalized/8 > normalized%8
	wk = _transform(wk,flip_x,flip_y,diagonal)
	bk = _transform(bk,flip_x,flip_y,diagonal)
	bishop = _transform(bishop,flip_x,flip_y,diagonal)
	knight = _transform(knight,flip_x,flip_y,diagonal)
	var index := ((10 if state.turn == 1 else 0)+TRIANGLE.find(wk))*262144+bk*4096+bishop*64+knight
	return int(distances[index])

func choose(state: BoardState) -> Dictionary:
	if not supports(state): return {}
	var best: Dictionary = {}
	var best_distance := 256
	for action: Dictionary in ChessRules.legal_actions(state):
		var next := ChessRules.apply_unchecked(state,action)
		if ChessRules.evaluate_outcome(next) == "black_win": return action
		var value := distance(next)
		if value > 0 and value < best_distance:
			best = action
			best_distance = value
	return best

