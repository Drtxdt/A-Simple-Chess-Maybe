extends SceneTree
## Full-state ticket durability, replay-authenticated chapter events and read-only records.
var checks := 0
var failures: Array = []
var proofs: Array = []
var base := "user://tests/v04_campaign_" + str(Time.get_ticks_usec())

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("FAIL: ", label)

func same(first: Variant, second: Variant) -> bool:
	return JSON.stringify(JSON.parse_string(JSON.stringify(first))) == JSON.stringify(JSON.parse_string(JSON.stringify(second)))

func play(origin: BoardState, codes: Array) -> BoardState:
	var state := origin.copy()
	for code: String in codes:
		var action := ChessRules.find_action(state, code)
		check(not action.is_empty(), "Legal proof action " + code)
		if action.is_empty(): return state
		state = ChessRules.apply_action(state, action).state
	return state

func earned_profile() -> Dictionary:
	var profile := EncounterMemory.begin_match(SaveStore.fresh_profile())
	profile.ledger.debts = 2
	var start := OpeningFreedom.plain_opening()
	var moves: Array = ["e4b7", "h5g4", "b7g2", "g4f5", "a2f2"]
	var terminal := play(start, moves)
	var settled := EncounterMemory.settle_match(profile, terminal, moves, start)
	check(settled.accepted, "Chapter-one unlock proof is real terminal")
	var verdict := EncounterMemory.apply_verdict(settled.profile, "release")
	check(verdict.accepted and verdict.first, "Chapter-one verdict is distinct")
	return verdict.profile

func commit_line(profile: Dictionary, fixture: String, match_id: String, moves: Array) -> Dictionary:
	var origin := LostFoundCampaign.fixture_origin(fixture)
	var before := JSON.stringify(profile)
	var begun := LostFoundCampaign.begin_match(profile, fixture, origin, match_id, {"mode": "guided", "variant": "first", "seed": 31})
	check(begun.accepted and JSON.stringify(profile) == before, fixture + " begin is pure")
	var updated: Dictionary = begun.profile
	var store := SaveStore.new(base.path_join(match_id))
	check(store.save_profile(updated), fixture + " origin can be durably saved")
	var history: Array = []
	var state := origin.copy()
	var signatures: Array = [state.to_dict()]
	for code: String in moves:
		var action := ChessRules.find_action(state, code)
		check(not action.is_empty(), fixture + " legal " + code)
		if action.is_empty(): break
		var prior := state.copy()
		state = ChessRules.apply_action(state, action).state
		history.append(code)
		check(not LostFoundCampaign.settle_match(updated, state, history).accepted, fixture + " stale saved board cannot settle accepted-new action")
		var advanced := LostFoundCampaign.update_position(updated, state, history)
		check(advanced.accepted, fixture + " committed action verified from origin")
		updated = advanced.profile
		check(updated.chapter2.memories.is_empty(), fixture + " no permanent memory before terminal settlement")
		check(store.save_profile(updated), fixture + " coherent ticket and board write")
		var loaded := SaveStore.new(store.root).load_profile()
		check(SaveStore.same_state(BoardState.from_dict(loaded.session.board), state), fixture + " exact state restored after " + code)
		check(same(loaded.session.intent, updated.session.intent), fixture + " fixed intent restored")
		if code.begins_with("P@"):
			check(not state.last_move.has("from") and state.last_move.size() == 2, "Return record has no fake source")
			check((prior.black_ticket if prior.turn == -1 else prior.white_ticket) == 1 and (state.black_ticket if prior.turn == -1 else state.white_ticket) == 0, "Exactly one actual ticket consumed")
			check(loaded.session.move_log[-1] == code, "Canonical return notation survives disk")
		signatures.append(state.to_dict())
	var ledger: Dictionary = updated.ledger.duplicate(true)
	var campaign: Dictionary = updated.campaign.duplicate(true)
	var settled := LostFoundCampaign.settle_match(updated, state, history)
	check(settled.accepted and settled.outcome == "black_win", fixture + " real black mate settles")
	updated = settled.profile
	check(updated.ledger == ledger and updated.campaign == campaign, fixture + " no implicit repayment or first-chapter reward")
	check(updated.chapter2.completed.get(fixture, false) and updated.chapter2.settled.has(match_id), fixture + " terminal completion is keyed by match")
	check(store.save_profile(updated), fixture + " settlement durably saved")
	updated = SaveStore.new(store.root).load_profile()
	var exact := JSON.stringify(updated)
	check(not LostFoundCampaign.settle_match(updated, state, history).accepted and JSON.stringify(updated) == exact, fixture + " duplicate settlement after fresh load is inert")
	check(LostFoundCampaign.memories_for(updated, fixture, origin).is_empty(), fixture + " same live match does not repeat memory branch")
	var next := LostFoundCampaign.begin_match(updated, fixture, origin, match_id + "-next")
	check(next.accepted, fixture + " next visit can begin")
	check(same(next.profile.chapter2.memories, updated.chapter2.memories), fixture + " entry itself invents no memory")
	proofs.append({"fixture": fixture, "origin": origin.to_dict(), "moves": moves, "states": signatures, "outcome": ChessRules.evaluate_outcome(state)})
	return updated

func _initialize() -> void:
	var profile := earned_profile()
	check(not SaveStore.fresh_profile().chapter2.unlocked, "New profile locked with no phantom progress")
	check(not LostFoundCampaign.begin_match(SaveStore.fresh_profile(), "both", LostFoundCampaign.fixture_origin("both"), "locked").accepted, "Fresh profile cannot fake earned entry")
	var before := JSON.stringify(profile)
	var unlocked := LostFoundCampaign.unlock(profile)
	check(unlocked.chapter2.unlocked and JSON.stringify(profile) == before, "Unlock adds no first-chapter mutation")
	var ticket := LostFoundCampaign.ticket_record(unlocked)
	check(ticket.kind == "first_victory" and SaveStore.valid_record(ticket.record), "No-undo ticket links actual first victory")
	var record_before := JSON.stringify(unlocked)
	for ply in range(ticket.record.states.size()): check(EncounterMemory.replay(ticket.record, ply).ok, "Read-only seal replay valid ply")
	ticket.record.moves[0] = "a1a8"
	check(JSON.stringify(unlocked) == record_before, "Returned inspection record is a deep copy")
	check(LostFoundCampaign.ticket_record(SaveStore.fresh_profile()).is_empty(), "Missing evidence leaves blank ticket")
	var forged: Dictionary = unlocked.campaign.first_victory.record.duplicate(true)
	forged.moves[0] = "a1a8"
	forged.hash = EncounterMemory.record_hash(forged)
	check(not SaveStore.valid_record(forged), "Rehashed fabricated moves fail real replay")
	var fake_profile := unlocked.duplicate(true)
	fake_profile.campaign.first_victory.record = forged
	check(LostFoundCampaign.ticket_record(fake_profile).is_empty(), "Untrusted seal yields blank ticket")
	var branch_origin := OpeningFreedom.plain_opening()
	var branch_moves: Array = ["e4b7", "h5g4"]
	var branch := EncounterMemory.make_record(branch_origin, branch_moves, play(branch_origin, branch_moves), {})
	fake_profile = unlocked.duplicate(true)
	fake_profile.campaign.last_branch = branch
	check(LostFoundCampaign.ticket_record(fake_profile).kind == "branch", "Verified discarded branch takes priority")
	var shared := SaveStore.new(base.path_join("validity"))
	var both := LostFoundCampaign.fixture_origin("both")
	var stateful := LostFoundCampaign.begin_match(unlocked, "both", both, "stateful").profile as Dictionary
	check(shared.save_profile(stateful), "Valid two-ticket state saves")
	for malformed: Variant in [-1, 2, 0.5, true, "1", null]:
		var bad := stateful.duplicate(true)
		bad.session.board.white_ticket = malformed
		check(not shared.save_profile(bad), "Malformed ticket rejected: " + str(malformed))
	var bad := stateful.duplicate(true)
	bad.session.board.white_ticket = 0
	check(not shared.save_profile(bad), "Same squares with different rights cannot share authoritative origin")
	bad = stateful.duplicate(true)
	bad.session.chapter2.event_log = [{"kind": "player_returned_first", "ply": 0}]
	check(not shared.save_profile(bad), "Unverified event cannot be imported")
	bad = stateful.duplicate(true)
	bad.chapter2.completed = {"both": true}
	check(not shared.save_profile(bad), "Completion requires replayed terminal witness")
	bad = stateful.duplicate(true)
	bad.chapter2.settled["fake"] = {"fixture": "both", "outcome": "black_win", "record_hash": "fabricated"}
	check(not shared.save_profile(bad), "Settlement digest without replay proof rejected")
	var dropped := play(both, ["P@h6"])
	var advanced := LostFoundCampaign.update_position(stateful, dropped, ["P@h6"])
	check(advanced.accepted and advanced.profile.session.chapter2.event_log.size() == 1, "Committed action makes one transient observed event")
	check(advanced.profile.chapter2.memories.is_empty(), "Transient event is not permanent memory")
	var undone := LostFoundCampaign.update_position(advanced.profile, both, [])
	check(undone.accepted and undone.profile.session.chapter2.event_log.is_empty() and undone.profile.chapter2.memories.is_empty(), "Undo removes unplayed event with no phantom memory")
	var invalid_last := dropped.to_dict()
	invalid_last.last_move.from = ChessRules.square("a1")
	check(not SaveStore.valid_board(invalid_last), "Fake return from rejected")
	invalid_last = dropped.to_dict()
	invalid_last.black_ticket = 1
	invalid_last.repetition = {ChessRules.position_key(BoardState.from_dict(invalid_last)): 1}
	check(not SaveStore.valid_board(invalid_last), "Returned pawn and unspent ticket cannot coexist")
	var rights := ChessRules.from_fen(ChessRules.START_FEN)
	rights.white_ticket = 1
	rights.black_ticket = 1
	rights.repetition = {ChessRules.position_key(rights): 1}
	rights = play(rights, ["e2e4"])
	check(rights.en_passant == ChessRules.square("e3") and rights.castling == 15, "Rights persistence fixture has actual en passant and castling rights")
	rights = play(rights, ["P@a6"])
	var rights_profile := SaveStore.fresh_profile()
	rights_profile.session = {"board": rights.to_dict(), "move_log": ["e2e4", "P@a6"]}
	check(shared.save_profile(rights_profile), "Returned position with ordinary castling rights saves")
	var rights_loaded := BoardState.from_dict(shared.load_profile().session.board)
	check(SaveStore.same_state(rights_loaded, rights) and rights_loaded.castling == 15 and rights_loaded.en_passant == -1 and rights_loaded.fullmove == 2 and rights_loaded.halfmove == 0, "Return synchronizes ordinary rights and both clocks across disk")
	var different := rights.copy()
	different.white_ticket = 0
	different.repetition = {ChessRules.position_key(different): 1}
	check(not SaveStore.same_state(rights, different) and ChessRules.position_key(rights) != ChessRules.position_key(different), "Full-state equality and repetition keys include unused ticket")
	check(not different.to_dict().has("white_ticket") and not different.to_dict().has("black_ticket"), "Zero tickets retain old board serialization")
	var touched := LostFoundCampaign.begin_match(unlocked, "theirs", LostFoundCampaign.fixture_origin("theirs"), "touched").profile as Dictionary
	var touch_origin := BoardState.from_dict(touched.session.board)
	check(not LostFoundCampaign.observe_interaction(touched, "black_pawn", touch_origin).accepted, "Absent black reserve cannot be claimed as touched pawn")
	var observed := LostFoundCampaign.observe_interaction(touched, "black_ticket", touch_origin)
	check(observed.accepted and touched.session.chapter2.event_log.is_empty() and touched.chapter2.memories.is_empty(), "Real touch API is pure until its returned snapshot is accepted")
	touched = observed.profile
	check(shared.save_profile(touched), "First paper touch can be durably recorded during introduction")
	touched = shared.load_profile()
	check(touched.chapter2.memories.is_empty() and touched.session.chapter2.event_log[0].source == "input", "Reload preserves input receipt without inventing permanent memory")
	check(not LostFoundCampaign.observe_interaction(touched, "white_ticket", touch_origin).accepted, "Repeated click and reload cannot relabel the first touched half")
	check(not LostFoundCampaign.observe_interaction(stateful, "black_pawn", dropped).accepted, "Stale board callback cannot create an interaction receipt")
	var touch_moves: Array = ["a6h6", "P@h7", "f4g6"]
	var touch_final := play(touch_origin, touch_moves)
	touched = LostFoundCampaign.update_position(touched, touch_final, touch_moves).profile
	var touch_settled := LostFoundCampaign.settle_match(touched, touch_final, touch_moves)
	check(touch_settled.accepted and touch_settled.profile.chapter2.memories.size() == 1, "Only actual terminal settles the observed touch")
	touched = touch_settled.profile
	check(touched.chapter2.memories[0].kind == "player_touched_first" and touched.chapter2.memories[0].subject == "black_ticket", "Remembered paper touch never pretends that a pawn was returned")
	check(shared.save_profile(touched) and shared.load_profile().chapter2.memories.size() == 1, "Input receipt and terminal record round-trip together")
	var broken_touch := touched.duplicate(true)
	broken_touch.chapter2.records[0].record.interactions[0].board_signature = "wrong"
	broken_touch.chapter2.records[0].record.hash = EncounterMemory.record_hash(broken_touch.chapter2.records[0].record)
	check(not shared.save_profile(broken_touch), "Rehashed touch receipt must still match the exact real board")
	var later_touch := LostFoundCampaign.observe_interaction(advanced.profile, "white_ticket", dropped)
	check(later_touch.accepted, "Actual paper touch after first committed action has a ply boundary")
	var erased_touch := LostFoundCampaign.update_position(later_touch.profile, both, [])
	check(erased_touch.accepted and erased_touch.profile.session.chapter2.event_log.is_empty(), "Undo before input boundary removes receipt rather than attaching it to another board")
	var theirs := commit_line(unlocked, "theirs", "theirs-one", ["a6h6", "P@h7", "f4g6"])
	var yours := commit_line(unlocked, "yours", "yours-one", ["P@d2", "f2e3", "d2d1n"])
	var joined := commit_line(unlocked, "both", "both-one", ["P@h6", "P@h7", "e4e8"])
	check(theirs.chapter2.memories.is_empty(), "Opponent-only return is not a claimed player event")
	check(yours.chapter2.memories.size() == 1 and yours.chapter2.memories[0].kind == "player_returned_first", "Player-first use produces validated memory")
	check(joined.chapter2.memories.size() == 1, "Two returns do not duplicate player memory")
	var free_kept := commit_line(unlocked, "free", "free-kept", ["g7g6", "h2h3", "h4f2"])
	check(free_kept.chapter2.memories.size() == 1 and free_kept.chapter2.memories[0].kind == "unused_ticket", "Actual independent fourth-game mate can keep the ticket")
	check(BoardState.from_dict(free_kept.session.board).black_ticket == 1 and BoardState.from_dict(free_kept.session.board).white_ticket == 1, "Winning without returns preserves both finite reserves")
	var free_used := commit_line(unlocked, "free", "free-used", ["P@e2", "g2g3", "h4h2"])
	check(free_used.chapter2.memories.size() == 1 and free_used.chapter2.memories[0].kind == "player_returned_first", "Independent fourth-game return route records the actual player choice")
	check(free_kept.chapter2.records[0].record.moves[0] != free_used.chapter2.records[0].record.moves[0], "Fourth-game witnessed wins do not share their first move")
	var free_next := LostFoundCampaign.begin_match(free_kept, "free", LostFoundCampaign.fixture_origin("free"), "free-next").profile as Dictionary
	check(LostFoundCampaign.memories_for(free_next, "free", LostFoundCampaign.fixture_origin("free")).any(func(event: Dictionary) -> bool: return event.kind == "unused_ticket"), "Next independent game sees validated prior unused-ticket memory")
	var draw_origin := LostFoundCampaign.fixture_origin("free")
	var draw_line: Array = ["g8h8", "g2g3", "h8g8", "g1g2", "g8h8", "g2g1", "h8g8", "g1g2", "g8h8", "g2g1", "h8g8", "g1g2"]
	var draw_board := play(draw_origin, draw_line)
	check(ChessRules.evaluate_outcome(draw_board) == "" and ChessRules.can_claim_draw(draw_board), "Fourth-game refusal can reach a real threefold claim without returning either pawn")
	if ChessRules.can_claim_draw(draw_board):
		var draw_profile := LostFoundCampaign.begin_match(unlocked, "free", draw_origin, "free-draw").profile as Dictionary
		draw_profile = LostFoundCampaign.update_position(draw_profile, draw_board, draw_line).profile
		check(not LostFoundCampaign.settle_match(draw_profile, draw_board, draw_line).accepted, "An available draw is never claimed implicitly")
		var draw_settled := LostFoundCampaign.settle_match(draw_profile, draw_board, draw_line, true)
		check(draw_settled.accepted and draw_settled.outcome == "claimed_draw", "Explicit legal draw has its own terminal settlement")
		check(not draw_settled.profile.chapter2.completed.has("free") and draw_settled.profile.ledger == unlocked.ledger, "Accepted draw awards no false victory or debt repayment")
		check(shared.save_profile(draw_settled.profile), "Claimed draw with tickets durably saves")
		var draw_loaded := shared.load_profile()
		check(draw_loaded.chapter2.settled.has("free-draw") and draw_loaded.chapter2.settled["free-draw"].outcome == "claimed_draw", "Claimed draw witness replays on load")
		check(not LostFoundCampaign.settle_match(draw_loaded, draw_board, draw_line, true).accepted, "Reloaded draw settles only once")
		proofs.append({"fixture": "free", "origin": draw_origin.to_dict(), "moves": draw_line, "final": draw_board.to_dict(), "outcome": "claimed_draw", "claimed": true})
	var kept := LostFoundCampaign.keep_ticket(joined, "both-one")
	check(kept.accepted and kept.profile.chapter2.kept_ticket and not joined.chapter2.kept_ticket, "Keeping paper is explicit and pure")
	check(not LostFoundCampaign.keep_ticket(unlocked, "no-match").accepted, "Cannot keep an invented settlement")
	# A queen choice is legal. Actually let the king use f2, then find a legal mate
	# rather than assigning a puzzle-success flag to the promotion.
	var queen_origin := LostFoundCampaign.fixture_origin("yours")
	var queen_line: Array = ["P@d2", "f2e3", "d2d1q", "e3f2"]
	var queen_board := play(queen_origin, queen_line)
	var finish := ""
	for action: Dictionary in ChessRules.legal_actions(queen_board):
		var candidate: BoardState = ChessRules.apply_action(queen_board, action).state
		if ChessRules.evaluate_outcome(candidate) == "black_win":
			finish = ChessRules.uci(action)
			break
	check(finish != "", "Non-knight promotion has an independently found legal continuation")
	if finish != "":
		queen_line.append(finish)
		var queen := commit_line(unlocked, "yours", "queen-one", queen_line)
		check(queen.chapter2.memories.any(func(event: Dictionary) -> bool: return event.kind == "queen_left_f2"), "Queen escape memory records actual white f2 reply")
	var corrupted := joined.duplicate(true)
	corrupted.chapter2.records[0].record.states[1].halfmove = 6
	corrupted.chapter2.records[0].record.hash = EncounterMemory.record_hash(corrupted.chapter2.records[0].record)
	check(not shared.save_profile(corrupted), "Rehashed fabricated intermediate state rejected")
	corrupted = joined.duplicate(true)
	corrupted.chapter2.memories[0].ply = 2
	check(not shared.save_profile(corrupted), "Memory cannot move to a different real event")
	# Primary corruption never turns a committed return into a duplicated reserve.
	var fault := SaveStore.new(base.path_join("backup"))
	check(fault.save_profile(stateful) and fault.save_profile(advanced.profile), "Fault fixture has two complete snapshots")
	var file := FileAccess.open(fault.root.path_join("profile.tmp"), FileAccess.WRITE)
	file.store_string("{partial")
	file.close()
	check(SaveStore.same_state(BoardState.from_dict(fault.load_profile().session.board), dropped), "Uncommitted temporary ignored")
	file = FileAccess.open(fault.root.path_join("profile.json"), FileAccess.WRITE)
	file.store_string("{corrupt")
	file.close()
	var restored := fault.load_profile()
	check(fault.recovered and SaveStore.same_state(BoardState.from_dict(restored.session.board), both), "Backup fallback restores whole pre-return state")
	check(fault.save_profile(restored) and not fault.load_profile().is_empty(), "Recovered snapshot repairs primary")
	var retained := unlocked.duplicate(true)
	var keep_origin := LostFoundCampaign.fixture_origin("theirs")
	var keep_line: Array = ["a6h6", "P@h7", "f4g6"]
	var keep_final := play(keep_origin, keep_line)
	for index in range(14):
		var identifier := "retention-%d" % index
		retained = LostFoundCampaign.begin_match(retained, "theirs", keep_origin, identifier).profile
		retained = LostFoundCampaign.observe_interaction(retained, "black_ticket", keep_origin).profile
		retained = LostFoundCampaign.update_position(retained, keep_final, keep_line).profile
		retained = LostFoundCampaign.settle_match(retained, keep_final, keep_line).profile
	check(retained.chapter2.records.size() == 12 and retained.chapter2.settled.size() == 14 and retained.chapter2.memories.size() == 12, "Bounded full records retain compact replay evidence and only linked memories")
	check(shared.save_profile(retained) and shared.load_profile().chapter2.settled.size() == 14, "Old settled IDs remain validated after full record eviction")
	check(not LostFoundCampaign.begin_match(retained, "theirs", keep_origin, "retention-0").accepted, "Evicted full record cannot permit duplicate match settlement")
	var report := {"checks": checks, "failures": failures, "proofs": proofs, "scope": "pure chapter transactions, actual save round trips, replay-authenticated events, corruption fallback; no scene/native-input claim"}
	var report_path := "res://tests/output/v04_save_campaign.json"
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--report="): report_path = arg.trim_prefix("--report=")
	DirAccess.make_dir_recursive_absolute(report_path.get_base_dir())
	file = FileAccess.open(report_path, FileAccess.WRITE)
	file.store_string(JSON.stringify(report, "  "))
	file.close()
	print(JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)
