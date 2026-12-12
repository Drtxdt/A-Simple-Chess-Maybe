extends SceneTree
## Compare fully authored options on the same rules and opponent. Inputs are
## player actions only. No response is injected into the move stream.
const Help = preload("res://scripts/core/seat_advice.gd")
const R = preload("res://scripts/core/rules.gd")
const INTENT := {"node":6,"mode":"guided","seed":1472}
const A := "K3k3/8/2n5/2q5/5n2/8/8/4R3 b - - 0 1"
const B := "4r3/8/1q6/4k2R/2n5/8/8/4K3 b - - 0 1"
var checks := 0
var failures := []
var rows := []
var candidates := []

func demand(ok: bool, note: String) -> bool:
	checks += 1
	if not ok:
		failures.append(note)
		printerr(note)
	return ok

func inspect(board: BoardState, tag: String) -> void:
	if not demand(board != null and SaveStore.valid_board(board.to_dict()),"legal opening "+tag): return
	var actions := R.legal_actions(board)
	var exits := {}
	for action in actions:
		var step := R.apply_action(board,action)
		if not demand(step.ok,"generated opening "+R.uci(action)): continue
		var result := R.evaluate_outcome(step.state)
		if result != "": exits[R.uci(action)] = result
	candidates.append({"tag":tag,"fen":R.to_fen(board),"actions":actions.size(),"terminal":exits})
	if tag == "C": demand(exits.is_empty(),"kitchen has a real response to each first move")

func walk(start: BoardState, label: String, input: String, advise: bool = false) -> Array:
	var s := start.copy()
	var moves := []
	var hints := []
	var route := input.split(" ",false)
	var pieces := []
	while R.evaluate_outcome(s) == "" and moves.size()<32:
		var action: Dictionary
		if s.turn==1:
			action = SeatOpponent.choose(s,INTENT)
		elif not route.is_empty():
			action = R.find_action(s,route[0])
			route.remove_at(0)
		elif advise:
			var report := Help.analyze(s,INTENT)
			action = report.action
			hints.append({"ply":moves.size()+1,"text":Help.describe(report,3)})
		else: break
		var result := R.apply_action(s,action)
		if not demand(result.ok,"legal "+label+" "+str(moves)): break
		if action.kind=="bun":
			var target := int(action.to)
			demand(not SeatRules.blocked(s,target) and SeatRules.obstacle(result.state,target)=="bun","new obstacle on the actual square")
			pieces.append({"ply":moves.size()+1,"side":s.turn,"square":R.coord(target),
				"before":R.position_key(s),"after":R.position_key(result.state),"in_check_before":R.in_check(s,s.turn)})
		moves.append(R.uci(result.action))
		s = result.state
	var outcome := R.evaluate_outcome(s)
	demand(outcome=="black_win" and route.is_empty(),"terminal replay "+label+" "+str(moves))
	var checked := SeatLedger._replay(start,moves)
	demand(checked!=null and SaveStore.same_state(checked,s),"independent final "+label)
	rows.append({"label":label,"fen":R.to_fen(start),"requested":input,"moves":moves,"outcome":outcome,"hints":hints,"buns":pieces})
	return moves

func _initialize() -> void:
	var a := SeatRules.setup(R.from_fen(A),6)
	var b := SeatRules.setup(R.from_fen(B),6)
	var current := SeatPositions.start(6,{},"audience",EncounterRevision.KITCHEN)
	var legacy := SeatPositions.start(6)
	inspect(legacy,"v06")
	inspect(a,"A")
	inspect(b,"B")
	inspect(current,"C")
	walk(legacy,"v06","B@e5 c4b6")
	walk(a,"A","B@e5 c5d5 c6d8 d5b7")
	walk(b,"B","e5d6 b6e3 e8f8 f8g8 e3e2 e2h5")
	var first := walk(current,"C:shield","B@g5 e5f4 b6b4 e8e3 e3e2 e2d2")
	var second := walk(current,"C:uncover","e5d6 b6e3 d6d5 e8c8 e3b6 c8a8")
	walk(current,"C:missed-line","e5e6",true)
	var g5 := SeatLedger._replay(current,first.slice(0,1))
	var d4 := SeatLedger._replay(current,first.slice(0,2))
	demand(R.in_check(current,-1) and not R.in_check(g5,-1),"g5 obstructs h5 rook")
	demand(first[1]=="B@d4" and R.attacks_from(g5,41,20) and not R.attacks_from(d4,41,20),"d4 severs queen b6 to e3")
	var discover := SeatLedger._replay(current,second.slice(0,1))
	var interpose := SeatLedger._replay(current,second.slice(0,2))
	demand(second[1]=="B@e5" and R.in_check(discover,1) and not R.in_check(interpose,1),"uncovered e8 rook meets food")
	demand(not SaveStore.same_state(current,legacy) and SeatPositions.verify_origin(6,current,{},"audience",EncounterRevision.KITCHEN),"versioned kitchen")
	demand(not SeatPositions.verify_origin(6,current,{},"audience") and SeatPositions.verify_origin(6,legacy,{},"audience"),"old testimony unchanged")
	DirAccess.make_dir_recursive_absolute("res://tests/output")
	var f := FileAccess.open("res://tests/output/stagecraft_kitchen.json",FileAccess.WRITE)
	f.store_string(JSON.stringify({"checks":checks,"failures":failures,"engine":Engine.get_version_info().string,"intent":INTENT,"candidates":candidates,"traces":rows},"  "))
	print(JSON.stringify({"checks":checks,"failures":failures,"lines":rows.size()}))
	quit(0 if failures.is_empty() else 1)
