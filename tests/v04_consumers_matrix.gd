extends SceneTree
## Independent consumer audit of the frozen rules corpus. No authored test ID
## or expected reply is passed to production policy/search code.
const Slow = preload("res://tests/v04_returns_reference.gd")
const CORPUS := "res://docs/evidence/v04/rules/v04_returns_corpus.json"
const CORPUS_DIGEST := "5b6f831950ba497b6131f67b4e40a6642b41bfd40a860a6b4f26c1bf108fe48b"
const AI_DEPTH := 1
const AI_NODES := 256
const HINT_MS := 3
const SOURCES := ["scripts/core/board_state.gd", "scripts/core/rules.gd", "scripts/core/chess_ai.gd", "scripts/core/opponent_policy.gd", "scripts/core/coach_solver.gd", "scripts/core/coach_session.gd", "scripts/core/coach_history.gd", "scripts/core/move_preview.gd", "scripts/core/endgame_guide.gd", "scripts/core/rook_guide.gd", "scripts/core/opening_freedom.gd", "scripts/core/lost_found_content.gd", "scripts/core/lost_found_campaign.gd", "scripts/core/save_store.gd", "tests/v04_returns_reference.gd", "tests/v04_consumers_matrix.gd"]
var checks := 0
var failures: Array = []
var rows: Array = []
var proof_rows: Array = []
var processed := 0
var start_index := 0
var limit := 2112
var begun := 0
var policy := OpponentPolicy.new()
var solver := CoachSolver.new(policy)
var summary := {"guided_ai": 0, "free_ai": 0, "white_policy": 0, "hint_proven": 0, "hint_unresolved": 0, "hint_terminal": 0, "hint_timeout": 0, "hint_fallbacks": 0, "proof_plies": 0, "preview_calls": 0, "preview_returns": 0, "consumer_returns": 0, "malformed_return_shapes": 0, "king_losses": 0, "mutations": 0, "ticket_signatures": 0, "stall_actions": 0}
var timing := {"guided_ai": [], "free_ai": [], "white_policy": [], "hint": [], "preview": []}
var inputs: Dictionary = {}
var disk_inputs: Dictionary = {}
var loaded_proofs_hash := ""
var report_path := ""
var output_directory := "res://tests/output"

func demand(ok: bool, label: String, id: int = -1) -> void:
	checks += 1
	if not ok:
		failures.append({"id": id, "label": label})
		if failures.size() <= 20: printerr("FAIL consumer ", id, " ", label)

func _initialize() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--start="): start_index = int(arg.trim_prefix("--start="))
		if arg.begins_with("--limit="): limit = int(arg.trim_prefix("--limit="))
		if arg.begins_with("--evidence="): output_directory = arg.trim_prefix("--evidence=")
	DirAccess.make_dir_recursive_absolute(output_directory)
	report_path = output_directory.path_join("v04_consumers_%d_%d.json" % [start_index, limit])
	call_deferred("run")

func fingerprints() -> Dictionary:
	var result: Dictionary = {}
	for path: String in SOURCES:
		# A headless process retains its loaded scripts while other agents edit
		# on disk. Record the exact loaded code and report disk drift separately.
		var source: Script = load("res://" + path)
		result[path] = source.source_code.sha256_text()
	return result

func disk_fingerprints() -> Dictionary:
	var result: Dictionary = {}
	for path: String in SOURCES: result[path] = FileAccess.get_sha256("res://" + path)
	return result

func same_state(a: BoardState, b: BoardState) -> bool:
	return a.cells == b.cells and a.turn == b.turn and a.castling == b.castling and a.en_passant == b.en_passant and a.halfmove == b.halfmove and a.fullmove == b.fullmove and a.white_relic == b.white_relic and a.black_relic == b.black_relic and a.white_ticket == b.white_ticket and a.black_ticket == b.black_ticket and a.repetition == b.repetition and a.last_move == b.last_move

func index_actions(actions: Array) -> Dictionary:
	var result: Dictionary = {}
	for action: Dictionary in actions: result[Slow.notation(action)] = action
	return result

func unchanged(s: BoardState, before: String, who: String, id: int) -> void:
	var equal := JSON.stringify(s.to_dict()) == before
	if not equal: summary.mutations += 1
	demand(equal, who + " did not mutate source", id)

func validate_action(s: BoardState, action: Dictionary, reference: Dictionary, who: String, id: int, required: bool) -> bool:
	if action.is_empty():
		demand(not required, who + " returned an action on live position", id)
		return false
	var shape := ChessRules.action_shape_valid(action)
	demand(shape, who + " action shape", id)
	if not shape: return false
	var code := ChessRules.uci(action)
	demand(reference.has(code), who + " independent legality " + code, id)
	if not reference.has(code): return false
	if action.get("kind", "move") == "return_pawn":
		summary.consumer_returns += 1
		var exact := action.size() == 2 and not action.has("from") and action.has("to")
		summary.malformed_return_shapes += int(not exact)
		demand(exact, who + " return has no source or extra fields", id)
	var actual := ChessRules.apply_action(s, action)
	demand(actual.ok, who + " production apply", id)
	if not actual.ok: return false
	var expected := Slow.apply(s, reference[code], true)
	demand(same_state(actual.state, expected), who + " independent transition", id)
	var kings := expected.cells.count(6) == 1 and expected.cells.count(-6) == 1 and not Slow.checked(expected, s.turn)
	summary.king_losses += int(not kings)
	demand(kings, who + " both kings and own safety", id)
	return true

func audit_preview(s: BoardState, action: Dictionary, reference: Dictionary, id: int) -> void:
	var before := JSON.stringify(s.to_dict())
	var code := ChessRules.uci(action)
	var began := Time.get_ticks_usec()
	var preview := MovePreview.inspect(s, action)
	timing.preview.append(Time.get_ticks_usec() - began)
	summary.preview_calls += 1
	summary.preview_returns += int(action.get("kind") == "return_pawn")
	demand(preview.get("legal", false), "preview accepts independent legal " + code, id)
	if not preview.get("legal", false): return
	var expected := Slow.apply(s, reference[code], true)
	demand(same_state(preview.state, expected), "preview exact independent state " + code, id)
	demand(preview.signature == MovePreview.signature(s), "preview binds full input signature", id)
	demand(preview.outcome == Slow.outcome(expected), "preview independent terminal " + code, id)
	demand(ChessRules.uci(preview.action) == code, "preview returns same canonical action", id)
	if action.get("kind") == "return_pawn":
		demand(not preview.action.has("from") and preview.action.size() == 2 and preview.captured == 0, "preview canonical non-capturing return", id)
	for pair: Array in [[s, preview.escapes_before], [expected, preview.escapes_after]]:
		var white := (pair[0] as BoardState).copy()
		white.turn = 1
		var desired: Array = []
		var king := white.cells.find(6)
		for reply: Dictionary in Slow.legal(white):
			if reply.get("kind") != "return_pawn" and int(reply.get("from", -1)) == king: desired.append(reply.to)
		desired.sort()
		var got: Array = pair[1].duplicate()
		got.sort()
		demand(got == desired, "preview white king escape map", id)
	var expected_guards: Array = []
	for source in range(64):
		if expected.cells[source] * s.turn < 0 and Slow._threat(expected, source, int(action.to)): expected_guards.append(source)
	demand(Array(preview.guards) == expected_guards, "preview attack guards", id)
	var loss := MovePreview.explain_loss(s, expected, action)
	if action.get("kind") == "return_pawn": demand(not loss.has("from") and loss.get("to") == action.to, "return explanation does not invent source", id)
	unchanged(s, before, "preview and explanation", id)
	# A discarded trial must not be an alias of the live value object.
	preview.state.cells[int(action.to)] = 0
	preview.state.white_ticket = 1
	preview.state.black_ticket = 1
	preview.state.repetition.clear()
	unchanged(s, before, "discarded preview mutation", id)

func verify_proof(s: BoardState, intent: Dictionary, proof: Dictionary, id: int) -> void:
	var line: Array = proof.get("line", [])
	demand(not line.is_empty(), "proven result contains concrete line", id)
	if line.is_empty(): return
	demand(proof.signature == OpponentPolicy.signature(s, intent), "proof binds input tickets/clocks/history/intent", id)
	demand(ChessRules.uci(proof.move) == str(line[0]) and int(proof.distance) == (line.size() + 1) / 2, "proof first action and actual black decisions", id)
	var actual := s.copy()
	var reference := s.copy()
	var steps: Array = []
	for code: String in line:
		demand(Slow.outcome(reference).is_empty(), "proof cannot continue beyond independent terminal", id)
		var candidates := index_actions(Slow.legal(reference))
		demand(candidates.has(code), "proof independent legal step " + code, id)
		if not candidates.has(code): return
		var action := ChessRules.find_action(actual, code)
		demand(not action.is_empty(), "proof production legal step " + code, id)
		if action.is_empty(): return
		if actual.turn == 1:
			var white := policy.choose(actual, intent)
			demand(not white.is_empty() and ChessRules.uci(white) == code, "proof uses actual fixed white policy", id)
		actual = ChessRules.apply_action(actual, action).state
		reference = Slow.apply(reference, candidates[code], true)
		demand(same_state(actual, reference), "proof full state transition " + code, id)
		demand(actual.cells.count(6) == 1 and actual.cells.count(-6) == 1, "proof never captures king", id)
		steps.append({"action": code, "key": Slow.key(reference), "signature": OpponentPolicy.signature(actual, intent), "outcome": Slow.outcome(reference)})
		summary.proof_plies += 1
	demand(Slow.outcome(reference) == "black_win" and ChessRules.evaluate_outcome(actual) == "black_win", "proven line reaches real independent black mate", id)
	proof_rows.append({"id": id, "intent": intent, "input_signature": proof.signature, "line": line, "source": proof.get("source", "search"), "steps": steps, "final": reference.to_dict()})

func signature_tests(s: BoardState, intent: Dictionary, id: int) -> void:
	var seen_policy: Dictionary = {}
	var seen_preview: Dictionary = {}
	for white in range(2):
		for black in range(2):
			var variant := s.copy()
			variant.white_ticket = white
			variant.black_ticket = black
			seen_policy[OpponentPolicy.signature(variant, intent)] = true
			seen_preview[MovePreview.signature(variant)] = true
	demand(seen_policy.size() == 4 and seen_preview.size() == 4, "signatures distinguish all four ticket pairs on same board/history", id)
	summary.ticket_signatures += 1

func audit_entry(raw: Dictionary) -> void:
	var id := int(raw.id)
	var s := BoardState.from_dict(raw.state)
	demand(s != null, "frozen state decodes", id)
	if s == null: return
	var before := JSON.stringify(s.to_dict())
	var reference := index_actions(Slow.legal(s))
	var actual_codes: Array = reference.keys()
	actual_codes.sort()
	var frozen: Array = raw.reference_actions.duplicate()
	frozen.sort()
	demand(actual_codes == frozen, "independent actions reproduce frozen corpus", id)
	var outcome := Slow.outcome(s)
	var intent := {"mode": "guided" if id % 2 == 0 else "free", "variant": "first", "seed": 404,
		"chapter": "lost_found" if id % 4 < 2 else "courtesy", "fixture": "free" if id % 4 < 2 else ""}
	signature_tests(s, intent, id)
	var row := {"id": id, "input_signature": OpponentPolicy.signature(s, intent), "outcome": outcome, "actions": {}, "proof_status": "", "hint_timed_out": false, "intent": intent, "timing_us": {}}
	var previews: Dictionary = {}
	for mode: String in ["guided_ai", "free_ai"]:
		var started := Time.get_ticks_usec()
		var action := ChessAI.new().choose(s, AI_DEPTH, mode == "guided_ai", AI_NODES, mode == "guided_ai")
		row.timing_us[mode] = Time.get_ticks_usec() - started
		timing[mode].append(row.timing_us[mode])
		demand(outcome.is_empty() or action.is_empty(), mode + " returns nothing after a terminal", id)
		var valid := validate_action(s, action, reference, mode, id, outcome.is_empty())
		if valid:
			summary[mode] += 1
			row.actions[mode] = ChessRules.uci(action)
			previews[ChessRules.uci(action)] = action
		else: demand(action.is_empty() or not outcome.is_empty(), mode + " respects terminal", id)
		unchanged(s, before, mode, id)
	if s.turn == 1:
		var started := Time.get_ticks_usec()
		var action := policy.choose(s, intent)
		row.timing_us.white_policy = Time.get_ticks_usec() - started
		timing.white_policy.append(row.timing_us.white_policy)
		demand(outcome.is_empty() or action.is_empty(), "policy returns nothing after a terminal", id)
		if validate_action(s, action, reference, "white policy", id, outcome.is_empty()):
			summary.white_policy += 1
			row.actions.white_policy = ChessRules.uci(action)
			previews[ChessRules.uci(action)] = action
			var again := policy.choose(s.copy(), intent)
			demand(again == action, "white policy is stable for complete snapshot", id)
		unchanged(s, before, "white policy", id)
	var began := Time.get_ticks_usec()
	var proof := solver.solve(s, intent, HINT_MS)
	row.timing_us.hint = Time.get_ticks_usec() - began
	row["hint_reported_elapsed_ms"] = proof.get("elapsed_ms", 0)
	timing.hint.append(row.timing_us.hint)
	var status := str(proof.get("status", ""))
	demand(status in ["proven", "unresolved", "terminal"], "hint has explicit proof status", id)
	row.proof_status = status
	row.hint_timed_out = proof.get("timed_out", false)
	summary.hint_timeout += int(row.hint_timed_out)
	if status == "proven":
		summary.hint_proven += 1
		verify_proof(s, intent, proof, id)
		if validate_action(s, proof.move, reference, "proven hint", id, true): previews[ChessRules.uci(proof.move)] = proof.move
	elif status == "terminal":
		summary.hint_terminal += 1
		demand(not outcome.is_empty() and proof.get("outcome", "") == outcome, "hint terminal independently correct", id)
	else:
		summary.hint_unresolved += 1
		demand(proof.get("line", []).is_empty() and proof.get("move", {}).is_empty(), "unresolved hint makes no proof promise", id)
		var fallback: Dictionary = proof.get("fallback_move", {})
		if validate_action(s, fallback, reference, "unproven fallback", id, false):
			summary.hint_fallbacks += 1
			row.actions.hint_fallback = ChessRules.uci(fallback)
			previews[ChessRules.uci(fallback)] = fallback
	unchanged(s, before, "solver", id)
	var stall := CoachSession.stall_reason(s, [], proof, {})
	row.stall = stall.get("kind", "")
	var suggested: Dictionary = stall.get("action", {})
	if validate_action(s, suggested, reference, "stall suggestion", id, false):
		summary.stall_actions += 1
		previews[ChessRules.uci(suggested)] = suggested
		var after := Slow.apply(s, reference[ChessRules.uci(suggested)], true)
		if stall.kind == "mate_in_one": demand(Slow.outcome(after) == "black_win", "stall immediate win really mates", id)
		if stall.kind == "draw_move": demand(Slow.outcome(after) in ["stalemate", "dead_position", "fivefold", "seventy_five"], "stall drawing move really draws", id)
	unchanged(s, before, "stall diagnosis", id)
	# Every input also tests its first ordinary action and first source-less
	# return, regardless of whether any AI happened to select the new action.
	for returned: bool in [false, true]:
		for code: String in actual_codes:
			var action: Dictionary = reference[code]
			if (action.get("kind") == "return_pawn") == returned:
				previews[code] = action
				break
	for action: Dictionary in previews.values(): audit_preview(s, action, reference, id)
	var bad := MovePreview.inspect(s, {"kind": "return_pawn", "to": -1})
	demand(not bad.legal and bad.signature == MovePreview.signature(s), "invalid source-less preview fails without consuming rights", id)
	unchanged(s, before, "all consumers", id)
	rows.append(row)
	processed += 1

func timing_summary() -> Dictionary:
	var result: Dictionary = {}
	for key: String in timing:
		var values: Array = timing[key].duplicate()
		values.sort()
		if values.is_empty(): continue
		result[key] = {"calls": values.size(), "median_ms": float(values[values.size() / 2]) / 1000.0, "p95_ms": float(values[mini(values.size() - 1, int(values.size() * 0.95))]) / 1000.0, "max_ms": float(values[-1]) / 1000.0}
	return result

func write_report(completed: bool) -> void:
	var report := {"completed": completed, "checks": checks, "failures": failures, "processed": processed, "start": start_index, "limit": limit,
		"summary": summary, "timing": timing_summary(), "elapsed_ms": Time.get_ticks_msec() - begun, "budget": {"ai_depth": AI_DEPTH, "ai_nodes": AI_NODES, "hint_requested_ms": HINT_MS, "white_policy": "production defaults", "hint_fallback": "production defaults; request deadline is not a global wrapper timeout"},
		"inputs_before": inputs, "inputs_after": fingerprints(), "disk_inputs_before": disk_inputs, "disk_inputs_after": disk_fingerprints(), "loaded_proofs_semantic_sha256": loaded_proofs_hash, "corpus_digest": CORPUS_DIGEST, "rows": rows, "proofs": proof_rows}
	var file := FileAccess.open(report_path, FileAccess.WRITE)
	file.store_string(JSON.stringify(report, "  "))
	file.close()

func run() -> void:
	begun = Time.get_ticks_msec()
	inputs = fingerprints()
	disk_inputs = disk_fingerprints()
	loaded_proofs_hash = JSON.stringify(CoachSolver._proof_library).sha256_text()
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(CORPUS))
	demand(raw is Dictionary and raw.get("positions", 0) == 2112 and raw.get("corpus_sha256", "") == CORPUS_DIGEST, "exact frozen 2112-position corpus")
	if not raw is Dictionary:
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(output_directory)
	var source_snapshot: Dictionary = {}
	for path: String in SOURCES:
		var source: Script = load("res://" + path)
		source_snapshot[path] = source.source_code
	var source_file := FileAccess.open(output_directory.path_join("v04_consumers_loaded_sources_%d_%d.json" % [start_index, limit]), FileAccess.WRITE)
	source_file.store_string(JSON.stringify(source_snapshot))
	source_file.close()
	var loaded := FileAccess.open(output_directory.path_join("v04_consumers_loaded_proofs_%d_%d.json" % [start_index, limit]), FileAccess.WRITE)
	loaded.store_string(JSON.stringify(CoachSolver._proof_library))
	loaded.close()
	for index in range(start_index, mini(start_index + limit, raw.states.size())):
		audit_entry(raw.states[index])
		if processed % 16 == 0:
			write_report(false)
			print("v04 consumers ", processed, "/", limit, " last=", index, " failures=", failures.size(), " elapsed_ms=", Time.get_ticks_msec() - begun)
	demand(inputs == fingerprints(), "consumer source files unchanged during run")
	demand(summary.mutations == 0 and summary.king_losses == 0 and summary.malformed_return_shapes == 0, "no mutation, lost king or fabricated return source")
	write_report(true)
	print(JSON.stringify({"checks": checks, "failures": failures, "processed": processed, "summary": summary, "timing": timing_summary(), "elapsed_ms": Time.get_ticks_msec() - begun}))
	quit(0 if failures.is_empty() else 1)
