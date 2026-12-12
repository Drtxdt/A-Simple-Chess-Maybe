extends SceneTree
## Human-suggested legal examples, independent combat, and actual losses are
## checked in separate passes. A cooperative transcript never drives the AI.
const Oracle = preload("res://tests/v05_rule_reference.gd")
const EXAMPLES := [
	"e4h7 b7h7c h2g3 h7g7 a2h2 e6h3 g3h3 g7g6 h3g3",
	"e4b7 h5g4 b7g2 g4f5 a2f2 e6f4h g2g4 f5f6 f2f4",
	"a2a1 b7b4 e4h7 h5g4 h7h3"]
const BATTLES := [
	"e4h7 b7h7c h2g3 h7g7 a2e2 g7g6 e2h2 e6h3 h2h3",
	"e4b7 h5g4 b7g2 g4f5 a2f2 e6f4h f7d8 f5f6 f2f4",
	"a2g2 b7f7 e4g6 h5h4 d6g3",
	"e4e6 b7b5 e6h6 h5g4 h6h3",
	"a2a1 b7b2 h2g1 e6f7 d6e7 b2d2 e4f5 h5h6 e7f8"]
const DEFEATS := [
	"e4b1 b7b1 a2e2 e6f7 d6c7 f7d5 e2e5 h5g4 c7b8 b1h1",
	"e4h4 h5h4 f7g5 e6a2 h2h1 a2d5 h1h2 b7b2 h2g1 b2b1 g1h2 b1h1"]
var errors := []
var checks := 0
var policy := OpponentPolicy.new()
var rows := []
var openings := []
var real_mates := 0
var avoided_mates := 0

func _demand(test:bool,label:String) -> void:
	checks += 1
	if not test:
		errors.append(label)
		if errors.size()<12: printerr(label)

func _one(s:BoardState) -> Array:
	var values := []
	for m: Dictionary in Oracle.legal(s):
		var t := Oracle.apply(s,m,true)
		if Oracle.checked(t,t.turn) and Oracle.legal(t,true).is_empty(): values.append(Oracle.notation(m))
	return values

func _reply(s:BoardState) -> Dictionary:
	var a := policy.choose(s)
	var replay := BoardState.from_dict(JSON.parse_string(JSON.stringify(s.to_dict())))
	var other := OpponentPolicy.new(policy.graph).choose(replay,{"mode":"free"})
	_demand(not a.is_empty() and ChessRules.uci(other)==ChessRules.uci(a),"fresh free and guide agree "+ChessRules.to_fen(s))
	var instant := _one(s)
	if not instant.is_empty():
		_demand(ChessRules.uci(a) in instant,"find actual mate "+ChessRules.to_fen(s))
		real_mates += 1
	elif not a.is_empty():
		var next := Oracle.apply(s,a,true)
		var punished := Oracle.outcome(next)=="" and not _one(next).is_empty()
		var has_bad := false
		var has_safe := false
		for response: Dictionary in Oracle.legal(s):
			var end := Oracle.apply(s,response,true)
			if Oracle.outcome(end)!="" or _one(end).is_empty(): has_safe = true
			else: has_bad = true
			if has_safe and has_bad: break
		_demand(not punished or not has_safe,"avoid one-ply mate "+ChessRules.to_fen(s))
		avoided_mates += int(has_bad and has_safe and not punished)
	return a

func _line(text:String, category:String) -> void:
	var s := ChessRules.court_opening()
	var steps := []
	var differences := []
	for code: String in text.split(" "):
		_demand(ChessRules.evaluate_outcome(s)=="","not terminal before "+code)
		var move := ChessRules.find_action(s,code)
		_demand(not move.is_empty(),"legal "+code)
		if move.is_empty(): return
		var actual := ""
		if s.turn==1:
			actual = ChessRules.uci(_reply(s))
			if actual != code: differences.append({"example":code,"would_play":actual,"fen":ChessRules.to_fen(s)})
			if category!="example": _demand(actual==code,"battle must select "+code+" got "+actual)
		var applied := ChessRules.apply_action(s,move)
		_demand(applied.ok and applied.state.to_dict()==Oracle.apply(s,move,true).to_dict(),"transaction "+code)
		s = applied.state
		steps.append({"uci":code,"chosen":actual,"after":s.to_dict(),"check":ChessRules.in_check(s,s.turn),"outcome":ChessRules.evaluate_outcome(s)})
	var result := "white_win" if category=="defeat" else "black_win"
	_demand(ChessRules.evaluate_outcome(s)==result and Oracle.outcome(s)==result,"adjudication "+text)
	_demand(steps.size()<=20,"at most ten decisions")
	rows.append({"category":category,"path":text,"outcome":result,"differences":differences,"steps":steps})

func _initialize() -> void:
	var started := Time.get_ticks_msec()
	for text: String in EXAMPLES: _line(text,"example")
	for text: String in BATTLES: _line(text,"battle")
	for text: String in DEFEATS: _line(text,"defeat")
	var open := ChessRules.court_opening()
	for move: Dictionary in ChessRules.legal_actions(open):
		var child := ChessRules.apply_unchecked(open,move,true)
		var reply := _reply(child)
		_demand(ChessRules.legal_actions(child).has(reply),"legal answer "+ChessRules.uci(move))
		var after := ChessRules.apply_unchecked(child,reply,true)
		var known := CoachSolver.new(policy)._mapped(after,{})
		openings.append({"first":ChessRules.uci(move),"reply":ChessRules.uci(reply),
			"opening_outcome":ChessRules.evaluate_outcome(after),"candidate":known})
	_demand(openings.size()==56,"all openings")
	_demand(real_mates>=DEFEATS.size() and avoided_mates>0,"real threats")
	DirAccess.make_dir_recursive_absolute("res://tests/output")
	var file := FileAccess.open("res://tests/output/v05_pressure_replay.json",FileAccess.WRITE)
	var report := {"checks":checks,"errors":errors,"openings":openings,"paths":rows,"detected_immediate_mates":real_mates,
		"avoided_immediate_losses":avoided_mates,"elapsed_ms":Time.get_ticks_msec()-started}
	file.store_string(JSON.stringify(report,"  "))
	file.close()
	print("checks ",checks," openings ",openings.size()," real mates ",real_mates," avoided ",avoided_mates," errors ",errors.size())
	quit(0 if errors.is_empty() else 1)
