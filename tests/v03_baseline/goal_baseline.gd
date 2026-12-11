extends SceneTree
## 0.2 reference only. Run from the project root, after import, as tests/goal_baseline.gd.
## No GUI or save access. Count decisions on unique move prefixes, not player probabilities.
var seen := {}
var counts := {}
var samples := []
var failures := []
func demand(condition: bool, msg: String) -> bool:
	if not condition:
		failures.append(msg)
		printerr("FAIL ",msg)
	return condition

func count(group: String, key: String) -> void:
	if not counts.has(group):
		counts[group] = {}
	var c: Dictionary = counts[group]
	c[key] = c.get(key,0)+1

func inspect(state: BoardState, history: Array, group: String) -> void:
	var prefix := " ".join(history)
	if seen.has(prefix): return
	seen[prefix] = true
	count(group,"nodes")
	var row := {"moves":prefix,"fen":ChessRules.to_fen(state),"charge":state.black_relic,
		"hint":Prologue.suggestion(history),"group":group,"options":[]}
	for a: Dictionary in ChessRules.legal_actions(state):
		var u := ChessRules.uci(a)
		var nxt: BoardState = ChessRules.apply_action(state,a).state
		var outcome := ChessRules.evaluate_outcome(nxt)
		var cue := Prologue.suggestion(history+[u])
		var kind := outcome
		if kind.is_empty():
			kind = "fallback" if ChessRules.find_action(nxt,cue).is_empty() else "book"
		count(group,"options")
		count(group,kind)
		var option := {"black":u,"kind":kind}
		if u.ends_with("c"): count(group,"uses_loan")
		if kind in ["book","fallback"]:
			var answer := ChessRules.find_action(nxt,cue) if kind == "book" else ChessAI.new().choose(nxt,2,true,12000)
			if demand(not answer.is_empty(),prefix+" "+u+" no response"):
				var res := ChessRules.apply_action(nxt,answer)
				if demand(res.ok,prefix+" "+u+" illegal answer"):
					option["white"] = ChessRules.uci(answer)
					option["takes"] = res.capture != 0
					option["after"] = ChessRules.evaluate_outcome(res.state)
					if option.takes: count(group,kind+"_capture")
					if not option.after.is_empty(): count(group,kind+"_"+option.after)
					if kind == "fallback" and option.after.is_empty():
						var has_mate := false
						for follow: Dictionary in ChessRules.legal_actions(res.state):
							var end := ChessRules.apply_unchecked(res.state,follow,true)
							if ChessRules.in_check(end,1) and ChessRules.evaluate_outcome(end) == "black_win":
								has_mate = true
								break
						option["black_mate_in_one"] = has_mate
						if has_mate: count(group,"fallback_black_mate_in_one")
		row.options.append(option)
	samples.append(row)
	print(prefix," | ",row.options.size()," options | ",row.hint)

func _initialize() -> void:
	for idx in range(Prologue.LINES.size()):
		var line: Array = Prologue.LINES[idx]
		var state := Prologue.checkpoint()
		var history: Array = Prologue.COUNTER.duplicate()
		for j in range(line.size()):
			if j > 0 and state.turn == -1:
				inspect(state,history,"live" if idx<4 else "extra")
			var action := ChessRules.find_action(state,line[j])
			if not demand(not action.is_empty(),"invalid "+line[j]): break
			state = ChessRules.apply_action(state,action).state
			history.append(line[j])
		demand(ChessRules.evaluate_outcome(state)=="black_win","book line "+str(idx))
	print(counts)
	DirAccess.make_dir_recursive_absolute("res://tests/output")
	var file := FileAccess.open("res://tests/output/goal_baseline.json",FileAccess.WRITE)
	file.store_string(JSON.stringify({"engine":Engine.get_version_info().string,"counts":counts,"decisions":samples,
	"method":"0.2 after the first evasion. All black legal actions including conversion. live = unique prefixes of first four lines, extra = additional prefix of fifth line. Actual 0.2 white policy. Frequencies are NOT player probabilities.","failures":failures},"  "))
	file.close()
	quit(0 if failures.is_empty() else 1)
