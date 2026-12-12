extends SceneTree
## Additional composed tactic proofs. Each black input spends a real original.
## No reply is injected. The production player on the opposite side chooses.
## These probes are separate from the scripted audiences in seat_positions.
var checks := 0
var failures := []
var records := []

func demand(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		printerr(message)

func play(before: BoardState, code: String) -> BoardState:
	var result := ChessRules.apply_action(before,ChessRules.find_action(before,code))
	demand(result.ok and ChessRules.evaluate_outcome(before)=="","legal preparatory move " + code)
	return result.state if result.ok else before

func actual_pair(before: BoardState, code: String, node: int) -> void:
	demand(before!=null and SaveStore.valid_board(before.to_dict()),"valid origin " + code)
	if before==null: return
	var after := play(before,code)
	var moves := ChessRules.legal_actions(after)
	var projected := SeatOpponent.worst_copy(after)
	var opponent := SeatOpponent.choose(after,{"node":node,"seed":1472,"mode":"guided","traits":{}})
	demand(ChessRules.evaluate_outcome(after,moves)=="","copy keeps the game open " + code)
	demand(opponent.get("copy",false) and opponent.get("card")==after.seat.carbon,"opponent found real copy " + code + " got " + ChessRules.uci(opponent))
	demand(projected.get("copy",false) and ChessRules.apply_action(after,projected).ok,"legal carbon preview " + code)
	var answer := ChessRules.apply_action(after,opponent)
	demand(answer.ok and answer.state.seat.carbon=="" and SaveStore.valid_board(answer.state.to_dict()),"no echo and valid signed board " + code)
	records.append([code,ChessRules.uci(opponent),moves.size()])

func _initialize() -> void:
	actual_pair(SeatPositions.start(14),"+bun@e5",14)
	# Move the pawn underneath a pinned knight without changing the line.
	var swap := SeatRules.setup(ChessRules.from_fen("8/pn6/8/8/8/5b1p/5kNP/7K b - - 0 1"),19,{"black":["swap"]})
	actual_pair(swap,"+swap@a7b7",19)
	# The knight cannot normally move one square back along its file.
	var archive := SeatRules.setup(ChessRules.from_fen("8/8/6k1/6N1/7K/r4r2/8/8 b - - 0 1"),16,{"black":["archive"]})
	actual_pair(archive,"+archive@f3f4",16)
	# The printer's prehistory includes the two real pawn captures.
	var claim := SeatPositions.start(14,{"evidence":{"receipt":true},"cards":["bun","claim"]})
	claim = play(claim,"e8f7")
	var turn := SeatOpponent.choose(claim,{"node":14,"seed":1472})
	claim = play(claim,ChessRules.uci(turn))
	actual_pair(claim,"+claim@d7",14)
	# Two earlier, independently legal stones are both stamped removable.
	var river := SeatRules.setup(ChessRules.from_fen("4k3/8/r7/2c3K1/r7/7q/8/8 b - - 0 1"),8,{"zone":[35,36]})
	river = play(play(river,"S@d5"),"S@e5")
	var removal := SeatRules.setup(ChessRules.from_fen(ChessRules.to_fen(river)),15,{"black":["remove"],"obstacles":river.seat.obstacles,"movable":[35,36]})
	actual_pair(removal,"+remove@d5",15)
	# Never invent a promotion. Travel all the way up both files, promote
	# and walk back. Only demotion can leave the diagonal blocked here.
	var home := SeatRules.setup(ChessRules.from_fen("8/p7/8/8/8/8/4bkP1/5n1K b - - 0 1"),17,{"black":["home"]})
	for code: String in "a7a5 g2g4 a5a4 g4g5 a4a3 g5g6 a3a2 g6g7 a2a1r g7g8n a1a2 g8h6 a2a3 h6f5 a3a2 f5h4 e2f3 h4g2".split(" "):
		home = play(home,code)
	demand(SeatRules.origin(home,8)==48 and SeatRules.origin(home,14)==14,"two genuine promotions")
	actual_pair(home,"+home@a2",17)
	print(JSON.stringify({"checks":checks,"failures":failures,"pairs":records}))
	quit(0 if failures.is_empty() else 1)
