extends SceneTree
## Replays the exact branch-changing native debt run discovered on 2026-12-11.
## Black choices are fixed; every post-cannon white move uses production policy.
const Memory = preload("res://scripts/core/encounter_memory.gd")
const NATIVE_B_HASH := "f5dcfebcc414067788e9902cce82b2a842e0f9ee488ee704384edea886a3dff2"
const LOSS_BLACK := ["h2g2","g2g1","d6g3","f7h8","h8g6","g6e5","g1h1","e5f7"]
const ORDINARY_BLACK := ["h2g2","a2a5","d6g3"]
const CHANGED_BRANCH_BLACK := ["h2g3","a2h2","g3h3","h3g3"]
const CHANGED_BRANCH_SCORE := ["e4h7","b7h7c","h2g3","h7g7","a2h2","e6h3","g3h3","g7g6","h3g3"]
var checks := 0
var failures: Array[String] = []
var games: Array = []
var policy := OpponentPolicy.new()

func check(ok: bool, why: String) -> bool:
	checks += 1
	if not ok:
		failures.append(why)
		printerr("FAIL: ",why)
	return ok

func canonical(value: Variant) -> String:
	return JSON.stringify(JSON.parse_string(JSON.stringify(value)))

func step(state: BoardState, action: Dictionary, label: String) -> BoardState:
	if not check(not action.is_empty() and ChessRules.evaluate_outcome(state)=="",label+" starts with a legal nonterminal action"): return state
	var result := ChessRules.apply_action(state,action)
	if not check(result.ok,label+" is accepted by shared rules"): return state
	check(result.state.cells.count(ChessRules.KING)==1 and result.state.cells.count(-ChessRules.KING)==1,label+" preserves both kings")
	return result.state

func actual_game(intent: Dictionary, black: Array, label: String) -> Dictionary:
	var state := Prologue.checkpoint()
	var moves: Array = Prologue.COUNTER.duplicate()
	for code: String in black:
		state = step(state,ChessRules.find_action(state,code),label+" black "+code)
		moves.append(code)
		if ChessRules.evaluate_outcome(state)!="": break
		var answer := policy.choose(state,intent)
		if answer.is_empty(): check(false,label+" lacks actual white answer"); break
		moves.append(ChessRules.uci(answer))
		state = step(state,answer,label+" white "+ChessRules.uci(answer))
		if ChessRules.evaluate_outcome(state)!="": break
	games.append({"label":label,"moves":moves,"outcome":ChessRules.evaluate_outcome(state),"variant":intent.get("variant","first"),"mode":intent.get("mode","guided")})
	return {"state":state,"moves":moves}

func settle(profile: Dictionary, played: Dictionary, expected: String) -> Dictionary:
	check(ChessRules.evaluate_outcome(played.state)==expected,"Actual game reaches expected terminal "+expected)
	var result := Memory.settle_match(profile,played.state,played.moves,Prologue.opening())
	check(result.accepted and result.outcome==expected,"Only the actual complete record is settled")
	return result.profile

func native_source() -> Dictionary:
	var path := "res://tests/runtime/native_final/final_debt/appdata/TheLastCourtesy/demo_03/profile.json"
	if not FileAccess.file_exists(path): return {"available":false,"fixture_origin":"the archived native B repayment record "+NATIVE_B_HASH}
	var before := FileAccess.get_sha256(path)
	var envelope: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	check(str(envelope.body).sha256_text()==envelope.sha256,"Native source envelope hash is intact")
	var raw: Dictionary = JSON.parse_string(envelope.body)
	var selected: Dictionary = {}
	for record: Dictionary in raw.campaign.records:
		if record.get("intent",{}).get("variant","")=="B" and record.get("outcome","")=="black_win" and record.moves==CHANGED_BRANCH_SCORE:
			selected = record
	check(not selected.is_empty(),"Select actual B repayment defeat rather than latest repeated D win")
	if not selected.is_empty():
		var replayed := Memory.make_record(BoardState.from_dict(selected.start),selected.moves,BoardState.from_dict(selected.final),selected.intent)
		check(not replayed.is_empty() and replayed.hash==selected.hash and selected.hash==NATIVE_B_HASH,"Actual native B record independently replays to identical terminal/hash")
	check(before==FileAccess.get_sha256(path),"Native source file remains unchanged")
	return {"available":true,"profile_sha256":before,"record_hash":selected.get("hash",""),"moves":selected.get("moves",[]),"record_variant":selected.get("intent",{}).get("variant","")}

func _initialize() -> void:
	var source_hash := FileAccess.get_sha256("res://scripts/core/encounter_memory.gd")
	var observed := native_source()
	var profile := SaveStore.fresh_profile()
	profile.guide.mode = "free"
	profile = Memory.begin_match(profile,false,"first")
	var loss := actual_game(profile.campaign.current_match.intent,LOSS_BLACK,"native-free-loss")
	profile = settle(profile,loss,"white_win")
	profile.ledger.deaths = 1
	profile.ledger.debt_unlocked = true
	var receipt := Memory.prepare_loan(profile,"loss-"+str(profile.campaign.current_match.id),"checkpoint")
	var borrowed := Memory.confirm_loan(profile,receipt)
	check(borrowed.accepted and borrowed.profile.ledger.debts==1,"One real loss receives exactly one confirmed loan")
	profile = Memory.begin_attempt(borrowed.profile)
	profile.ledger.retries = 1
	profile.guide.mode = "guided"
	profile.campaign.current_match.intent.mode = "guided"
	var ordinary := actual_game(profile.campaign.current_match.intent,ORDINARY_BLACK,"native-ordinary-first-win")
	profile = settle(profile,ordinary,"black_win")
	profile = Memory.apply_verdict(profile,"execute").profile
	var permanent := canonical(profile.campaign.first_victory)
	profile = Memory.begin_match(profile,true)
	check(profile.campaign.current_match.intent.variant=="B" and profile.campaign.current_match.repay,"Actual ordinary bishop victory starts the B repayment match")
	var b := actual_game(profile.campaign.current_match.intent,CHANGED_BRANCH_BLACK,"native-B-changed-branch")
	check(b.moves==CHANGED_BRANCH_SCORE,"Production B actually permits the player's alternate g3 branch")
	profile = settle(profile,b,"black_win")
	check(profile.campaign.last_record.hash==NATIVE_B_HASH,"Reconstructed full campaign reproduces the exact native B record")
	check(profile.ledger.debts==0 and profile.ledger.repaid==1,"Repayment win pays one debt once")
	profile = Memory.apply_verdict(profile,"spare").profile
	check(canonical(profile.campaign.first_victory)==permanent and profile.fate=="execute" and profile.relic,"Later verdict preserves the first permanent reward")
	var previous: Dictionary = profile.campaign.last_record.duplicate(true)
	var next := Memory.begin_match(profile,false)
	var intent: Dictionary = next.campaign.current_match.intent
	check(intent.variant=="A","Actual g7g6 defeat takes precedence over previous B/C variant rotation")
	check(intent.preferred_evasion=="h2g3" and not intent.memory_changes.is_empty(),"New intent remembers the actual chosen branch and a real alternative")
	var trigger := Prologue.checkpoint()
	var trigger_log: Array = Prologue.COUNTER.duplicate()
	for code: String in ["h2g3","h7g7","a2h2","e6h3","g3h3"]:
		trigger = step(trigger,ChessRules.find_action(trigger,code),"remembered-prefix "+code)
		trigger_log.append(code)
	var memory := Memory.memory_change(trigger,intent)
	check(memory.get("old_move","")=="g7g6" and memory.get("new_move","")=="g7g1" and memory.get("record_hash","")==NATIVE_B_HASH,"Memory aligns old g6 and legal new g1 to the actual native record")
	var response := policy.choose(trigger,intent)
	check(not response.is_empty() and ChessRules.uci(response)=="g7g1","Production white actually avoids the remembered losing square")
	var after := step(trigger,response,"new-intent actual white")
	var copied := step(after,ChessRules.find_action(after,"h3g3"),"copy-old-final")
	check(ChessRules.in_check(copied,1) and ChessRules.evaluate_outcome(copied)=="","Copying the actual old final king move only checks, not mates")
	var solver := CoachSolver.new()
	var proof := solver.solve(after,intent,1500)
	check(proof.get("status","")=="proven" and solver.verify_line(after,intent,proof.get("line",[])),"The genuine changed position retains a verified ordinary winning continuation")
	if proof.get("status","")=="proven":
		var final := after.copy()
		for code: String in proof.line: final = step(final,ChessRules.find_action(final,code),"verified-new-proof "+code)
		check(ChessRules.evaluate_outcome(final)=="black_win","New proof finishes by actual mate with both kings")
	# A/B/C labels alone must not force another intent when the real trajectory
	# contains the g6 self-block. Canonical B/C defeats without it still rotate D.
	var canonical_b := actual_game(profile.campaign.current_match.intent,["h2g2","a2b2c","b2b4","d6f4","f4g3"],"canonical-B")
	var canonical_b_record := Memory.make_record(Prologue.opening(),canonical_b.moves,canonical_b.state,profile.campaign.current_match.intent)
	check(not canonical_b_record.is_empty() and canonical_b_record.outcome=="black_win" and Memory.choose_variant(canonical_b_record)=="D" and not Memory.changes_for(canonical_b_record,"D").is_empty(),"Canonical B defeat without g7g6 preserves its existing D transition")
	var c_intent := {"mode":"guided","variant":"C","seed":0,"memory_changes":[],"preferred_evasion":"h2g1"}
	var canonical_c := actual_game(c_intent,["h2g1","a2a4c","d6f4","f7g5"],"canonical-C")
	var canonical_c_record := Memory.make_record(Prologue.opening(),canonical_c.moves,canonical_c.state,c_intent)
	check(not canonical_c_record.is_empty() and canonical_c_record.outcome=="black_win" and Memory.choose_variant(canonical_c_record)=="D" and not Memory.changes_for(canonical_c_record,"D").is_empty(),"Canonical C defeat without g7g6 preserves its existing D transition")
	var c_branch := actual_game(c_intent,CHANGED_BRANCH_BLACK,"C-actual-g6-defeat")
	var c_record := Memory.make_record(Prologue.opening(),c_branch.moves,c_branch.state,c_intent)
	check(not c_record.is_empty() and c_record.outcome=="black_win" and Memory.choose_variant(c_record)=="A","Actual g7g6 evidence also wins over a prior C label")
	var store := SaveStore.new("user://tests/v03_native_variant_"+str(Time.get_ticks_usec()))
	next.session = {"phase":"battle","theme":"ink","board":trigger.to_dict(),"move_log":trigger_log,"intent":intent.duplicate(true),"coach_history":{}}
	var signature := OpponentPolicy.signature(trigger,intent)
	var identity := str(next.campaign.current_match.id)
	for round_index in range(3):
		check(store.save_profile(next),"Same next match saves to isolated disk "+str(round_index))
		next = SaveStore.new(store.root).load_profile()
		var loaded_intent: Dictionary = next.campaign.current_match.intent
		check(next.campaign.current_match.id==identity and canonical(loaded_intent)==canonical(intent),"Reload does not reroll match, seed, variant or actual memory "+str(round_index))
		var board := BoardState.from_dict(next.session.board)
		check(OpponentPolicy.signature(board,loaded_intent)==signature and ChessRules.uci(OpponentPolicy.new().choose(board,loaded_intent))=="g7g1","Restored production white retains the actual alternative "+str(round_index))
	check(canonical(next.campaign.first_victory)==permanent and next.ledger.debts==0 and next.ledger.repaid==1,"Saving and reading the new intent changes no permanent award or debt")
	check(source_hash==FileAccess.get_sha256("res://scripts/core/encounter_memory.gd"),"Production memory source remains fixed during this test")
	var report := {"checks":checks,"failures":failures,"scope":"actual native debt sequence replayed through production policy and pure campaign transactions; native source is read-only; all new persistence uses isolated test storage","native_source":observed,"games":games,
		"prior_record_hash":previous.hash,"prior_variant":previous.intent.variant,"chosen_variant":intent.variant,"memory_changes":intent.memory_changes.size(),"actual_reply":ChessRules.uci(response),"copied_finish_outcome":ChessRules.evaluate_outcome(copied),"new_proof":proof.get("line",[]),"memory_source_sha256":source_hash}
	var output := "res://tests/output/v03_memory_native_variant_before.json" if "--before" in OS.get_cmdline_user_args() else "res://tests/output/v03_memory_native_variant.json"
	var file := FileAccess.open(output,FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"  "))
	file.close()
	print(JSON.stringify({"checks":checks,"failures":failures,"variant":intent.variant,"memory_changes":intent.memory_changes.size(),"reply":ChessRules.uci(response)}))
	quit(0 if failures.is_empty() else 1)
