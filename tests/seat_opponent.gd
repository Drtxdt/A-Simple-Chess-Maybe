extends SceneTree
## -- --qa --seat-case=res://tests/output/...json accepts an array of
## {fen, node, options, intent, player, moves, expected} for extra line probes.
## Only the player's moves are supplied, never the responses or the result.
var checks := 0
var failures := []
var traces := []
var peaks := {}

func expect(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr(label)

func play(s: BoardState, code: String) -> BoardState:
	var result := ChessRules.apply_action(s,ChessRules.find_action(s,code))
	expect(result.ok,"play " + code)
	return result.state if result.ok else s

func policy(state: BoardState, intent: Dictionary = {}) -> Dictionary:
	var snapshot := JSON.stringify(state.to_dict())
	var plan := JSON.stringify(intent)
	var begin := Time.get_ticks_usec()
	var action := SeatOpponent.choose(state,intent)
	var elapsed := Time.get_ticks_usec()-begin
	var node := str(intent.get("node",state.seat.get("id",0)))
	peaks[node] = maxi(elapsed,int(peaks.get(node,0)))
	expect(snapshot==JSON.stringify(state.to_dict()) and plan==JSON.stringify(intent),"immutable input")
	if ChessRules.evaluate_outcome(state)!="":
		expect(action.is_empty(),"endpoint does not move")
		return {}
	expect(ChessRules.apply_action(state,action).ok,"legal action " + node)
	var saved := BoardState.from_dict(JSON.parse_string(snapshot))
	expect(saved!=null and ChessRules.uci(SeatOpponent.choose(saved,JSON.parse_string(plan)))==ChessRules.uci(action),"deterministic after save " + node)
	return action

func both_colors() -> void:
	for fen: String in ["r3k3/1b6/3K4/8/8/4q3/8/8 b q - 6 49","8/8/4Q3/8/8/3k4/1B6/R3K3 w Q - 6 49"]:
		var state := ChessRules.from_fen(fen)
		var action := policy(state,{"node":18,"traits":{"kind:move":8},"seed":7412})
		var result := ChessRules.apply_action(state,action)
		expect(result.ok and ChessRules.evaluate_outcome(result.state)==("black_win" if state.turn<0 else "white_win"),"actual mate from either side")
		policy(result.state)
	var plain := ChessRules.from_fen("r3k3/1b6/3K4/8/8/4q3/8/8 b q - 6 49")
	var options := 0
	var threatened := 0
	for move: Dictionary in ChessRules.legal_actions(plain):
		var next := ChessRules.apply_unchecked(plain,move,true)
		if ChessRules.evaluate_outcome(next)!="": continue
		var available := ChessRules.legal_actions(next)
		var safe := []
		for reply: Dictionary in available:
			var after := ChessRules.apply_unchecked(next,reply,true)
			if ChessRules.evaluate_outcome(after)!="" or ChessRules.immediate_mate(after).is_empty(): safe.append(ChessRules.uci(reply))
		var chosen := policy(next,{"node":20,"mode":"free","seed":41})
		if safe.size()>0 and available.size()>safe.size():
			threatened += 1
			expect(ChessRules.uci(chosen) in safe,"avoid immediate mate after " + ChessRules.uci(move))
		options += 1
	expect(options>35 and threatened>0,"alternative roots include genuine traps")

func hands() -> void:
	var sample := ChessRules.from_fen("4k3/8/8/2c3K1/8/8/8/4R3 b - - 0 1")
	var state := SeatRules.setup(sample,14,{"white":["archive","bun"],"black":["bun","swap"]})
	expect(SeatOpponent.worst_copy(state).is_empty(),"originals not copies")
	policy(state,{"node":14,"seed":631})
	var after := play(state,"+bun@e5")
	var choice := policy(after,{"node":14,"mode":"guided"})
	expect(choice.get("copy",false) and choice.to in [35,37],"printer discovers the double screen")
	var preview := SeatOpponent.worst_copy(after)
	expect(preview.get("copy",false) and preview.to in [35,37],"counterplay preview")
	var annulled := play(after,"+bun@d5")
	expect(annulled.seat.carbon=="bun" and not SeatOpponent.worst_copy(annulled).is_empty(),"new original available")
	var old := play(after,"-bun@d5")
	expect(SeatOpponent.worst_copy(old).is_empty(),"a copied copy is impossible")
	var city := SeatRules.setup(ChessRules.from_fen("k1rrr3/8/8/8/8/8/P6P/3K4 w - - 0 1"),9)
	expect(ChessRules.uci(policy(city))=="M@a4","melt is only defence")
	var gate := SeatRules.setup(ChessRules.from_fen("r3k2r/7b/5K2/8/8/4q3/8/4R3 b kq - 0 1"),16,{"white":["bun"]})
	expect(ChessRules.uci(policy(play(gate,"e8g8")))=="+bun@f7","no false mate when paper remains")
	policy(SeatRules.setup(sample,6))
	for number: int in [7,8,10,12,13,15,17]:
		policy(SeatRules.setup(ChessRules.from_fen(ChessRules.START_FEN),number))

func oath() -> void:
	var state := SeatRules.setup(ChessRules.from_fen(ChessRules.START_FEN),11)
	var forced := play(state,"e2e4!d7d5!e4e5")
	expect(ChessRules.uci(policy(forced))=="d7d5","AI cannot break valid seal")
	var torn := play(play(state,"e2e4!e7e5!e4e5"),"e7e5")
	expect(ChessRules.uci(policy(torn))!="e4e5","AI chooses again only if invalid")

func habits() -> void:
	var base := ChessRules.from_fen(ChessRules.START_FEN.replace(" w "," b "))
	var state := SeatRules.setup(base,18)
	var style := {"node":18,"seed":7,"traits":{}}
	for code: String in ["b8a6","g8f6"]:
		style.traits = {}
		for i in range(3):
			SeatOpponent.remember(style.traits,state,ChessRules.find_action(state,code))
		expect(style.traits[code]==3 and style.traits["piece:2"]==3,"real move frequencies")
		expect(ChessRules.uci(policy(state,style))==code,"recognizable but legal preference " + code)
	var master := ChessRules.from_fen("r3k3/1b6/3K4/8/8/4q3/8/8 b q - 6 49")
	style.traits = {"a8d8":9000}
	expect(ChessRules.uci(policy(master,style))!="a8d8","habit cannot overrule mate")

func rota() -> void:
	var state := SeatRules.setup(ChessRules.from_fen(ChessRules.START_FEN),19,{"white":["swap"],"black":["swap"]})
	expect(not SeatOpponent.claim(state),"no unsigned draw")
	for code: String in ["b1c3","b8c6","c3b1"]:
		state = play(state,code)
	var loop := policy(state)
	expect(ChessRules.uci(loop)=="c6b8","return to a known position")
	state = play(state,"c6b8")
	expect(not SeatOpponent.claim(state),"two occurrences do not suffice")
	for code: String in ["b1c3","b8c6","c3b1"]:
		state = play(state,code)
	expect(SeatOpponent.claim(state) and ChessRules.draw_claim(state).get("current",true)==false,"real intended move can be signed")
	state = play(state,"c6b8")
	expect(SeatOpponent.claim(state) and ChessRules.draw_claim(state).get("current",false),"actual current threefold")
	for i in 2:
		for code: String in ["b1c3","b8c6","c3b1","c6b8"]:
			state = play(state,code)
	expect(ChessRules.evaluate_outcome(state)=="fivefold" and not SeatOpponent.claim(state),"fifth occurrence has priority")
	policy(state)

func probe(example: Dictionary) -> void:
	var settings: Dictionary = example.get("intent",{}).duplicate(true)
	settings.node = int(example.node)
	var side := int(example.get("player",-1))
	var path: Array = example.get("moves",[]).duplicate()
	var state := SeatRules.setup(ChessRules.from_fen(example.fen),settings.node,example.get("options",{}))
	if state==null:
		expect(false,"invalid probe " + str(example.node))
		return
	var transcript := []
	var ending := ChessRules.evaluate_outcome(state)
	while ending=="" and transcript.size()<512:
		var code := ""
		if state.turn==side:
			if path.is_empty(): break
			code = str(path.pop_front())
		else:
			if SeatOpponent.claim(state,settings):
				ending = "claimed_draw"
				break
			code = ChessRules.uci(SeatOpponent.choose(state,settings))
		if code=="claim" and ChessRules.can_claim_draw(state):
			ending = "claimed_draw"
			break
		var after := ChessRules.apply_action(state,ChessRules.find_action(state,code))
		expect(after.ok,"unavailable move in probe " + code)
		if not after.ok: break
		state = after.state
		transcript.append(code)
		ending = ChessRules.evaluate_outcome(state)
	if example.has("expected"): expect(example.expected==ending,"expected " + str(example.expected))
	expect(path.is_empty(),"all declared player actions consumed")
	traces.append({"node":settings.node,"moves":transcript,"outcome":ending,"fen":ChessRules.to_fen(state)})

func _initialize() -> void:
	both_colors()
	hands()
	oath()
	habits()
	rota()
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--seat-case=res://tests/output/"):
			var examples: Variant = JSON.parse_string(FileAccess.get_file_as_string(arg.trim_prefix("--seat-case=")))
			expect(examples is Array,"example list")
			if examples is Array:
				for entry: Dictionary in examples: probe(entry)
	print(JSON.stringify({"checks":checks,"failures":failures,"peak_us":peaks,"extra":traces}))
	quit(0 if failures.is_empty() else 1)
