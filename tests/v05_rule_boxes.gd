extends SceneTree
const Oracle = preload("res://tests/v05_rule_reference.gd")
var checks := 0
var failures := []
var records := []

func _expect(ok:bool, label:String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr(label)

func _state(fen:String, white:int=1, black:int=0) -> BoardState:
	var s := ChessRules.from_fen(fen)
	s.court = true
	s.white_box = white
	s.black_box = black
	s.repetition = {ChessRules.position_key(s):1}
	return s

func _names(s:BoardState) -> Array:
	var moves := ChessRules.legal_actions(s).map(ChessRules.uci)
	var reference := Oracle.legal(s).map(Oracle.notation)
	moves.sort()
	reference.sort()
	_expect(moves==reference,"all responses "+ChessRules.to_fen(s))
	return moves

func _play(s:BoardState, code:String) -> BoardState:
	var action := ChessRules.find_action(s,code)
	if action.is_empty():
		_expect(false,"missing "+code)
		return s
	var result := ChessRules.apply_action(s,action)
	_expect(result.ok and ChessRules.uci(result.action)==code,"apply "+code)
	if not result.ok: return s
	_expect(result.state.to_dict()==Oracle.apply(s,action,true).to_dict(),"reference transaction "+code)
	return result.state

func _mirror(s:BoardState, n:int) -> BoardState:
	var t := s.copy()
	for i in range(64):
		var x := i%8 if not (n&1) else 7-i%8
		var y := i/8 if not (n&2) else 7-i/8
		t.cells[x*8+y if n&4 else x+8*y] = s.cells[i]
	t.repetition = {ChessRules.position_key(t):1}
	return t

func _eligibility() -> void:
	var start := ChessRules.court_opening()
	_expect(start.court and start.white_box==1 and start.black_box==0 and start.white_relic+start.black_relic==0,"opening rights")
	_expect(_names(start).size()==56,"all opening choices")
	_expect(ChessRules.to_fen(start)==ChessRules.OPENING_FEN,"original FEN")
	_expect(start.repetition=={ChessRules.position_key(start):1},"no legacy initial key")
	var cannon := _play(start,"e4h7")
	_expect(_names(cannon)==["b7h7c","h5g4"],"one threatened ordinary defence")
	var ordinary := _play(cannon,"h5g4")
	_expect(ChessRules.uci(ChessRules.immediate_mate(ordinary))=="h7h3","ordinary defence loses at once")
	_expect(ChessRules.evaluate_outcome(_play(ordinary,"h7h3"))=="black_win","actual terminal despite unspent box")
	var spent := _play(cannon,"b7h7c")
	_expect(spent.court and spent.white_box==0 and spent.cells[55]==7 and spent.halfmove==0 and spent.turn==-1,"permanent court identity and spent box")
	_expect(spent.white_relic==0 and spent.black_relic==0 and spent.black_box==0,"no implicit loan")
	var before := cannon.copy()
	before.halfmove = 99
	_expect(_names(before)==["h5g4"] and ChessRules.can_claim_draw(before),"intended fifty-move defence")
	before = cannon.copy()
	before.repetition[ChessRules.position_key(ordinary)] = 2
	_expect(_names(before)==["h5g4"] and ChessRules.can_claim_draw(before),"intended threefold defence")
	before = cannon.copy()
	before.white_ticket = 1
	_expect(_names(before)==["P@h6","h5g4"],"reserve makes a safe ordinary defence")
	_expect(not ChessRules.apply_action(before,{"kind":"cannon","from":49,"to":55}).ok,"public apply honours white gate")
	var safe := _state("8/1R3n1r/3bB3/7K/8/8/r6k/8 w - - 1 2")
	_expect(_names(safe)==["h5g4","h5g6"],"safe alternative while checked")
	var horse := _state("8/5n2/3bB3/5K2/8/8/5rqk/8 w - - 4 4")
	_expect(_names(horse)==["e6f4h"] and ChessRules.evaluate_outcome(horse)=="","only horse can save king")
	var saved := _play(horse,"e6f4h")
	_expect(saved.white_box==0 and saved.court and saved.cells[29]==8 and saved.turn==-1 and saved.halfmove==0,"white horse occupying f4")
	_expect(ChessRules.to_fen(saved).contains("H") and ChessRules.from_fen(ChessRules.to_fen(saved)).cells==saved.cells,"horse FEN")
	var lost := horse.copy()
	lost.white_box = 0
	_expect(ChessRules.evaluate_outcome(lost)=="black_win","box changes mate")
	horse.white_ticket = 1
	_expect(_names(horse)==["P@f3","P@f4"],"return can save the horse box")
	horse.white_ticket = 0
	for s: BoardState in [horse,cannon,safe]:
		for symmetry in range(8):
			var other := _mirror(s,symmetry)
			var moves := _names(other)
			_expect(moves.size()==_names(s).size(),"rotated rule")
			records.append({"fen":ChessRules.to_fen(other),"legal":moves})
	var screen := _state("7K/5k2/5B2/7c/4r3/8/8/8 b - - 0 1",0)
	screen.black_ticket = 1
	_expect("P@h6" not in _names(screen),"return would mate")
	screen.white_box = 1
	_expect("P@h6" in _names(screen),"return allowed by real box defence")
	var reply := _play(screen,"P@h6")
	_expect(_names(reply)==["f6h5h","f6h7h"],"horse may take cannon or add screen")
	reply.white_ticket = 1
	_expect(_names(reply)==["P@h7","f6h5h","f6h7h"],"only return loses next turn, box also legal")
	_expect(ChessRules.evaluate_outcome(_play(_play(reply,"P@h7"),"e4e8"))=="black_win","return defence actual loss")

func _black_box() -> void:
	var s := _state("7k/8/3b4/8/8/8/r7/6K1 b - - 66 7",0,1)
	var moves := _names(s)
	_expect("d6f5h" in moves and "a2a4c" in moves and "a2a4" in moves,"choice of two conversions or ordinary play")
	for same_court: bool in [true,false]:
		s.court = same_court
		var horse := _play(s,"d6f5h")
		var cannon := _play(s,"a2a4c")
		var keep := _play(s,"a2a4")
		_expect(horse.cells[37]==-8 and horse.black_box==0 and horse.fullmove==8 and horse.court==same_court,"spent black horse")
		_expect(cannon.cells[24]==-7 and cannon.black_box==0 and cannon.fullmove==8 and cannon.court==same_court,"spent black cannon")
		_expect(keep.black_box==1 and keep.cells[24]==-4 and keep.halfmove==67,"ordinary play keeps box")
		_expect(not ChessRules.apply_action(s,{"from":43,"to":37,"kind":"horse","promotion":5}).ok,"cannot promote while converting")
		_expect(not ChessRules.apply_action(s,{"from":43,"to":37,"kind":"cannon"}).ok,"cannot convert bishop to cannon")
		for state: BoardState in [horse,cannon]:
			state.turn = -1
			_expect(ChessRules.legal_actions(state).all(func(a:Dictionary)->bool:return a.kind=="move"),"no second box")
		var ordinary := s.copy()
		ordinary.black_box = 0
		_expect(ChessRules.position_key(ordinary)!=ChessRules.position_key(s),"box key")
		_expect(OpponentPolicy.signature(ordinary)!=OpponentPolicy.signature(s),"box policy signature")
		_expect(BoardState.from_dict(s.to_dict())!=null,"box survives serialization")
	var old := ChessRules.from_fen(ChessRules.OPENING_FEN)
	var legacy := old.to_dict()
	_expect(not legacy.has("court") and not legacy.has("white_box") and not legacy.has("black_box"),"legacy bytes")
	var new_rules := old.copy()
	new_rules.court = true
	_expect(ChessRules.position_key(old)!=ChessRules.position_key(new_rules),"spent court and legacy distinct")
	for bad: Dictionary in [{"white_box":2},{"black_box":0.5},{"court":1},{"white_box":true},{"black_relic":1,"black_box":1}]:
		var row := legacy.duplicate(true)
		row.merge(bad,true)
		_expect(BoardState.from_dict(row)==null,"invalid rights")
	var rook := _state("3r4/8/8/8/5k2/8/4K3/8 b - - 0 1",0,1)
	_expect(RookGuide.distance(rook)==RookGuide.UNSUPPORTED,"KRK excludes boxes")
	var bn := _state("7K/8/4nk2/3b4/8/8/8/8 b - - 0 1",0,1)
	_expect(not EndgameGuide.new().supports(bn),"KBNK excludes boxes")

func _legs() -> void:
	var s := _state("8/4k3/8/4h3/4K3/8/8/8 w - - 0 1",0)
	_expect("e4d3" not in _names(s) and "e4f3" not in _names(s),"king cannot unblock a leg onto its destination")
	for colour: int in [-1,1]:
		for blocker: int in [-1,1]:
			for delta: Vector2i in ChessRules.HORSE:
				var board := _state("7k/8/8/8/8/8/8/K7 w - - 0 1",0)
				board.turn = colour
				var target := 27+delta.x+8*delta.y
				var leg := 27+delta.x/2+8*(delta.y/2)
				board.cells[27] = 8*colour
				_expect(ChessRules.attacks_from(board,27,target),"free leg")
				board.cells[leg] = blocker
				_expect(not ChessRules.attacks_from(board,27,target),"friendly or opposing leg block")
				var code := "d4"+ChessRules.coord(target)
				_expect(code not in _names(board),"obstructed move")
				board.cells[27] = 2*colour
				_expect(ChessRules.attacks_from(board,27,target) and code in _names(board),"orthodox knight unaffected")

func _initialize() -> void:
	_eligibility()
	_black_box()
	_legs()
	var report := {"checks":checks,"failures":failures,"symmetries":records}
	DirAccess.make_dir_recursive_absolute("res://tests/output")
	var file := FileAccess.open("res://tests/output/v05_rule_boxes.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"  "))
	file.close()
	print("checks ",checks," failures ",failures.size())
	quit(0 if failures.is_empty() else 1)
