extends SceneTree
const Help = preload("res://scripts/core/seat_advice.gd")
const R = preload("res://scripts/core/rules.gd")
var checks := 0
var failures := []
var evidence := []

func demand(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr(label)
	return ok

func inspect(s: BoardState, node: int, source: int = -1, target: int = -1) -> Dictionary:
	var key := JSON.stringify(s.to_dict())
	var intent := {"node":node,"mode":"guided","seed":1472}
	var info := Help.analyze(s,intent,source,target)
	if not demand(not info.is_empty(),"report "+str(node)): return {}
	demand(key == JSON.stringify(s.to_dict()),"request cannot spend a move or action")
	for i in range(1,4):
		demand(not Help.describe(info,i).is_empty(),"readable tier "+str(i))
	for plan in info.plans:
		var result := R.apply_action(s,plan.action)
		demand(result.ok and result.action.to == plan.to and result.action.get("from",-1)==plan.from,"plan actions are legal")
		if result.ok and R.evaluate_outcome(result.state)=="":
			demand(R.immediate_mate(result.state).is_empty(),"no recommendation into immediate mate")
	if info.action.is_empty(): return info
	var first := R.apply_action(s,info.action)
	if not demand(first.ok,"legal suggestion"): return info
	demand(info.proved == (R.evaluate_outcome(first.state) in ["white_win","black_win"]),"only claim mate when the move ends play")
	if not info.reply.is_empty():
		var reply := R.apply_action(first.state,info.reply)
		demand(reply.ok and R.uci(SeatOpponent.choose(first.state,intent))==R.uci(reply.action),"reply comes from the actual opponent")
	elif info.after=="":
		demand(SeatOpponent.claim(first.state,intent),"a live position has a reply or claim")
	demand(key == JSON.stringify(s.to_dict()),"description and arrows cannot edit advanced rights")
	evidence.append({"node":node,"position":R.position_key(s),"danger":info.danger,"suggestion":R.uci(info.action),"answer":R.uci(info.reply),
		"tiers":[Help.describe(info,1),Help.describe(info,2),Help.describe(info,3)]})
	return info

func positions() -> void:
	var kitchen := SeatPositions.start(6,{},"audience",EncounterRevision.KITCHEN)
	var suggestions := inspect(kitchen,6)
	demand(suggestions.plans.size()==2 and suggestions.plans[0].kind != suggestions.plans[1].kind,"block or move the king")
	var step := inspect(kitchen,6,R.square("e5"),R.square("d5"))
	demand(step.danger.kind=="unsafe" and step.danger.path == [39,38,37,36,35],"king cannot step down the open line")
	var escaped := SeatLedger._replay(kitchen,["B@g5","B@d4"])
	demand(inspect(escaped,6,41,27).danger.kind=="blocked","permanent bun is a real obstacle")
	var pin := SeatRules.setup(R.from_fen("4k3/8/P3r3/8/8/8/8/4R2K b - - 0 1"),13)
	var pinned := inspect(pin,13,R.square("e6"),R.square("a6"))
	demand(pinned.danger.kind=="expose" and pinned.danger.from==4 and pinned.danger.to==60,"taking material exposes king")
	for fold in ["city","river"]:
		var fen := "8/8/6k1/8/8/R7/8/7K b - - 0 1" if fold=="river" else "8/8/8/6k1/R7/8/8/7K b - - 0 1"
		var s := SeatRules.setup(R.from_fen(fen),7,{"fold":fold})
		var issue: Dictionary = inspect(s,7).danger
		demand(issue.kind=="check" and issue.fold and issue.path==R.attack_path(s,issue.from,issue.to),"fold follows actual rays "+fold)
	var signed := SeatLedger._replay(SeatPositions.start(11),["e4e1!e1d1!d1e1"])
	var note := inspect(signed,11)
	demand(note.promise=="d1e1" and note.action.is_empty(),"no false rescue when binding action walks into mate")
	var opening := SeatRules.setup(R.from_fen(R.START_FEN),11)
	var agreement := inspect(SeatLedger._replay(opening,["e2e4!e7e5!g1f3"]),11)
	demand(agreement.promise=="e7e5" and R.uci(agreement.action)==agreement.promise,"honour binding action")
	var sheet := SeatRules.setup(R.from_fen(SeatPositions.INK),14,{"black":["bun"],"white":[]})
	var copy := SeatLedger._replay(sheet,["+bun@e5"])
	var defense := inspect(copy,14)
	demand(defense.carbon=="bun" and defense.action.get("copy")==true and defense.action.to in [35,37],"legitimate copy counter to check")
	var wrong := SeatRules.setup(R.from_fen("7k/1np5/8/8/8/8/4Q3/K6R b - - 0 1"),14,{"black":["bun","archive"],"white":["bun","archive"]})
	var slip := SeatLedger._replay(wrong,["+bun@h4","e2e5"])
	demand(SeatOpponent._material(slip,-1)<0 and R.in_check(slip,-1),"a card spent at a material disadvantage")
	var rescue := inspect(slip,14)
	demand(not rescue.proved and rescue.danger.kind=="check" and not rescue.action.is_empty(),"escape without a false win claim")
	var courtesy := SeatPositions.start(20)
	demand(Help.analyze(courtesy,{"node":20}).is_empty() and Help.analyze(courtesy).is_empty(),"no final solution disclosed")
	demand(Help.analyze(kitchen,{"node":6},-1,-1,func():return true).is_empty(),"cancelled job returns nothing")

func repetition() -> void:
	var s := SeatPositions.start(19)
	demand(not Help.offer(s),"quiet before repetition")
	s = SeatLedger._replay(s,["e7d5","e2d4","d5f4","d4e2","f4d5","e2d4"])
	var frozen := JSON.stringify(s.to_dict())
	demand(Help.offer(s) and not R.can_claim_draw(s),"second occurrence offers help without inventing draw")
	# Declining leaves the next move entirely to the player.
	demand(JSON.stringify(s.to_dict())==frozen,"no move or ledger change on decline")
	s = SeatLedger._replay(s,["d5f4","d4e2"])
	demand(inspect(s,19).claim and R.can_claim_draw(s),"actual third occurrence by declared move")
	var claim := R.draw_claim(s)
	demand(not claim.current and R.uci(claim.move)=="f4d5","precise intended move")
	var quiet := SeatPositions.start(19)
	quiet.halfmove = 18
	demand(Help.offer(quiet),"slow progress offers help")
	var dead := R.from_fen("k7/8/8/8/8/8/8/7K b - - 0 1")
	demand(inspect(dead,19).action.is_empty(),"dead positions have no move hint")

func _initialize() -> void:
	positions()
	repetition()
	DirAccess.make_dir_recursive_absolute("res://tests/output")
	var f := FileAccess.open("res://tests/output/stagecraft_advice.json",FileAccess.WRITE)
	f.store_string(JSON.stringify({"checks":checks,"failures":failures,"cases":evidence},"  "))
	print(JSON.stringify({"checks":checks,"failures":failures,"cases":evidence.size()}))
	quit(0 if failures.is_empty() else 1)
