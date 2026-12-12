extends SceneTree
## Replay authored two-sided traces through the published rules in --main-pack.
## Feed the offline viewer immutable cell arrays. No JS copy of the rules.
var out := ""
var book := []
var failures := []
var hands := 0
const R = preload("res://scripts/core/rules.gd")

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var folder := ""
	for a in args:
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
		if a.begins_with("--input="): folder = a.trim_prefix("--input=")
	if not "--qa" in args or folder=="" or out=="": quit(2); return
	var routes: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("stagecraft_routes.json")))
	var kitchen: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("stagecraft_kitchen.json")))
	for row: Dictionary in routes.routes:
		if int(row.node) in [6,9,13,14,17,18]: replay(row)
	for row: Dictionary in kitchen.traces:
		if not row.label in ["C:uncover","C:missed-line"]: continue
		row.node=6
		row.rights={}
		replay(row)
	var data := {"verified":book.size(),"plies":hands,"games":book,"failures":failures}
	FileAccess.open(out.path_join("boards.json"),FileAccess.WRITE).store_string(JSON.stringify(data))
	print(JSON.stringify({"verified":book.size(),"plies":hands,"failures":failures}))
	quit(int(not failures.is_empty() or book.size()<24))

func snap(state: BoardState, action: Dictionary={}) -> Dictionary:
	return {"cells":Array(state.cells),"side":state.turn,"obs":state.seat.obstacles,"carbon":state.seat.get("carbon",""),
		"white":state.seat.get("white",[]),"black":state.seat.get("black",[]),
		"src":action.get("from",-1),"dst":action.get("to",-1),"check":R.in_check(state,state.turn)}

func replay(row: Dictionary) -> void:
	var s := SeatRules.setup(R.from_fen(row.fen),int(row.node),row.rights)
	if s==null: failures.append(row.label+" origin"); return
	var frames := [snap(s)]
	for notation: String in row.moves:
		var action := R.find_action(s,notation)
		if action.is_empty(): failures.append(row.label+" rejected "+notation); return
		var step := R.apply_action(s,action)
		if not step.ok: failures.append(row.label+" illegal "+notation); return
		s = step.state
		frames.append(snap(s,action))
		hands+=1
	if row.outcome!=R.evaluate_outcome(s) or (row.has("final") and row.final!=R.to_fen(s)):
		failures.append(row.label+" result "+R.to_fen(s))
	book.append({"node":int(row.node),"title":row.label,"fen":row.fen,"moves":row.moves,"outcome":row.outcome,"frames":frames})
