extends RefCounted
## Read-only projection of a single book. A seat number identifies a guest,
## not the order of arrival (the two counter files may change places).
const Files = preload("res://scripts/core/lost_found_content.gd")
const ROUTE := 0
const LESSONS := 2
const FERRY := 3
const SCORES := 4
const SECTIONS := [ROUTE, LESSONS, FERRY, SCORES]
const PREFIX := {
	"quick":["a2g2","b7f7","e4g6","h5h4"],
	"horse":["e4b7","h5g4","b7g2","g4f5"],
	"fall":["e4b1","b7b1","a2e2","e6f7","d6c7","f7d5","e2e5","h5g4"]
}

static func t(key: String) -> String:
	return CourtText.line("scorebook."+key)

static func verdict(score: Dictionary) -> String:
	match score.get("outcome",""):
		"black_win": return t("add_record_01")
		"white_win": return t("add_record_02")
		"": return t("add_record_03")
		_: return CourtText.line("interface.draw")

static func item(kind: String,title: String,n: int=0,score: Dictionary={},branch:=false) -> Dictionary:
	return {"kind":kind,"title":title,"node":n,"score":score,"branch":branch,
		"index":0,"file":"","tag":verdict(score) if not score.is_empty() else "","note":""}

static func pages(profile: Dictionary,section: int,can_pay: bool) -> Array:
	var result := []
	if section==LESSONS:
		for group in [GameContent.TUTORIAL,GameContent.PRACTICE]:
			var lesson: bool = group==GameContent.TUTORIAL
			for i in group.size():
				var row := item("lesson" if lesson else "practice",group[i].name)
				row.index = i
				row.tag = t(row.kind)
				result.append(row)
	elif section==FERRY:
		for i in GameContent.DEATH.size():
			var row := item("death",GameContent.DEATH[i].name)
			row.index = i
			row.tag = t("death")
			result.append(row)
		result.append(item("fall",t("fall"),0,{},true))
		if can_pay and profile.ledger.debts>0:
			var row := item("repay",t("repay"))
			row.index = 1
			row.tag = t("debt_count") % int(profile.ledger.debts)
			result.append(row)
	else:
		result = _receptions(profile,section==SCORES)
	return result

static func _receptions(profile: Dictionary,archive: bool) -> Array:
	var result := []
	var seen := {}
	var campaign: Dictionary = profile.campaign
	var seat: Dictionary = profile.seat
	if archive:
		for score: Dictionary in campaign.records:
			_record(result,seen,score,t("first"),1)
		_record(result,seen,campaign.first_victory.get("record",{}),t("first"),1)
		_record(result,seen,campaign.get("last_branch",{}),t("entries_09"),1)
	else:
		var first := item("first",t("first"),1,campaign.first_victory.get("record",{}))
		if profile.fate!="": first.note = t("choice_fate_"+profile.fate)
		result.append(first)
		for variant: String in ["quick","cannon","horse"]:
			var row := item(variant,t(variant),1,{},true)
			row.tag = t("variation")
			result.append(row)
	_counter(profile,result,seen,archive)
	_later_games(seat,result,seen,archive)
	if archive:
		result.reverse()
		if result.is_empty(): result.append(item("empty",t("no_score")))
	elif not seat.ending.is_empty():
		var seal := item("ending",t("signed"))
		seal.tag = CourtText.line("seat."+seat.ending.name+"_name")
		result.append(seal)
	else:
		result.append(item("pending",t("pending")))
	return result

static func _counter(profile: Dictionary,result: Array,seen: Dictionary,archive: bool) -> void:
	var counter: Dictionary = profile.chapter2
	# Match identifiers come from the counter at the moment of dealing. Do
	# not rely on JSON key order or on the bounded list of recent recordings.
	var by_id := {}
	for slot: Dictionary in counter.records: by_id[slot.match_id] = slot.record
	var ids: Array = counter.settled.keys().filter(func(key: String) -> bool: return not by_id.has(key))
	ids.sort()
	for key: String in by_id:
		if counter.settled.has(key): ids.append(key)
	var visited := {}
	for id: String in ids:
		var proof: Dictionary = counter.settled[id]
		var file: String = proof.fixture
		var n := Files.ORDER.find(file)+2
		var score: Dictionary = by_id.get(id,proof)
		if archive:
			_record(result,seen,score,Files.TITLES[file],n)
		elif not visited.has(file):
			_file(result,file,score)
			visited[file] = true
	var current: String = profile.session.get("chapter2",{}).get("fixture","")
	if not archive and current in Files.ORDER and not visited.has(current): _file(result,current,{})
	if archive:
		# Older migrated profiles may still have a record without a receipt.
		for slot: Dictionary in counter.records:
			_record(result,seen,slot.record,Files.TITLES[slot.fixture],Files.ORDER.find(slot.fixture)+2)

static func _later_games(seat: Dictionary,result: Array,seen: Dictionary,archive: bool) -> void:
	# Signed games are always in reception order. Witness games belong at
	# the table they interrupted. Two visits to the same final stay distinct.
	var later := {}
	for proof: Dictionary in seat.records.values():
		if proof.kind=="loss" and int(proof.node)<6: continue
		if proof.kind=="audience" and seat.signed.get(str(int(proof.node)))!=proof.id: continue
		later[proof.id] = proof
	for proof: Dictionary in seat.losses.values():
		if proof.kind=="loss" and int(proof.node)>=6: later[proof.id] = proof
	var proofs := later.values()
	proofs.sort_custom(func(a: Dictionary,b: Dictionary) -> bool:
		if a.node!=b.node: return a.node<b.node
		return int(a.id.right(6))<int(b.id.right(6)))
	for proof: Dictionary in proofs:
		var n := int(proof.node)
		var side: bool = proof.kind=="witness"
		var title := CourtText.line("seat.witness_name" if side else "seat.%d_name"%n)
		if archive:
			_record(result,seen,proof,title,n)
			continue
		var fork: bool = proof.kind=="audience" and n in [8,9,12,13]
		var row := item("seat",title,n,proof,side or fork or proof.kind=="loss")
		row.note = _choice_note(proof)
		if side and n<6:
			# A side game at the counter may precede the sixth reception.
			var at := result.size()
			for i in result.size():
				if result[i].node==n: at=i+1
			result.insert(at,row)
		else:
			result.append(row)
			if fork:
				var other: String = {8:"city",9:"river",12:"book",13:"clock"}[n]
				var omitted := item("unvisited",CourtText.line("seat."+other),0,{},true)
				omitted.tag = t("unvisited")
				result.append(omitted)

# Use the signed choice on this page, never a later book's current flags.
static func _choice_note(proof: Dictionary) -> String:
	if proof.kind=="witness": return t("witness")
	if proof.kind=="loss": return t("loss")
	var choice: Dictionary = proof.choice
	var key: String = {6:"food",7:"map",10:"names",11:"investigate",14:"print",15:"child",16:"transfer",17:"petition",19:"cosign"}.get(int(proof.node),"")
	if key=="" or not choice.has(key): return ""
	match key:
		"map","investigate": return CourtText.line("seat."+choice[key])
		"transfer": return t("transfer" if choice.transfer else "declined")
		"cosign": return t("cosign" if choice.cosign else "refuse")
	var value: String = choice[key]
	return t("choice_"+key+"_"+("blank" if value=="" else value))

static func _file(rows: Array,file: String,score: Dictionary) -> void:
	var row := item("file",Files.TITLES[file],Files.ORDER.find(file)+2,score)
	row.file = file
	if score.is_empty(): row.tag = t("on_table")
	rows.append(row)
	if file=="free":
		var origin: Dictionary = score.get("origin",score.get("start",{}))
		var variant := "without_box" if origin.get("black_box",0)==1 else "box"
		var box := item(variant,t(variant),5,{},true)
		box.file = file
		box.tag = t("variation")
		rows.append(box)

static func _record(rows: Array,seen: Dictionary,score: Dictionary,title: String,n: int) -> void:
	if score.is_empty(): return
	var key: String = score.get("hash",score.get("record_hash",""))
	if seen.has(key): return
	seen[key] = true
	var row := item("record",title,n,score)
	row.note = t("plies") % score.moves.size()
	rows.append(row)

static func playable(row: Dictionary) -> bool:
	return row.kind not in ["pending","ending","empty","unvisited"]

static func opening(row: Dictionary) -> BoardState:
	if not row.score.is_empty():
		return BoardState.from_dict(row.score.get("origin",row.score.get("start",{})))
	match row.kind:
		"lesson": return LessonModel.state_for(GameContent.TUTORIAL[row.index])
		"practice": return LessonModel.state_for(GameContent.PRACTICE[row.index])
		"repay","death": return ChessRules.from_fen(GameContent.DEATH[row.index].fen)
		"file","box","without_box": return Files.state(row.file,row.kind=="box")
	var state := ChessRules.court_opening()
	for code: String in PREFIX.get(row.kind,[]):
		var action := ChessRules.find_action(state,code)
		if action.is_empty(): return null
		state = ChessRules.apply_action(state,action).state
	return state
