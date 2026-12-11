extends SceneTree
## Regression for the old lesson helper on a ticketed promotion. The pre-fix
## missing-from script error is retained separately as review evidence.
func _initialize() -> void:
	var state := ChessRules.from_fen("7K/8/8/8/8/8/1p6/k7 b - - 0 1")
	state.white_ticket = 1
	state.repetition = {ChessRules.position_key(state): 1}
	var action := ChessRules.find_action(state, "b2b1q")
	var next := ChessRules.apply_action(state, action).state as BoardState
	var answer := LessonModel.evaluate(state, action, next, {"objective": "promotion_fork", "success": "ok"})
	var failures: Array = []
	if answer.is_empty() or not answer.get("legal", false): failures.append("ordinary promotion remains a legal lesson attempt with opponent reserve")
	if state.white_ticket != 1 or next.white_ticket != 1: failures.append("lesson inspection mutated a reserve")
	if answer.get("success", true): failures.append("promotion without a cannon target cannot claim objective success")
	print(JSON.stringify({"checks": 3, "failures": failures, "answer": answer, "fen": ChessRules.to_fen(state), "action": action}))
	quit(0 if failures.is_empty() else 1)
