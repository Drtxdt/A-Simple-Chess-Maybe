extends SceneTree
## 运行 godot --headless --path . --script res://tests/ink_reversal_proof.gd
## 本脚本独立复核设计好的白方应招和“本局借炮”。不调用 AI，不改动存档。
## 只借用原工程纯规则。每条线原地走子，检测所有白方应将和最后一步的全部将死解。

const ROUTES := [
	["王作炮架", "h2g3 h7g7 a2h2 e6h3 g3h3 g7g6", ["h2h1c", "h3g3"]],
	["马去马回", "f7h6 e6f7 h2h3 h7g7 h6f7 g7g6", ["a2h2c"]],
	["借象吃炮", "h2g1 e6d7 a2a7 h5g4 f7h6 g4h3", ["a7h7c"]],
	["借白象·右", "h2g2 h5h4 a2a4c h7h5 d6f4 e6g4", ["f4g3", "f4g5"]],
	["借白象·左", "h2g2 h5h4 a2a4c h7h5 d6f4 e6c4", ["f4g3", "f4g5"]]
]
const EVASIONS := ["f7h6","h2g1","h2g2","h2g3"]
const INTERPOSITIONS := ["e6c4","e6g4"]
var failures := 0
var verified_mates := 0

func expect(ok: bool, context: String) -> bool:
	if not ok:
		push_error(context)
		failures += 1
	return ok

func _initialize() -> void:
	for route: Array in ROUTES:
		verify_line(route[0], route[1], route[2])
	print("Verified ",verified_mates," exact mate endings across ",ROUTES.size()," lines. Failures: ",failures)
	quit(1 if failures else 0)

func verify_line(label: String, line: String, expected: Array) -> void:
	var state := ChessRules.from_fen(ChessRules.OPENING_FEN)
	state.white_relic = 1
	state.repetition = {ChessRules.position_key(state): 1}
	print("\n", label)
	var reply_counts: Array = []
	for notation in ("e4h7 b7h7c " + line).split(" "):
		var legal := ChessRules.legal_actions(state)
		var names := legal.map(ChessRules.uci)
		names.sort()
		if state.turn == 1 and notation != "b7h7c":
			reply_counts.append(legal.size())
		if notation in INTERPOSITIONS:
			expect(names == INTERPOSITIONS, "Unexpected white defenses " + str(names))
		var move := ChessRules.find_action(state,notation)
		if not expect(not move.is_empty(),"Illegal move " + notation + " in " + ChessRules.to_fen(state)):
			return
		var result := ChessRules.apply_action(state,move)
		if not expect(result.ok,"Refused move " + notation):
			return
		state = result.state
		if notation == "b7h7c":
			# 用独立构造的状态核对本局借用权。
			expect(state.white_relic == 0,"White charge was not spent")
			state.black_relic = 1
			state.repetition = {ChessRules.position_key(state): 1}
			var escapes := ChessRules.legal_actions(state).map(ChessRules.uci)
			escapes.sort()
			expect(escapes == EVASIONS,"Unexpected escapes " + str(escapes))
		expect(ChessRules.evaluate_outcome(state).is_empty(),"Premature end after " + notation)
	print("  White options after reversal ",reply_counts)
	print("  Last decision ", ChessRules.to_fen(state), " black_relic=",state.black_relic)
	var mates: Array = []
	for legal_move: Dictionary in ChessRules.legal_actions(state):
		var after: BoardState = ChessRules.apply_action(state, legal_move).state
		if ChessRules.evaluate_outcome(after) == "black_win":
			var notation := ChessRules.uci(legal_move)
			mates.append(notation)
			expect(after.cells.count(6)==1 and after.cells.count(-6)==1,"Missing king")
			expect(ChessRules.legal_actions(after).is_empty() and ChessRules.in_check(after,1),"Invalid mate " + notation)
			if line.ends_with("e6c4") or line.ends_with("e6g4"):
				var attackers := ChessRules.attackers(after,ChessRules.square("h4"),-1)
				expect(attackers.size()==2 and attackers.has(ChessRules.square("a4")) and attackers.has(legal_move.to),"Expected double check")
				if line.ends_with("e6c4"):
					# 只做反事实检验。去掉 a4 的炮，白王应当恰好能从 g4 逃走。
					var without_cannon := after.copy()
					without_cannon.cells[ChessRules.square("a4")] = 0
					expect(ChessRules.legal_actions(without_cannon).map(ChessRules.uci) == ["h4g4"],"Without cannon, expected h4g4")
			if notation.ends_with("c"):
				expect(after.black_relic==0,"Black charge was not spent")
			verified_mates += 1
			print("  ",notation,"# ", ChessRules.to_fen(after))
	mates.sort()
	expect(mates == expected,"Wrong mates " + str(mates) + " expected " + str(expected))
