extends SceneTree
## Candidate board only; chapter integration decides whether to adopt it.
const Slow = preload("res://tests/v04_returns_reference.gd")
var checks := 0
var failures: Array = []

func demand(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("FAIL ", label)

func _initialize() -> void:
	var s := ChessRules.from_fen("6k1/5ppp/8/2b5/6nq/8/5PPP/r4NKB b - - 0 1")
	s.white_ticket = 1
	s.black_ticket = 1
	s.repetition = {ChessRules.position_key(s): 1}
	var proofs: Array = []
	for line: Array in [["g7g6", "h2h3", "h4f2"], ["P@e2", "g2g3", "h4h2"]]:
		var state := s.copy()
		var steps: Array = []
		for code: String in line:
			var reference := Slow.legal(state).map(Slow.notation)
			var production := ChessRules.legal_actions(state).map(ChessRules.uci)
			reference.sort()
			production.sort()
			demand(reference == production, "independent legal set before " + code)
			var action := ChessRules.find_action(state, code)
			demand(not action.is_empty(), "legal " + code)
			if action.is_empty(): break
			state = ChessRules.apply_action(state, action).state
			steps.append({"action": code, "key": ChessRules.position_key(state), "state": state.to_dict(), "outcome": ChessRules.evaluate_outcome(state), "legal_before": production})
		demand(ChessRules.evaluate_outcome(state) == "black_win" and Slow.outcome(state) == "black_win", "independent real mate")
		demand(state.black_ticket == (0 if line[0] == "P@e2" else 1), "black ticket follows actual choice")
		demand(state.white_ticket == 1, "ordinary solution retains both tickets")
		proofs.append({"line": line, "steps": steps, "remaining_tickets": [state.white_ticket, state.black_ticket]})
	var all_defences: Dictionary = {}
	for first: String in ["g7g6", "P@e2"]:
		var checked := ChessRules.apply_action(s, ChessRules.find_action(s, first)).state as BoardState
		var branches: Array = []
		for reply: Dictionary in ChessRules.legal_actions(checked):
			var child := ChessRules.apply_action(checked, reply).state as BoardState
			var finish: Dictionary = {}
			for action: Dictionary in ChessRules.legal_actions(child):
				var end := ChessRules.apply_unchecked(child, action, true)
				if ChessRules.evaluate_outcome(end) == "black_win":
					demand(Slow.outcome(end) == "black_win", "independent mate after every defence")
					demand(end.black_ticket == (0 if first == "P@e2" else 1), "all branches keep remaining black rights")
					finish = {"action": ChessRules.uci(action), "key": ChessRules.position_key(end), "state": end.to_dict()}
					break
			demand(not finish.is_empty(), "mate against " + first + " " + ChessRules.uci(reply))
			branches.append({"reply": ChessRules.uci(reply), "key": ChessRules.position_key(child), "finish": finish})
		all_defences[first] = branches
	# A player can deliberately leave both tickets unused and accept a real
	# repetition claim. No invented stalemate or instant narrative draw.
	var draw_line: Array = ["a1a2", "g2g3", "a2a1", "h1g2"]
	for _repeat in range(2): draw_line.append_array(["a1a2", "g2h1", "a2a1", "h1g2"])
	var drawing := s.copy()
	var draw_steps: Array = []
	for code: String in draw_line:
		var action := ChessRules.find_action(drawing, code)
		demand(not action.is_empty(), "draw refusal line legal " + code)
		if action.is_empty(): break
		drawing = ChessRules.apply_action(drawing, action).state
		draw_steps.append({"action": code, "key": ChessRules.position_key(drawing), "state": drawing.to_dict(), "outcome": ChessRules.evaluate_outcome(drawing)})
	demand(drawing.white_ticket == 1 and drawing.black_ticket == 1, "declining returns preserves both tickets")
	demand(ChessRules.can_claim_draw(drawing) and ChessRules.draw_claim(drawing).get("current", false), "real current threefold claim")
	demand(ChessRules.evaluate_outcome(drawing).is_empty(), "claim needs explicit acceptance")
	var legal := ChessRules.legal_actions(s)
	var report := {"checks": checks, "failures": failures, "fen": ChessRules.to_fen(s), "start": s.to_dict(), "piece_count": 64 - s.cells.count(0), "first_moves": legal.map(ChessRules.uci), "black_return_choices": legal.filter(func(a: Dictionary) -> bool: return a.get("kind") == "return_pawn").size(), "proofs": proofs, "all_defences": all_defences, "decline_draw": {"line": draw_line, "steps": draw_steps, "claim": ChessRules.draw_claim(drawing)}, "scope": "independent back-rank fourth-board candidate; both quiet black first moves mate against every legal white response including returns; one uses black ticket and one retains it; no policy or UI acceptance claimed"}
	var file := FileAccess.open("res://tests/output/v04_returns_fourth.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(report, "  "))
	file.close()
	print(JSON.stringify({"checks": checks, "failures": failures, "fen": report.fen, "piece_count": report.piece_count, "black_return_choices": report.black_return_choices, "first_moves": legal.size(), "defences": all_defences.values().map(func(v: Array) -> int: return v.size()), "lines": proofs.map(func(p: Dictionary) -> Array: return p.line)}))
	quit(0 if failures.is_empty() else 1)
