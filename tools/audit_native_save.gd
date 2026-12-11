extends SceneTree
## Read-only native evidence audit. Never instantiates SaveStore or a game scene.
## Usage: --profile=res://tests/runtime/.../profile.json --report=res://docs/evidence/v03/native_final/name.json
const Memory = preload("res://scripts/core/encounter_memory.gd")
var checks := 0
var failures: Array[String] = []
var verified: Dictionary = {}
var record_rows: Array = []
var history_entries := 0
var history_proofs := 0
var discarded_entries := 0

func check(ok: bool, message: String) -> bool:
	checks += 1
	if not ok: failures.append(message)
	return ok

func canonical(value: Variant) -> String:
	return JSON.stringify(JSON.parse_string(JSON.stringify(value)))

func unique_json_keys(text: String) -> bool:
	# JSON.parse_string already checks grammar. This extra pass detects duplicate
	# object keys without mistaking numeric int/float formatting for corruption.
	var stack: Array = []
	var index := 0
	while index < text.length():
		var letter := text[index]
		if letter == "{" or letter == "[":
			stack.append({"object":letter=="{","expect_key":letter=="{","seen":{}})
		elif letter == "}" or letter == "]":
			if not stack.is_empty(): stack.pop_back()
		elif letter == "," and not stack.is_empty():
			stack[-1].expect_key = stack[-1].object
		elif letter == '"':
			var start := index
			index += 1
			while index < text.length():
				if text[index] == "\\": index += 2; continue
				if text[index] == '"': break
				index += 1
			if not stack.is_empty() and stack[-1].object and stack[-1].expect_key:
				var key: Variant = JSON.parse_string(text.substr(start,index-start+1))
				if stack[-1].seen.has(key): return false
				stack[-1].seen[key] = true
				stack[-1].expect_key = false
		index += 1
	return true

func verify_record(record: Dictionary, label: String) -> bool:
	if not check(not record.is_empty() and SaveStore._valid_record(record), label + ": schema and complete record hash"): return false
	var key := str(record.hash)
	if verified.has(key): return true
	var start := BoardState.from_dict(record.start)
	var terminal := BoardState.from_dict(record.final)
	var rebuilt := Memory.make_record(start, record.moves, terminal, record.intent)
	if not check(not rebuilt.is_empty(), label + ": EncounterMemory legally replays every recorded move to the same final state"): return false
	if record.outcome == "claimed_draw":
		if not check(ChessRules.evaluate_outcome(terminal).is_empty() and ChessRules.can_claim_draw(terminal), label + ": claimed draw is actually available"): return false
		rebuilt.outcome = "claimed_draw"
		rebuilt.hash = Memory.record_hash(rebuilt)
	check(rebuilt.outcome == record.outcome, label + ": actual terminal classification matches")
	check(canonical(rebuilt) == canonical(record), label + ": every state, counter, white position and terminal fact matches reconstruction")
	verified[key] = record
	record_rows.append({"label":label,"hash":key,"plies":record.moves.size(),"moves":record.moves,"outcome":record.outcome,"variant":record.intent.get("variant","first"),"mode":record.intent.get("mode","guided")})
	return true

func verify_entry(raw: Variant, label: String, discarded: bool = false) -> void:
	if not check(raw is Dictionary, label + ": entry is an object"): return
	var normalized := CoachHistory._normalize(raw)
	if not check(not normalized.is_empty(), label + ": actual prefix restores exact board and rights"): return
	history_entries += 1
	if discarded: discarded_entries += 1
	var proof: Variant = raw.get("pending_proof",raw.get("proof",{}))
	if proof is Dictionary and proof.get("status","") == "proven":
		check(proof.get("line",[]) is Array and CoachSolver.new().verify_line(BoardState.from_dict(normalized.state),normalized.intent,proof.get("line",[])), label + ": saved proof still produces actual mate against its recorded intent")
		history_proofs += 1

func verify_history(raw: Dictionary, label: String) -> void:
	for index in range(raw.get("snapshots",[]).size()): verify_entry(raw.snapshots[index],label+"/snapshot-"+str(index))
	for field: String in ["checkpoint","nearest_anchor"]:
		if not raw.get(field,{}).is_empty(): verify_entry(raw[field],label+"/"+field)
	for branch: Variant in raw.get("branches",[]):
		if not check(branch is Array,label+": discarded branch is an array"): continue
		for entry: Variant in branch: verify_entry(entry,label+"/discarded",true)

func audit_profile(profile: Dictionary, scenario: String) -> Dictionary:
	var campaign: Dictionary = profile.campaign
	var session: Dictionary = profile.session
	var ledger: Dictionary = profile.ledger
	var current: Dictionary = campaign.current_match
	var first: Dictionary = campaign.first_victory
	var settlements: Dictionary = campaign.settlements
	var receipts: Dictionary = campaign.loan_receipts
	for index in range(campaign.records.size()): verify_record(campaign.records[index],"record-"+str(index+1))
	if not campaign.last_record.is_empty(): verify_record(campaign.last_record,"last-record")
	if not first.is_empty() and not first.get("record",{}).is_empty(): verify_record(first.record,"first-victory")
	var settled_hashes: Dictionary = {}
	var repaid := 0
	var ordinary_losses := 0
	for id: String in settlements:
		var row: Dictionary = settlements[id]
		check(id.begins_with("table-") and int(id.trim_prefix("table-")) > 0 and int(id.trim_prefix("table-")) <= int(campaign.match_serial),"Settlement has one valid match identity: "+id)
		var key := str(row.get("record_hash",""))
		check(verified.has(key),"Settlement refers to a retained, replay-verified record: "+id)
		if verified.has(key): check(row.get("outcome","") == verified[key].outcome,"Settlement outcome equals its actual record: "+id)
		settled_hashes[key] = true
		check(int(row.get("repaid",0)) in [0,1],"One match repays at most one debt: "+id)
		repaid += int(row.get("repaid",0))
		if row.get("outcome","") == "white_win" and int(row.get("repaid",0)) == 0: ordinary_losses += 1
		check(row.get("verdict","") == "" or row.get("outcome","") == "black_win","Only a real player mate receives a verdict: "+id)
	check(settlements.size() <= int(campaign.match_serial),"Settlement count never exceeds created match identities")
	check(campaign.records.size() == mini(settlements.size(),Memory.RECORD_LIMIT),"One retained settled record per settled match, within the retention limit")
	check(repaid == int(ledger.repaid),"Ledger repaid count equals the sum of idempotent settlements")
	check(receipts.size()-repaid == int(ledger.debts),"Remaining debt equals confirmed receipts minus settled repayments")
	check(ordinary_losses == int(ledger.deaths),"Ordinary actual losses explain death visits; repayment losses do not create visits")
	check(int(ledger.revivals) <= int(ledger.deaths),"A death visit cannot award more than one puzzle revival")
	for receipt_id: String in receipts:
		var receipt: Dictionary = receipts[receipt_id]
		check(receipt_id == str(receipt.get("match_id",""))+"/"+str(receipt.get("visit_id","")) and receipt.get("id","") == receipt_id,"Receipt identity is unique to its actual visit")
		var settlement: Dictionary = settlements.get(str(receipt.get("match_id","")),{})
		check(settlement.get("outcome","") == "white_win" and int(settlement.get("repaid",0)) == 0,"Loan belongs to an actual ordinary loss")
		check(receipt.get("destination","") in ["anchor","checkpoint"],"Receipt names an allowed recovery destination")
	if not first.is_empty():
		var initial: Dictionary = settlements.get(str(first.get("match_id","")),{})
		check(initial.get("outcome","") == "black_win" and initial.get("record_hash","") == first.get("record",{}).get("hash",""),"First victory references its original actual mate")
		check(first.get("fate","") == profile.fate and initial.get("verdict","") == profile.fate,"Permanent first verdict agrees with first settlement")
		check(profile.relic == (profile.fate in ["execute","spare"]),"Permanent relic follows first verdict, independently of temporary board charge")
	if not current.is_empty():
		var id := str(current.id)
		check(id == "table-%06d" % int(campaign.match_serial),"Current match is the newest created identity")
		check(bool(current.settled) == settlements.has(id),"Current settled flag and settlement identity agree")
		if current.settled:
			var row: Dictionary = settlements[id]
			check(row.record_hash == campaign.last_record.get("hash","") and row.outcome == current.get("outcome",""),"Current match references the latest actual settled record")
			check(current.get("verdict","") == row.get("verdict",""),"Current verdict and settlement agree")
			var record: Dictionary = campaign.last_record
			var unchanged := canonical(profile)
			var repeated := Memory.settle_match(profile,BoardState.from_dict(record.final),record.moves,BoardState.from_dict(record.start),record.outcome=="claimed_draw")
			check(not repeated.accepted and canonical(repeated.profile)==unchanged and canonical(profile)==unchanged,"Reapplying current settlement is rejected without changing profile or ledger")
		check(canonical(session.get("intent",{})) == canonical(current.intent),"Saved live intent belongs to current match")
	var last_branch: Dictionary = campaign.get("last_branch",{})
	if not last_branch.is_empty():
		verify_record(last_branch,"discarded-last-branch")
		check(last_branch.outcome == "" and not settled_hashes.has(last_branch.hash),"Discarded nonterminal branch was not settled or rewarded")
	verify_history(session.get("coach_history",{}),"session-history")
	if session.get("phase","") in ["battle","mate_view","verdict","other_continue","rematch_offer","repayment_done","draw"]:
		var audit := SaveStore.audit_session(session)
		check(audit.trusted,"Current battle session replays to its exact saved board")
		if current.get("settled",false): check(SaveStore.same_state(BoardState.from_dict(session.board),BoardState.from_dict(campaign.last_record.final)),"Terminal live session equals the current settled final state")
	var narrative: Dictionary = session.get("narrative",{})
	var death: Dictionary = narrative.get("death_snapshot",{})
	if not death.is_empty():
		check(ChessRules.evaluate_outcome(BoardState.from_dict(death.get("board",{})))=="white_win","Retained death snapshot is a real lost board")
		var loss := Memory.make_record(Prologue.opening(),death.get("move_log",[]),BoardState.from_dict(death.board),current.get("intent",{}))
		check(not loss.is_empty() and loss.outcome=="white_win","Retained death snapshot has a real complete defeat log")
	for id: String in narrative.get("memory_seen",{}):
		var source_hash := str(narrative.memory_seen[id])
		check(verified.has(source_hash) and verified[source_hash].outcome=="black_win","Performed opponent memory references a real previous player mate: "+id)
	if scenario == "final_first":
		check(profile.tutorial_done,"Native first run recorded tutorial completion")
		check(settlements.size()==2 and campaign.records.size()==2,"Native first run has exactly two actual wins")
		check(profile.fate=="release" and not profile.relic,"Native release keeps the permanent relic absent")
		check(not last_branch.is_empty() and last_branch.moves==["e4h7","b7h7c","h2g1","e6d7","a2h2","h7h2"],"Native lost-rook branch remains read-only evidence")
		check(current.intent.variant=="C" and narrative.get("memory_seen",{}).has(current.id),"Native rematch retained and performed the real remembered variation")
	elif scenario == "final_debt":
		check(int(ledger.debts)==0 and int(ledger.repaid)==1 and receipts.size()==1 and int(ledger.deaths)==1,"Native debt run has one death, one confirmed loan, one repayment and no remaining debt")
	return {"phase":session.get("phase",""),"tutorial_done":profile.tutorial_done,"first_victory_id":first.get("match_id",""),"first_fate":profile.fate,"permanent_relic":profile.relic,
		"current_match_id":current.get("id",""),"current_settled":current.get("settled",false),"current_variant":current.get("intent",{}).get("variant",""),"settlements":settlements.size(),"confirmed_receipts":receipts.size(),"ledger":ledger,
		"replayed_records":record_rows,"history_entries_replayed":history_entries,"history_proofs_checked":history_proofs,"discarded_history_entries":discarded_entries,"retained_last_branch":not last_branch.is_empty()}

func _initialize() -> void:
	var profile_path := ""
	var report_path := ""
	var scenario := ""
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--profile="): profile_path=arg.trim_prefix("--profile=")
		elif arg.begins_with("--report="): report_path=arg.trim_prefix("--report=")
		elif arg.begins_with("--scenario="): scenario=arg.trim_prefix("--scenario=")
	var allowed := ProjectSettings.globalize_path("res://docs/evidence/v03/native_final/").simplify_path()+"/"
	var destination := ProjectSettings.globalize_path(report_path).simplify_path()
	var source_path := ProjectSettings.globalize_path(profile_path).simplify_path()
	if profile_path.get_file() not in ["profile.json","profile.backup.json"] or not FileAccess.file_exists(profile_path) or not destination.begins_with(allowed) or destination.to_lower()==source_path.to_lower():
		printerr("Explicit native profile and separate native_final report paths are required.")
		quit(2)
		return
	var source_hash := FileAccess.get_sha256(profile_path)
	var source_modified := FileAccess.get_modified_time(profile_path)
	var text := FileAccess.get_file_as_string(profile_path)
	var envelope: Variant = JSON.parse_string(text)
	var summary: Dictionary = {}
	var body_hash := ""
	if check(envelope is Dictionary and envelope.get("body") is String,"Envelope object and string payload"):
		check(unique_json_keys(text),"Envelope has no duplicate object keys")
		body_hash = str(envelope.body).sha256_text()
		check(int(envelope.get("version",0))==SaveStore.VERSION,"Envelope is current v3")
		check(body_hash==envelope.get("sha256",""),"Exact stored payload SHA-256 matches")
		var profile: Variant = JSON.parse_string(envelope.body)
		if check(profile is Dictionary and SaveStore._valid_profile(profile),"Full production profile schema and record checks pass"):
			check(unique_json_keys(envelope.body),"Native payload has no duplicate object keys")
			summary = audit_profile(profile,scenario)
	check(source_hash==FileAccess.get_sha256(profile_path) and source_modified==FileAccess.get_modified_time(profile_path),"Source bytes and modification time remain unchanged")
	var sources: Dictionary = {}
	for path: String in ["scripts/core/rules.gd","scripts/core/board_state.gd","scripts/core/encounter_memory.gd","scripts/core/save_store.gd","scripts/core/coach_history.gd","scripts/core/coach_solver.gd","scripts/core/opponent_policy.gd","assets/data/coach_graph.json","tools/audit_native_save.gd"]:
		sources[path]=FileAccess.get_sha256("res://"+path)
	var report := {"passed":failures.is_empty(),"checks":checks,"failures":failures,"scenario":scenario,"scope":"Read-only native save: actual recorded rules, hashes and accounting; not a retroactive certification of an old build's variant selection. No game instance, save write, invented move or new settlement.","profile_path":profile_path,"profile_sha256":source_hash,"body_sha256":body_hash,"source_unchanged":source_hash==FileAccess.get_sha256(profile_path),"engine":Engine.get_version_info().string,"summary":summary,"code_sha256":sources}
	DirAccess.make_dir_recursive_absolute(destination.get_base_dir())
	var output := FileAccess.open(destination,FileAccess.WRITE)
	if output==null: printerr("Cannot write separate audit report."); quit(3); return
	output.store_string(JSON.stringify(report,"  "))
	output.close()
	print(JSON.stringify({"passed":report.passed,"checks":checks,"failures":failures,"profile_sha256":source_hash,"summary":summary}))
	quit(0 if failures.is_empty() else 1)
