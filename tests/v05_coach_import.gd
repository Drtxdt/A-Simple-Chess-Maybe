extends SceneTree
## The native tool proposes only. Replay every legal move, require the
## production reply and actual mate before retaining any candidate suffix.
const PRACTICE := [
	"e4h7 b7h7c h2g3 h7g7 a2e2 g7g6 e2h2 e6h3 h2h3",
	"e4b7 h5g4 b7g2 g4f5 a2f2 e6f4h f7d8 f5f6 f2f4",
	"a2g2 b7f7 e4g6 h5h4 d6g3"]
var candidates := {}
var preferred := {}
var failed := []
var opponent := OpponentPolicy.new()
var verified := 0
var children := 0
var discarded := 0

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 3:
		print("v05_coach_import.gd -- output_file diagnostics_file proposal_text_file ...")
		quit(2)
		return
	for line: String in PRACTICE: _add_line(line,true)
	for path: String in args.slice(2):
		var file := FileAccess.open(path,FileAccess.READ)
		if file == null:
			failed.append({"path":path,"reason":"input missing"})
			continue
		while not file.eof_reached():
			var line := file.get_line().strip_edges()
			if not line.is_empty(): _add_line(line,false)
		file.close()
	var retained := 0
	for key: String in candidates:
		var group: Array = candidates[key]
		group.sort_custom(func(a:Array,b:Array)->bool:return a.size()<b.size() if a.size()!=b.size() else " ".join(a)<" ".join(b))
		if preferred.has(key):
			group.erase(preferred[key])
			group.push_front(preferred[key])
		if group.size() > 5:
			discarded += group.size()-5
			group.resize(5)
		retained += group.size()
	var payload := {"format":1,"rules_version":OpponentPolicy.COURT_RULES,"policy_version":OpponentPolicy.COURT_POLICY,"candidates":candidates}
	var report := {"accepted":verified,"visited_edges":children,"positions":candidates.size(),"retained":retained,"pruned":discarded,"rejected":failed}
	if not candidates.is_empty() and failed.is_empty():
		var book := FileAccess.open(args[0],FileAccess.WRITE)
		book.store_string(JSON.stringify(payload))
		book.close()
		report.sha256 = FileAccess.get_sha256(args[0])
	var file := FileAccess.open(args[1],FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"  "))
	file.close()
	print("accepted ",verified," positions ",candidates.size()," suffixes ",retained," rejected ",failed.size())
	if not failed.is_empty(): print("first rejection ",JSON.stringify(failed[0]))
	quit(0 if failed.is_empty() else 1)

func _add_line(text:String, intro:bool) -> void:
	var line := Array(text.split(" ",false))
	var state := ChessRules.court_opening()
	var keys := []
	for i in range(line.size()):
		var moves := ChessRules.legal_actions(state)
		if ChessRules.evaluate_outcome(state,moves) != "":
			failed.append({"path":text,"at":i,"reason":"already terminal"})
			return
		if state.turn == 1:
			var reply := opponent.choose(state)
			if ChessRules.uci(reply) != line[i]:
				failed.append({"path":text,"at":i,"reason":"wrong policy","expected":ChessRules.uci(reply)})
				return
		else: keys.append(ChessRules.position_key(state))
		var matched := false
		for move: Dictionary in moves:
			if ChessRules.uci(move) != line[i]: continue
			state = ChessRules.apply_unchecked(state,move,true)
			matched = true
			children += 1
			break
		if not matched:
			failed.append({"path":text,"at":i,"reason":"illegal"})
			return
	if ChessRules.evaluate_outcome(state) != "black_win":
		failed.append({"path":text,"reason":"not mate"})
		return
	for i in range(keys.size()):
		var suffix := line.slice(i*2)
		if suffix.size() > 19: continue
		if not candidates.has(keys[i]): candidates[keys[i]] = []
		if not candidates[keys[i]].has(suffix): candidates[keys[i]].append(suffix)
		if intro and not preferred.has(keys[i]): preferred[keys[i]] = suffix
	verified += 1
	if verified % 200 == 0: print("verified ",verified)
