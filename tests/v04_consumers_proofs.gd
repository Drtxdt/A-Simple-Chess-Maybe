extends "res://tests/v04_consumers_matrix.gd"
## Deterministic multi-ply complement to the short-budget mixed corpus.
const Campaign = preload("res://scripts/core/lost_found_campaign.gd")

func run() -> void:
	begun = Time.get_ticks_msec()
	var cases: Array = []
	var index := 0
	for fixture: String in ["theirs", "yours", "both", "free"]:
		var origin: BoardState = Campaign.fixture_origin(fixture)
		var intent := {"mode": "guided", "variant": "first", "seed": 404, "chapter": "lost_found", "fixture": fixture}
		var before := JSON.stringify(origin.to_dict())
		var proof := solver.solve(origin, intent, 1200)
		demand(proof.get("status") == "proven", fixture + " current production chapter proof", index)
		if proof.get("status") != "proven": continue
		verify_proof(origin, intent, proof, index)
		var state := origin.copy()
		var decisions: Array = []
		for code: String in proof.line:
			var reference := index_actions(Slow.legal(state))
			var action := ChessRules.find_action(state, code)
			if not validate_action(state, action, reference, "chapter proof", index, true): break
			audit_preview(state, action, reference, index)
			if state.turn == 1:
				var reply := policy.choose(state, intent)
				demand(ChessRules.uci(reply) == code, fixture + " production white follows checked proof", index)
			else:
				var suffix := solver.solve(state, intent, 1200)
				demand(suffix.get("status") == "proven", fixture + " every black prefix remains independently proven", index)
				if suffix.get("status") == "proven": verify_proof(state, intent, suffix, index)
				decisions.append({"state": state.to_dict(), "proof": suffix})
			state = ChessRules.apply_action(state, action).state
		for side in [1, -1]:
			var changed := origin.copy()
			if side == 1: changed.white_ticket = 1 - changed.white_ticket
			else: changed.black_ticket = 1 - changed.black_ticket
			demand(not CoachSession._proof_matches(changed, [], proof), fixture + " stale ticket signature rejected", index)
		demand(solver.verify_line(origin, intent, proof.line), fixture + " production verifier agrees with independent replay", index)
		unchanged(origin, before, "chapter solver/preview/replay", index)
		cases.append({"fixture": fixture, "origin": origin.to_dict(), "proof": proof, "decisions": decisions})
		index += 1
	var both := Campaign.fixture_origin("both") as BoardState
	both.white_ticket = 0
	var joint_intent := {"mode": "guided", "variant": "first", "seed": 404, "chapter": "lost_found", "fixture": "both"}
	demand(not solver.verify_line(both, joint_intent, ["P@h6", "P@h7", "e4e8"]), "no-white-ticket return-mate counterexample rejects old proof")
	var yours := Campaign.fixture_origin("yours") as BoardState
	var your_intent := joint_intent.duplicate()
	your_intent.fixture = "yours"
	demand(not solver.verify_line(yours, your_intent, ["P@d2", "f2e3", "d2d1q"]), "promotion to queen cannot be relabelled as proven mate")
	var report := {"checks": checks, "failures": failures, "cases": cases, "proofs": proof_rows, "summary": summary, "elapsed_ms": Time.get_ticks_msec() - begun,
		"inputs": fingerprints(), "lesson_model_sha256": FileAccess.get_sha256("res://scripts/core/lesson_model.gd")}
	var file := FileAccess.open(output_directory.path_join("v04_consumers_proofs.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(report, "  "))
	file.close()
	print(JSON.stringify({"checks": checks, "failures": failures, "proofs": proof_rows.size(), "proof_plies": summary.proof_plies, "preview_calls": summary.preview_calls, "preview_returns": summary.preview_returns, "elapsed_ms": report.elapsed_ms}))
	quit(0 if failures.is_empty() else 1)
