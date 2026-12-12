extends SceneTree
## Production-engine probes for the King, the steamer and the folded board.
var checks := 0
var failures := []

func expect(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr(label)

func setup(fen: String, id: int, options: Dictionary = {}) -> BoardState:
	var result := SeatRules.setup(ChessRules.from_fen(fen),id,options)
	expect(result != null,"valid start " + fen)
	return result

func names(s: BoardState) -> Array:
	return ChessRules.legal_actions(s).map(ChessRules.uci)

func play(s: BoardState, code: String) -> BoardState:
	var snap := JSON.stringify(s.to_dict())
	var move := ChessRules.find_action(s,code)
	var applied := ChessRules.apply_action(s,move)
	expect(applied.ok and ChessRules.uci(applied.action)==code,"play " + code)
	if not applied.ok: return s
	expect(snap==JSON.stringify(s.to_dict()),"read-only source " + code)
	var out: BoardState = applied.state
	var saved := BoardState.from_dict(JSON.parse_string(JSON.stringify(out.to_dict())))
	expect(saved!=null and ChessRules.position_key(saved)==ChessRules.position_key(out) and names(saved)==names(out),"reopen " + code)
	expect(not ChessRules.in_check(out,s.turn),"king safety " + code)
	return out

func kitchen() -> void:
	var start := setup("4k3/8/8/2c3K1/8/8/8/4R3 b - - 0 1",6)
	var choices := names(start).filter(func(n: String)->bool:return n.begins_with("B@"))
	expect(choices==["B@e2","B@e3","B@e4","B@e5","B@e6","B@e7"],"six bun interpositions")
	var double := play(start,"B@e5")
	expect(ChessRules.in_check(double,1) and SeatRules.left(double,-1)==0 and SeatRules.left(double,1)==1,"single screen")
	expect(ChessRules.attack_path(double,34,38)==[34,35,36,37,38],"screen on path")
	expect(ChessRules.attacks_from(double,34,37) and not ChessRules.attacks_from(double,34,35),"empty cell controlled after screen")
	expect("e1e5" not in names(double) and "e1e6" not in names(double),"bun cannot be captured or crossed")
	var blocked := play(double,"B@d5")
	expect(ChessRules.attack_path(blocked,34,38).is_empty() and not ChessRules.in_check(blocked,1),"double screen")
	expect(names(blocked).all(func(s: String)->bool:return not s.begins_with("B@")),"no refill")
	for target: int in [-1,4,63,34,38,16]:
		expect(not ChessRules.apply_action(start,{"kind":"bun","to":target}).ok,"reject invalid bun " + str(target))
	var empty := setup("7k/8/8/8/8/8/P7/K7 b - a3 12 37",6)
	var plug := play(empty,"B@a3")
	expect(plug.en_passant == -1 and plug.fullmove == 38 and plug.halfmove == 0 and plug.turn == 1,"action clocks")
	expect("a2a3" not in names(plug) and "a2a4" not in names(plug),"pawn stops")
	var leg := play(setup("7k/8/8/8/3H4/8/8/K7 b - - 0 1",6),"B@e4")
	expect("d4f5" not in names(leg) and ChessRules.attack_path(leg,27,37).is_empty(),"bun blocks horse")
	expect("d4e6" in names(leg) and ChessRules.attack_path(leg,27,44)==[27,35,44],"other leg")
	var other := leg.copy()
	other.seat.obstacles.clear()
	expect(ChessRules.position_key(leg)!=ChessRules.position_key(other) and SeatRules.blocked(leg,28),"detached rights and keys")
	var damaged := leg.to_dict()
	damaged.seat.obstacles["27"] = "bun"
	expect(BoardState.from_dict(damaged)==null,"no terrain on a man")
	var kings := setup("7k/8/8/8/8/8/8/K7 b - - 0 1",6)
	expect(ChessRules.evaluate_outcome(kings)=="dead_position","bread cannot mate bare kings")
	var one := setup("7k/8/8/8/8/8/8/K1B5 b - - 0 1",6)
	expect(not ChessRules.insufficient_material(one),"obstruction may make a bishop decisive")
	var boxes := setup("7k/8/8/8/8/8/8/K3R3 b - - 0 1",6)
	expect(not ChessRules.apply_action(boxes,{"kind":"bun","from":3,"to":26}).ok,"no fictitious source")
	expect(not ChessRules.action_shape_valid({"kind":"stone","to":0.5}),"no fractional square")

func fold() -> void:
	for variant: String in ["river","city"]:
		var row := 2 if variant=="river" else 3
		var y2 := 7-row
		var s := setup("4k3/8/8/8/8/8/8/4K3 b Qk - 0 1",7,{"fold":variant})
		expect(s.castling==0,"no castle")
		var origin := row*8
		var target := y2*8+7
		s.cells[origin] = -ChessRules.ROOK
		var expected := [origin,origin+1,origin+2,origin+3,target-3,target-2,target-1,target]
		expect(ChessRules.attack_path(s,origin,target)==expected,variant+" outbound path")
		expect(ChessRules.attack_path(s,origin,origin+7).is_empty(),variant+" straight line disconnected")
		var step := ChessRules.coord(origin)+ChessRules.coord(target)
		expect(step in names(s),variant+" step")
		var back := play(s,step)
		expected.reverse()
		expect(ChessRules.attack_path(back,target,origin)==expected,variant+" inbound path")
		s.cells[target-2] = ChessRules.PAWN
		expect(not ChessRules.attacks_from(s,origin,target) and step not in names(s),variant+" folded stop")
		s.cells[origin] = -ChessRules.CANNON
		expect(ChessRules.attacks_from(s,origin,target) and step not in names(s),variant+" cannon attacks but cannot slide past screen")
		s.cells[target] = ChessRules.ROOK
		expect(step in names(s),variant+" folded capture")
		s.cells[origin+3] = -ChessRules.PAWN
		expect(not ChessRules.attacks_from(s,origin,target),variant+" second screen")
	var s := setup("4k3/8/8/8/3q4/8/8/7K b - - 0 1",7,{"fold":"city"})
	expect(names(s).count("d4e5")==1,"single queen action for intersecting paths")
	s = setup("4k3/8/8/8/8/1q6/8/K7 b - - 0 1",7)
	s.cells[18] = -1
	expect(ChessRules.attack_path(s,17,44)==[17,26,35,44],"queen diagonal remains despite blocked horizontal")
	s = setup("4k3/8/8/7K/8/r7/8/8 w - - 0 1",7)
	expect("h5h6" not in names(s),"no hidden horizontal check")
	var normal := setup("4k3/8/8/8/8/2bp4/8/K7 b - - 0 1",7)
	expect("d3d2" in names(normal) and "c3e5" in names(normal),"pawn and bishop unchanged")

func stones() -> void:
	var start := setup("7k/8/8/8/8/8/8/K2R4 b - - 0 1",8)
	expect(names(start).count("S@b3")==1 and "S@a3" not in names(start),"restricted landing zone")
	var first := play(start,"S@b3")
	expect("S@b3" not in names(first),"cannot cover stone")
	var s := play(play(play(first,"S@f4"),"S@c3"),"S@g5")
	expect(SeatRules.left(s,1)==0 and SeatRules.left(s,-1)==0 and s.seat.obstacles.size()==4,"only two per side")
	# b2 is boxed by a2, b1 and c2. A stone at b3 takes b2 and
	# survives even if all its other neighbors are occupied.
	s = setup("7k/8/8/8/1p6/p1p5/p1p4K/1r6 w - - 0 1",8,{"zone":[9,17]})
	var prisoner := play(s,"S@b2")
	var take := play(prisoner,"S@b3")
	expect(not SeatRules.blocked(take,9) and SeatRules.obstacle(take,17)=="black","take enemy before testing own group")
	expect(take.cells==s.cells,"ordinary pieces immune to capture")
	# Ordinary movement can close the last liberty.
	s = setup("7k/8/8/8/8/r7/p1p4K/1r6 w - - 0 1",8,{"zone":[9,17]})
	take = play(play(s,"S@b2"),"a3b3")
	expect(not SeatRules.blocked(take,9),"ordinary move captures group")
	s = setup("7k/8/8/8/1p6/1p6/p1p4K/1r6 w - - 0 1",8,{"zone":[9]})
	var suicide := play(s,"S@b2")
	expect(not SeatRules.blocked(suicide,9) and SeatRules.left(suicide,1)==1,"own breathless stone removed, no refill")

func foundry() -> void:
	var s := setup("7k/8/8/8/8/2B5/8/R3K3 w Q - 15 31",9)
	expect("M@a4" in names(s),"eligible mold")
	var cast := play(s,"M@a4")
	expect(SeatRules.left(cast,1)==0 and cast.seat.obstacles.size()==5 and cast.cells.count(0)==62,"five walls and two kings")
	expect(cast.castling==0 and ChessRules.evaluate_outcome(cast)=="dead_position","melt loses rook right and can draw")
	for fen: String in ["7k/8/8/8/8/2B5/8/4K3 w - - 0 1","7k/8/8/8/2K5/2B5/8/R7 w - - 0 1","7k/8/8/8/2n5/2B5/8/R3K3 w - - 0 1"]:
		expect("M@a4" not in names(setup(fen,9)),"invalid mold " + fen)
	s = setup("3r3k/8/8/8/8/2B5/8/R2K4 w - - 0 1",9)
	expect("M@a4" in names(s),"melt can block check")
	s = setup("4r2k/8/8/8/8/2B5/8/R3K3 w - - 0 1",9)
	expect("M@a4" not in names(s),"three openings transmit check")

func _initialize() -> void:
	kitchen()
	fold()
	stones()
	foundry()
	print(JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)
