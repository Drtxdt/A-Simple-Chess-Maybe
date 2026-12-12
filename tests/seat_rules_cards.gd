extends SceneTree
## The printer, contractual turns, trackable pawns and the two kinds of castle.
var checks := 0
var failures := []
var pairs := 0
const PAPER := "4k3/8/8/2c3K1/8/8/8/4R3 b - - 0 1"
const SIMPLE := "4k3/8/8/8/8/8/8/4K3 b - - 0 1"

func expect(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr(label)

func table(fen: String, options: Dictionary, id: int = 14) -> BoardState:
	var s := SeatRules.setup(ChessRules.from_fen(fen),id,options)
	expect(s != null,"valid table " + fen)
	return s

func names(s: BoardState) -> Array:
	return ChessRules.legal_actions(s).map(ChessRules.uci)

func play(s: BoardState, code: String) -> BoardState:
	var snap := JSON.stringify(s.to_dict())
	var move := ChessRules.find_action(s,code)
	var p := ChessRules.apply_action(s,move)
	expect(p.ok and ChessRules.uci(p.action)==code,"apply " + code)
	if not p.ok: return s
	expect(snap==JSON.stringify(s.to_dict()),"no source mutation " + code)
	var out: BoardState = p.state
	var saved := BoardState.from_dict(JSON.parse_string(JSON.stringify(out.to_dict())))
	expect(saved!=null and ChessRules.position_key(saved)==ChessRules.position_key(out) and names(saved)==names(out),"reopen " + code)
	expect(not ChessRules.in_check(out,s.turn),"safe " + code)
	return out

func press() -> void:
	var start := table(PAPER,{"black":["bun","archive"],"white":["bun","archive"]})
	var moves := names(start)
	var shields := moves.filter(func(n: String)->bool:return n.begins_with("+bun@"))
	expect(shields==["+bun@e2","+bun@e3","+bun@e4","+bun@e5","+bun@e6","+bun@e7"],"only six seals block the rook")
	for shield: String in shields:
		var reply := play(start,shield)
		var checking := shield == "+bun@e5"
		expect(ChessRules.in_check(reply,1)==checking,"countercheck " + shield)
		expect(reply.seat.carbon=="bun" and SeatRules.hand(reply,-1)==["archive"],"one black right spent")
		var copies := names(reply).filter(func(n: String)->bool:return n.begins_with("-bun@"))
		expect(copies.size()==(2 if checking else 42),"safe reply count " + shield)
		if checking:
			expect(copies==["-bun@d5","-bun@f5"],"double screen d5/f5")
			expect("g5h6" in names(reply) and not ChessRules.evaluate_outcome(reply),"king can also leave")
		else:
			for forbidden: String in ["-bun@d5","-bun@e5","-bun@f5"]:
				expect(forbidden not in copies,"avoid enabling cannon " + forbidden)
		for code: String in copies:
			var a := ChessRules.find_action(reply,code)
			var result := ChessRules.apply_action(reply,a)
			expect(result.ok and not ChessRules.in_check(result.state,1),"copy safe " + code)
			if not result.ok: continue
			var next: BoardState = result.state
			expect(next.seat.carbon=="" and SeatRules.hand(next,1)==["bun","archive"] and not names(next).any(func(n: String)->bool:return n.begins_with("-")),"copies never copy")
			pairs += 1
	expect(pairs==212,"212 actual pairs")
	var reply := play(start,"+bun@e5")
	var same := play(reply,"+bun@d5")
	var consumed := play(reply,"-bun@d5")
	expect(same.cells==consumed.cells and same.seat.obstacles==consumed.seat.obstacles and ChessRules.position_key(same)!=ChessRules.position_key(consumed),"original instead of carbon produces distinct rights")
	expect(SeatRules.hand(same,1)==["archive"] and same.seat.carbon=="bun","new original eclipses old copy")
	var discard := play(reply,"g5h6")
	expect(discard.seat.carbon=="" and SeatRules.hand(discard,1)==["bun","archive"],"ordinary move expires copy")
	var malformed := ChessRules.find_action(reply,"-bun@f5")
	malformed.copy = 1
	expect(not ChessRules.apply_action(reply,malformed).ok,"non boolean carbon rejected")
	malformed.copy = true
	malformed["from"] = 2
	expect(not ChessRules.apply_action(reply,malformed).ok,"fake origin rejected")
	expect(SeatRules.setup(ChessRules.from_fen(SIMPLE),14,{"white":["home","home"]})==null,"no duplicate original")
	var changed := reply.to_dict()
	changed.seat.carbon = "extra"
	expect(BoardState.from_dict(changed)==null,"forged carbon")
	changed = reply.to_dict()
	changed.seat.obstacles["36"] = "wall"
	expect(BoardState.from_dict(changed)==null,"unlicensed wall")

func ordinary_cards() -> void:
	var s := table("4k3/2np4/8/8/8/8/2BP4/4K3 b - - 11 2",{"black":["swap","archive"]})
	var swap := play(s,"+swap@d7c7")
	expect(swap.cells[50]==-1 and swap.cells[51]==-2 and SeatRules.origin(swap,50)==51,"swap black")
	var back := play(swap,"-swap@d2c2")
	expect(back.cells[10]==1 and back.cells[11]==3 and SeatRules.origin(back,10)==11,"swap white")
	expect("c7c5" not in names(back) and "c7c6" in names(back),"moved pawn cannot double")
	var edge := table("3nk3/3p4/8/8/8/8/8/4K3 b - - 0 1",{"black":["swap"]})
	expect("+swap@d7d8" not in names(edge),"pawn swap cannot reach last rank")
	s = table("4k3/8/2r5/8/8/2N5/8/4K3 b - - 0 1",{"black":["archive"]})
	back = play(play(s,"+archive@c6c7"),"-archive@c3c2")
	expect(back.cells[50]==-4 and back.cells[10]==2,"archive directed to each home rank")
	var pinned := table("4k3/8/8/8/8/8/3n4/2B4K b - - 0 1",{"black":["archive"]})
	expect("+archive@d2d3" in names(pinned),"unrelated line")
	pinned = table("4k3/3n4/2B5/8/8/8/8/7K b - - 0 1",{"black":["archive"]})
	expect("+archive@d7d8" not in names(pinned),"cannot use archive through check")
	s = table("k7/8/8/8/8/8/8/7K b - - 0 1",{"black":["home"]})
	expect(names(s).all(func(n: String)->bool:return not n.begins_with("+")),"no home source, no pass")
	expect(ChessRules.evaluate_outcome(s)=="dead_position","no false play on bare board")

func traceable() -> void:
	var s := table("7k/8/8/8/3p4/8/4P3/7K w - - 0 1",{"white":["claim"],"origins":{"27":51},"pool":[48]})
	var ep := play(play(s,"e2e4"),"d4e3")
	expect(ep.seat.pool==[12,48] and SeatRules.origin(ep,20)==51,"capture pool handles en passant")
	var returned := play(play(ep,"+claim@e2"),"-claim@a7")
	expect(SeatRules.origin(returned,12)==12 and SeatRules.origin(returned,48)==48 and returned.seat.pool.is_empty(),"both restored to original squares")
	expect("a7a5" not in ChessRules.legal_actions(returned,-1).map(ChessRules.uci) and "a7a6" in ChessRules.legal_actions(returned,-1).map(ChessRules.uci),"returned pawn has no double step")
	s = table("k7/2b5/K7/8/8/8/8/1r6 b - - 0 1",{"black":["claim"],"pool":[49]})
	expect("+claim@b7" not in names(s),"claim cannot mate immediately")
	var no_ticket := ChessRules.from_fen(SIMPLE)
	no_ticket.white_ticket = 1
	expect(SeatRules.setup(no_ticket,14,{"white":["claim"]})==null,"ticket and claim incompatible")
	s = table(SIMPLE,{"black":["claim"],"pool":[49]})
	expect(not ChessRules.insufficient_material(s),"captured pawn can return")
	s = table("7k/8/8/3n4/8/3N4/8/K7 b - - 0 1",{"black":["home"],"origins":{"35":51,"19":11}})
	returned = play(play(s,"+home@d5"),"-home@d3")
	expect(returned.cells[35]==-1 and returned.cells[19]==1 and returned.seat.origins==s.seat.origins,"registered promoted pieces can go home")
	s = table("7k/8/8/3n4/8/3N4/8/K7 b - - 0 1",{"black":["home"]})
	expect("+home@d5" not in names(s),"real knight not demotable")
	s = table("7k/8/8/8/8/8/1p6/7K b - - 0 1",{"black":["home"],"origins":{"9":49}})
	var promoted := play(s,"b2b1n")
	expect(SeatRules.origin(promoted,1)==49,"promotion preserves identity")
	var waited := play(promoted,"h1h2")
	expect("+home@b1" not in names(waited),"no pawn on edge rank")
	var after := play(play(waited,"b1c3"),"h2h3")
	expect("+home@c3" in names(after),"history survives knight move")
	var pawn := play(after,"+home@c3")
	expect(pawn.cells[18]==-1 and SeatRules.origin(pawn,18)==49,"real promotion demotes")
	var invalid := pawn.to_dict()
	invalid.seat.pool = [49]
	expect(BoardState.from_dict(invalid)==null,"same person cannot be alive and in pool")

func removal() -> void:
	var s := table("4k3/8/8/8/8/8/8/K3R3 b - - 0 1",{"black":["remove"],"obstacles":{"30":"bun","28":"bun","26":"white","20":"black"},"movable":[26]})
	expect("+remove@c4" in names(s) and "+remove@e3" not in names(s),"only stamped stones movable")
	var other := play(play(s,"+remove@g4"),"-remove@c4")
	expect(SeatRules.obstacle(other,30)=="" and SeatRules.obstacle(other,26)=="" and other.seat.movable.is_empty(),"removal and carbon")
	s = table("4k3/8/8/8/8/8/8/K3R3 b - - 0 1",{"black":["remove"],"obstacles":{"28":"bun"}})
	expect("+remove@e4" not in names(s),"cannot expose king by removal")
	var illegal := ChessRules.from_fen(SIMPLE)
	expect(SeatRules.setup(illegal,14,{"white":["remove"],"movable":[14]})==null,"cannot invent removable stone")

func contracts() -> void:
	var s := table(ChessRules.START_FEN,{},11)
	var e4 := ChessRules.find_action(s,"e2e4")
	expect(SeatRules.can_offer(s,e4),"first ordinary move can offer")
	var promise := SeatRules.seal(s,e4,"e7e5","g1f3")
	expect(ChessRules.uci(promise)=="e2e4!e7e5!g1f3","both sealed choices in one record")
	var sealed := play(s,"e2e4!e7e5!g1f3")
	expect(names(sealed)==["e7e5"] and SeatRules.promised(sealed,1)=="g1f3","must honour first")
	expect(not ChessRules.apply_action(sealed,{"from":51,"to":35}).ok,"cannot bypass seal by coordinates")
	expect(not SeatRules.can_offer(sealed,ChessRules.find_action(sealed,"e7e5")),"cannot nest")
	var fulfilled := play(sealed,"e7e5")
	expect(names(fulfilled)==["g1f3"] and not SeatRules.broken(fulfilled),"must honour second")
	var expired := play(fulfilled,"g1f3")
	expect(expired.seat.promises.is_empty() and SeatRules.left(expired,-1)==1 and SeatRules.left(expired,1)==0,"offerer spent right")
	expired = play(expired,"b8c6!g8f6!b1c3")
	expect(SeatRules.left(expired,-1)==0 and names(expired)==["b1c3"],"second offer symmetric")
	var torn := play(play(s,"e2e4!e7e5!e4e5"),"e7e5")
	expect(SeatRules.broken(torn) and names(torn).size()>1 and "e4e5" not in names(torn),"changed destination releases promise")
	expect(play(torn,"g1f3").seat.promises.is_empty(),"replacement action removes torn seal")
	expect(ChessRules.find_action(s,"e2e4!e7e2!g1f3").is_empty(),"invented opponent promise")
	expect(ChessRules.find_action(s,"e2e4!e7e5!e2e4").is_empty(),"promise chosen before move")
	var changed := s.to_dict()
	changed.seat.promises = {"white":"e2e4"}
	expect(BoardState.from_dict(changed)==null,"promise without proposer")
	var original := ChessRules.from_fen(ChessRules.START_FEN)
	expect(not ChessRules.apply_action(original,promise).ok,"no seal on ordinary board")

func guard() -> void:
	var fen := "r3k2r/7b/5K2/8/8/4q3/8/4R3 b kq - 0 1"
	var start := table(fen,{},16)
	var alone := play(start,"h8f8")
	expect(names(alone)==["f6g7"],"one open gate")
	var joined := play(start,"e8g8")
	expect(ChessRules.attackers(joined,54,-1)==[62] and ChessRules.evaluate_outcome(joined)=="black_win","king closes g7")
	var paper := play(table(fen,{"white":["bun"]},16),"e8g8")
	expect(names(paper)==["+bun@f7"] and ChessRules.evaluate_outcome(paper)=="","paper can block after escape squares exhausted")
	var answered := play(paper,"+bun@f7")
	expect(not ChessRules.in_check(answered,1),"block f7")

func _initialize() -> void:
	press()
	ordinary_cards()
	traceable()
	removal()
	contracts()
	guard()
	print(JSON.stringify({"checks":checks,"failures":failures,"pairs":pairs}))
	quit(0 if failures.is_empty() else 1)
