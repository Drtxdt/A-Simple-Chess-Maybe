extends SceneTree

const Memory = preload("res://scripts/core/encounter_memory.gd")
var failures: Array[String] = []
var checks := 0
var mates := 0
var proofs: Array = []

func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures.append(message)
		printerr("FAIL: ", message)

func step(state: BoardState, move: String) -> BoardState:
	var action := ChessRules.find_action(state, move)
	if action.is_empty():
		check(false, "Illegal fixture " + move + " at " + ChessRules.to_fen(state))
		return state
	check(ChessRules.evaluate_outcome(state) == "", "Fixture starts before terminal " + move)
	return ChessRules.apply_action(state, action).state

func play(moves: Array, start: BoardState = null) -> BoardState:
	var state := start.copy() if start != null else Prologue.checkpoint()
	for move: String in moves: state = step(state, move)
	return state

func mate(state: BoardState, move: String) -> void:
	var after := step(state, move)
	check(ChessRules.evaluate_outcome(after) == "black_win", "Verified real mate " + move)
	if ChessRules.evaluate_outcome(after) == "black_win": mates += 1

func verify_lock(prefix: String, lock: String, old: Array) -> void:
	var state := play(Array(prefix.split(" ")))
	for move: String in old:
		var previous := step(state, move)
		check(ChessRules.in_check(previous, 1) and ChessRules.evaluate_outcome(previous) == "", "Old finish only checks " + move)
		check(ChessRules.legal_actions(previous).map(ChessRules.uci) == ["h5g6"], "New escape was previously blocked")
	var locked := step(state, lock)
	var replies := ChessRules.legal_actions(locked)
	check(replies.size() == 7, "All seven cannon defences enumerated")
	for reply: Dictionary in replies: mate(ChessRules.apply_action(locked, reply).state, "g2g5")
	proofs.append({"prefix": prefix, "lock": lock, "replies": replies.map(ChessRules.uci), "finish": "g2g5"})

func verify_double(bridge: String, finishes: Array) -> void:
	var prefix := "h2g2 h5h4 a2a4c h7h5 " + bridge
	var state := play(Array(prefix.split(" ")))
	var replies := ChessRules.legal_actions(state)
	check(replies.size() == 2, "Both bishop interpositions covered")
	for reply: Dictionary in replies:
		var after: BoardState = ChessRules.apply_action(state, reply).state
		for move: String in finishes:
			mate(after, move)
			var final := step(after, move)
			var facts := Memory.terminal_facts(final)
			check(facts.attackers.size() == 2 and facts.screens[0].owner == "opponent", "Enemy bishop creates double check")
	proofs.append({"prefix": prefix, "replies": replies.map(ChessRules.uci), "finishes": finishes})

func _initialize() -> void:
	verify_lock("h2g3 h7g7 a2h2 e6h3 g3h3 g7g1", "h2g2", ["h2h1c", "h3g3"])
	verify_lock("f7h6 e6f7 h2h3 h7g7 h6f7 g7g1", "a2g2", ["a2h2c"])
	verify_double("d6f4", ["f4g3", "f4g5"])
	verify_double("d6b4", ["b4e1", "b4e7"])
	var c_position := play(Array("h2g1 h5h4 a2a4c h7h5 d6f4 h4h3".split(" ")))
	mate(c_position, "f7g5")
	check(mates == 23, "All 23 supplied continuations verified")
	# New B moves the bishop first. Blindly copying the old final move leaves h5 open.
	var b_old := play(Array("h2g2 e6f5 a2a4c h5h4 d6f4 f5g4".split(" ")))
	for old_finish: String in ["f4g3", "f4g5"]:
		var after_old := step(b_old, old_finish)
		check(ChessRules.evaluate_outcome(after_old) == "" and ChessRules.legal_actions(after_old).map(ChessRules.uci) == ["h4h5"], "B old finish leaves the freed escape")
	var b_new := play(Array("h2g2 e6f5 a2b2c h5h4 b2b4 h7h5 d6f4 f5g4".split(" ")))
	check(ChessRules.evaluate_outcome(step(b_new, "f4g3")) == "black_win", "New B five-decision counter-mate")
	check(ChessRules.evaluate_outcome(step(b_new, "f4g5")) == "black_win", "New B accepts both actual mates")
	proofs.append({"variant": "B", "line": "h2g2 e6f5 a2b2c h5h4 b2b4 h7h5 d6f4 f5g4 f4g3", "black_decisions": 5})
	# D uses three orthodox pieces. Two screens stop the white cannon rescuing its king.
	var d_prefix := "h2g1 h5h4 d6f4 e6b3 f7h6 h7h8"
	var d_new := play(Array(d_prefix.split(" ")))
	var d_final := step(d_new, "a2h2")
	check(ChessRules.evaluate_outcome(d_final) == "black_win" and d_final.black_relic == 1, "New D orthodox mate without spending loan")
	check(Memory.terminal_facts(d_final).ordinary_mate, "D is an ordinary rook mating net")
	check(not ChessRules.attacks_from(d_final, ChessRules.square("h8"), ChessRules.square("h2")), "Two actual screens stop white cannon recapture")
	var d_cannon := step(d_new, "a2h2c")
	check(not ChessRules.in_check(d_cannon, 1) and ChessRules.evaluate_outcome(d_cannon) == "", "D turning the same rook into cannon loses the check")
	var d_old := play(Array("h2g1 h5h4 a2a4c h7h6 d6f4 h4h5 f7g5".split(" ")))
	check(ChessRules.evaluate_outcome(d_old) == "" and not ChessRules.in_check(d_old, 1), "D copying C knight finish no longer checks")
	proofs.append({"variant": "D", "line": d_prefix + " a2h2", "black_decisions": 4, "counterexample": "a2h2c"})
	var ordinary_a_first := Array("h2g3 h7g7 a2a4 g7g6 a4h4".split(" "))
	var ordinary_a_record := Memory.make_record(Prologue.checkpoint(), ordinary_a_first, play(ordinary_a_first), {"variant": "first"})
	var ordinary_a_intent := {"memory_changes": Memory.changes_for(ordinary_a_record, "A")}
	var ordinary_a_trigger := play(Array("h2g3 h7g7 a2a4".split(" ")))
	check(Memory.memory_change(ordinary_a_trigger, ordinary_a_intent).get("new_move", "") == "g7g8", "Ordinary rook victory remembered when king blocks g1 retreat")
	var ordinary_a_new := Array("h2g3 h7g7 a2a4 g7g8 g3h2 e6d5 h2h3 g8f8 a4g4 f8g8 g4g5".split(" "))
	check(ChessRules.evaluate_outcome(play(ordinary_a_new)) == "black_win", "A ordinary-first branch has verified new ordinary finish")
	var a_old_copy := step(play(Array("h2g3 h7g7 a2a4 g7g8".split(" "))), "a4h4")
	check(ChessRules.evaluate_outcome(a_old_copy) == "", "A old ordinary rook finish no longer mates")
	var ordinary_d_first := Array("f7h6 e6f7 a2a5 h5h4 d6g3".split(" "))
	var ordinary_d_record := Memory.make_record(Prologue.checkpoint(), ordinary_d_first, play(ordinary_d_first), {"variant": "first"})
	check(Memory.choose_variant(ordinary_d_record) == "D", "Ordinary knight-evasion victory selects D")
	var ordinary_d_trigger := step(Prologue.checkpoint(), "f7h6")
	check(Memory.memory_change(ordinary_d_trigger, {"memory_changes": Memory.changes_for(ordinary_d_record, "D")}).get("new_move", "") == "e6d5", "D remembers the actual bishop decision")
	var ordinary_d_new := Array("f7h6 e6d5 a2a5 h5h4 a5d5 h7g7 d6g3".split(" "))
	check(ChessRules.evaluate_outcome(play(ordinary_d_new)) == "black_win", "D rook clears the bishop block before ordinary bishop mate")
	var ordinary_d_old := play(Array("f7h6 e6d5 a2a5 h5h4 d6g3".split(" ")))
	check(ChessRules.evaluate_outcome(ordinary_d_old) == "" and ChessRules.legal_actions(ordinary_d_old).map(ChessRules.uci).has("h4g5"), "D old finish leaves g5 open behind the blocking bishop")
	proofs.append({"variant": "A", "line": ordinary_a_new, "source": "ordinary_first_victory"})
	proofs.append({"variant": "D", "line": ordinary_d_new, "source": "ordinary_first_victory"})
	var first := SaveStore.fresh_profile()
	var untouched := JSON.stringify(first)
	var profile := Memory.begin_match(first)
	check(JSON.stringify(first) == untouched and profile.campaign.current_match.intent.variant == "first", "Begin is pure and no false history")
	var origin := Prologue.checkpoint()
	var moves: Array = Prologue.LINES[0].duplicate()
	var final := play(moves)
	var record := Memory.make_record(origin, moves, final)
	check(not record.is_empty() and record.facts.screens[0].piece == -6, "Fact-derived own king screen")
	check(record.facts.borrowed and not record.facts.ordinary_mate, "Borrowed final cause recognised")
	check(Memory.make_record(origin, ["h2a8"], final).is_empty(), "Invalid record rejected")
	var settlement := Memory.settle_match(profile, final, moves, origin)
	check(settlement.accepted and settlement.outcome == "black_win", "Real mate settles")
	profile = settlement.profile
	check(not Memory.settle_match(profile, final, moves, origin).accepted, "Repeated callback cannot settle twice")
	for fate: String in ["execute", "spare", "release"]:
		var chosen := Memory.apply_verdict(profile, fate)
		check(chosen.accepted and chosen.first and chosen.profile.fate == fate, "First verdict " + fate)
		check(chosen.profile.relic == (fate != "release"), "Reward matches verdict " + fate)
		check(not Memory.apply_verdict(chosen.profile, "execute").accepted, "Duplicate verdict ignored " + fate)
	profile = Memory.apply_verdict(profile, "release").profile
	var first_victory := JSON.stringify(profile.campaign.first_victory)
	profile = Memory.begin_match(profile)
	check(profile.campaign.current_match.intent.variant == "A", "Matching previous loss selects A")
	var change_position := play(Array("h2g3 h7g7 a2h2 e6h3 g3h3".split(" ")))
	var intent: Dictionary = profile.campaign.current_match.intent
	var change := Memory.memory_change(change_position, intent)
	check(change.get("old_move", "") == "g7g6" and change.get("new_move", "") == "g7g1", "Memory aligned to actual prior decision")
	check(Memory.memory_change(Prologue.checkpoint(), intent).is_empty(), "Different position does not claim memory")
	var restored_intent: Dictionary = JSON.parse_string(JSON.stringify(intent))
	check(Memory.memory_change(change_position, restored_intent) == JSON.parse_string(JSON.stringify(change)), "Reload preserves variation")
	var replayed := Memory.replay(record, 3)
	check(replayed.ok and replayed.readonly, "Readonly replay available")
	var record_before := JSON.stringify(record)
	replayed.state.cells[0] = ChessRules.QUEEN
	check(JSON.stringify(record) == record_before, "Trial replay is an independent copy")
	var damaged := record.duplicate(true)
	damaged.moves[0] = "h2a8"
	check(not Memory.replay(damaged, 0).ok, "Damaged replay rejected")
	check(Memory.replay(JSON.parse_string(JSON.stringify(record)), 3).ok, "Record hash survives save/load numeric conversion")
	var store := SaveStore.new("user://tests/v03_memory_" + str(Time.get_ticks_usec()))
	check(store.save_profile(profile), "Memory and intent profile is serialisable")
	var loaded := store.load_profile()
	check(loaded.campaign.current_match.intent.variant == "A", "Saved current variation retained")
	check(Memory.replay(loaded.campaign.last_record, 3).ok, "Stored last game remains valid")
	var corrupt_profile := profile.duplicate(true)
	corrupt_profile.campaign.last_record.moves[0] = "h2a8"
	check(not store.save_profile(corrupt_profile), "Save rejects corrupted readonly record")
	var before_loan := JSON.stringify(profile)
	var receipt := Memory.prepare_loan(profile, "death-1", "anchor")
	check(not receipt.is_empty() and receipt.text.begins_with("回到上一处"), "Receipt explains local destination")
	check(JSON.stringify(profile) == before_loan, "Preparing and cancelling debt leave profile unchanged")
	var borrowed := Memory.confirm_loan(profile, receipt)
	check(borrowed.accepted and borrowed.profile.ledger.debts == 1 and borrowed.profile.ledger.revivals == 0, "Confirm records debt only")
	profile = borrowed.profile
	check(not Memory.confirm_loan(profile, receipt).accepted, "Duplicate debt click ignored")
	profile = Memory.confirm_loan(profile, Memory.prepare_loan(profile, "death-2")).profile
	check(profile.ledger.debts == 2, "Another visit can borrow once")
	profile = Memory.begin_match(profile, true)
	check(profile.campaign.current_match.repay, "Repayment is explicit")
	check(Memory.prepare_loan(profile, "death-3").is_empty(), "Repayment loss cannot create loan loop")
	check(not Memory.settle_match(profile, origin, [], origin).accepted and profile.ledger.debts == 2, "Restart and ongoing board do not repay")
	var second := Memory.settle_match(profile, final, moves, origin)
	check(second.accepted and second.repaid == 1 and second.profile.ledger.debts == 1, "Finished repayment deducts one")
	check(JSON.stringify(second.profile.campaign.first_victory) == first_victory, "First victory immutable")
	var second_verdict := Memory.apply_verdict(second.profile, "execute")
	check(second_verdict.accepted and not second_verdict.first and second_verdict.profile.fate == "release" and not second_verdict.profile.relic, "Rematch does not rewrite permanent first reward")
	check(not Memory.settle_match(second.profile, final, moves, origin).accepted, "Repayment callback idempotent")
	var draw_profile := Memory.begin_match(profile, true)
	var draw_start := ChessRules.from_fen("7K/8/8/8/8/8/Rk6/8 b - - 0 1")
	var drawn := step(draw_start, "b2a2")
	var draw_result := Memory.settle_match(draw_profile, drawn, ["b2a2"], draw_start)
	check(draw_result.accepted and draw_result.repaid == 1 and draw_result.outcome == "dead_position", "A legal finished draw repays")
	check(not Memory.settle_match(draw_profile, drawn, [], drawn).accepted, "Starting at a terminal board cannot repay without play")
	check(not Memory.apply_verdict(draw_result.profile, "spare").accepted, "Draw gives no verdict")
	var claim_start := ChessRules.from_fen("7K/8/8/8/8/8/8/kr6 b - - 99 1")
	var claim_end := step(claim_start, "b1b2")
	check(not Memory.settle_match(draw_profile, claim_end, ["b1b2"], claim_start).accepted, "Claimable draw not settled automatically")
	var claim_result := Memory.settle_match(draw_profile, claim_end, ["b1b2"], claim_start, true)
	check(claim_result.accepted and claim_result.outcome == "claimed_draw" and claim_result.repaid == 1, "Confirmed legal draw claim repays once")
	var loss_profile := Memory.begin_match(profile, true)
	var loss_start := ChessRules.from_fen("7k/8/5KQ1/8/8/8/8/8 w - - 0 1")
	var lost := step(loss_start, "g6g7")
	var loss_result := Memory.settle_match(loss_profile, lost, ["g6g7"], loss_start)
	check(loss_result.accepted and loss_result.outcome == "white_win" and loss_result.repaid == 1, "Real loss repays without victory")
	check(not Memory.apply_verdict(loss_result.profile, "spare").accepted, "Loss gives no verdict")
	check(Memory.begin_attempt(loss_result.profile).campaign.current_match.id == loss_result.profile.campaign.current_match.id, "Repayment terminal cannot auto-revive into another repayment")
	var ordinary_loss := Memory.settle_match(Memory.begin_match(profile, false), lost, ["g6g7"], loss_start)
	var next_attempt := Memory.begin_attempt(ordinary_loss.profile)
	check(next_attempt.campaign.current_match.id != ordinary_loss.profile.campaign.current_match.id, "Revival gets a new settlement identity")
	check(next_attempt.campaign.current_match.intent == ordinary_loss.profile.campaign.current_match.intent, "Revival keeps the fixed variation and seed")
	check(Memory.settle_match(next_attempt, final, moves, origin).accepted, "Revived attempt can settle its own real terminal")
	check(not Memory.latest_defeat(loss_result.profile.campaign).is_empty(), "Player loss does not erase opponent's remembered defeat")
	check(intent.preferred_evasion == "h2g3", "Suggestion follows the actual previous branch for memory alignment")
	var ordinary := play(Array("h2g3 h7g7 a2h2 e6h3 g3h3 g7g6 h3g3".split(" ")))
	check(Memory.terminal_facts(ordinary).ordinary_mate, "Ordinary discovered rook mate acknowledged")
	var report := {"checks": checks, "verified_mates": mates, "proofs": proofs, "failures": failures}
	var file := FileAccess.open("res://tests/output/v03_memory.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(report, "  "))
	file.close()
	print(JSON.stringify({"checks": checks, "verified_mates": mates, "failures": failures}))
	quit(0 if failures.is_empty() else 1)
