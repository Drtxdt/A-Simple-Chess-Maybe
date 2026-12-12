extends SceneTree
## Independent legal result witnesses. The white mates here exercise the
## settlement code, not a promise that the live AI chooses these exact moves.
const Files = preload("res://scripts/core/lost_found_content.gd")
const WHITE_MATE := ["a1a8","f1g3","g8h8","g3f5","a8g8","f5h6","c5b6","h6f7"]
var checks := 0
var failures := []
var all := []

func check(ok: bool, text: String) -> void:
	checks += 1
	if not ok:
		failures.append(text)
		printerr("FAIL: ",text)

func run_line(state: BoardState,moves: Array) -> BoardState:
	for u in moves:
		var a := ChessRules.find_action(state,u)
		if a.is_empty() or not ChessRules.evaluate_outcome(state).is_empty():
			check(false,"not legal "+u+" in "+str(moves))
			return null
		state = ChessRules.apply_action(state,a).state
	return state

func _initialize() -> void:
	for owner in [true,false]:
		var p := EncounterMemory.begin_match(SaveStore.fresh_profile())
		var moves := ["a2g2","b7f7","e4g6","h5h4","d6g3"]
		var start := ChessRules.court_opening()
		var result := EncounterMemory.settle_match(p,run_line(start,moves),moves,start)
		check(result.accepted,"verified no-box win")
		p = EncounterMemory.apply_verdict(result.profile,"execute" if owner else "release").profile
		check(p.relic == owner,"right from verdict")
		p.ledger.debts = 1
		for key: String in ["theirs","yours","both"]:
			p = settle(p,key,Files.CONTINUATIONS[key],false)
			check(not p.is_empty(),"settle "+key)
		var intent: Dictionary = p.campaign.duplicate(true)
		for row in [[["h4h2"],"black_win",["clerk","execute","office"]],[Files.KEEP_BOTH,"claimed_draw",["both"]],[WHITE_MATE,"white_win",["king"]]]:
			var settled := settle(p,"free",row[0],row[1] == "claimed_draw")
			if settled.is_empty(): continue
			var snapshot := settled.duplicate(true)
			var loaded := RoyalAudience._for_play(func() -> Dictionary: return settled)
			var memory := LostFoundCampaign.memories_for(settled,"free",Files.state("free"))
			var branch: bool = LostFoundCampaign.ticket_record(settled).get("kind","") == "branch"
			check(loaded.layout == {"memories":memory,"branch":branch},"reader prepares signed ticket layout")
			check(loaded.state == snapshot,"ticket layout never mutates a save")
			var witness: Dictionary = settled.chapter2.settled.free
			check(witness.outcome == row[1],"verified "+row[1])
			check(settled.ledger == p.ledger and settled.campaign == intent,"no revision to first visitor")
			for key: String in ["king","clerk","execute","office","both","invented"]:
				var order := RoyalRegister.resolution(settled,"free",key)
				check(not order.is_empty() == (key in row[2]),row[1]+" / "+key)
				if order.is_empty(): continue
				var signed := settled.duplicate(true)
				signed.north = order
				signed.session = {"phase":"supper","chapter":"courtesy","board":ChessRules.from_fen(ChessRules.OPENING_FEN).to_dict(),"move_log":[],"audience":{"receipt":0,"step":10}}
				var dest := SaveStore.new("user://orders/"+str(Time.get_ticks_usec()))
				check(dest.save_profile(signed) and dest.load_profile().get("north",{}) == order,"permanent ruling "+key)
				check(RoyalRegister.resolution(signed,"free",key).is_empty(),"no second signature")
				signed.north.hash = "fake"
				check(not SaveStore._valid_profile(signed),"reject forged order")
				all.append({"box":owner,"moves":row[0],"outcome":witness.outcome,"duty":key})
		var free := Files.state("free",owner)
		var rights := ChessRules.legal_actions(free).filter(func(a:Dictionary)->bool:return a.get("kind","") in ["cannon","horse"])
		check(not rights.is_empty() == owner,"additional choices only with the signed right")
		for action: Dictionary in rights:
			var after := ChessRules.apply_action(free,action).state as BoardState
			check(after.black_box == 0 and after.black_ticket == 1 and after.white_ticket == 1,"independent one-time box")
	check(RoyalAudience._for_play(func() -> Dictionary: return {}).is_empty(),"failed read has no layout")
	check(all.size() == 10,"five signed outcomes with and without a box")
	var report := {"checks":checks,"failures":failures,"outcomes":all}
	DirAccess.make_dir_recursive_absolute("res://tests/output")
	var f := FileAccess.open("res://tests/output/v05_north.json",FileAccess.WRITE)
	f.store_string(JSON.stringify(report,"  "))
	f.close()
	print(JSON.stringify({"checks":checks,"failures":failures}))
	quit(int(not failures.is_empty()))

func settle(profile: Dictionary,fixture: String,log: Array,claim: bool) -> Dictionary:
	var start := Files.state(fixture,profile.relic)
	var begin := LostFoundCampaign.begin_match(profile,fixture,start,fixture,{"chapter":"lost_found","fixture":fixture})
	if not begin.accepted:
		check(false,"no opening: "+fixture)
		return {}
	var state := run_line(start,log)
	if state == null: return {}
	var update := LostFoundCampaign.update_position(begin.profile,state,log)
	if not update.accepted: return {}
	var result := LostFoundCampaign.settle_match(update.profile,state,log,claim)
	check(result.accepted,"legal terminal result "+fixture+" "+str(log))
	return result.profile if result.accepted else {}
