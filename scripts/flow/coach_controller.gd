class_name CoachController
extends RefCounted
## Optional assistance owns hypothetical state, never the live board or ledger.
const Session = preload("res://scripts/core/coach_session.gd")

var game: Node
var panel: Control
var history := CoachHistory.new()
var intent := {"mode":"guided", "variant":"first", "seed":0}
var proof: Dictionary = {}
var last_signature := ""
var hint_level := 0
var hint_requested := false
var advice_free := false
var trial_mode := false
var preview: Dictionary = {}
var pending_restore: Dictionary = {}
var restore_needs_proof := true
var hint_needs_display := false
var loss: Dictionary = {}
var refused: Dictionary = {}
var samples: Array = []
var search_metrics: Array = []
var worker: Thread
var worker_cancellation: CoachSolver.Cancellation
var job: Dictionary = {}
var queued: Dictionary = {}
var token := 0
var worker_token := 0
var moves_before: BoardState
var last_black_action: Dictionary = {}
var history_worker: Thread
var history_cancellation: CoachSolver.Cancellation
var history_job: Dictionary = {}
var history_epoch := 0
var needs_history_rebuild := false
var rebuild_metrics: Array = []
var stall: Dictionary = {}
var stall_key := ""
var stall_evaluations := 0
var marked_position := ""
var refusal_count := 0

func _init(target: Node) -> void:
	game = target
	panel = game.get_node("UI/Root/CoachTable")
	panel.get_node("Tools/Trial").pressed.connect(toggle_trial)
	panel.get_node("Tools/Box").pressed.connect(open_box)
	panel.get_node("Recovery/Review").pressed.connect(open_recovery)
	panel.get_node("Recovery/Dismiss").pressed.connect(dismiss_recovery)
	panel.get_node("Preview/Reply").pressed.connect(preview_reply)
	panel.get_node("Preview/Details").pressed.connect(next_detail)
	panel.get_node("Preview/Commit").pressed.connect(commit_preview)
	panel.get_node("Preview/Cancel").pressed.connect(cancel_preview)
	panel.get_node("Hint/More").pressed.connect(request_hint)
	panel.get_node("Hint/Direct").pressed.connect(func() -> void: request_hint(3))
	panel.get_node("Hint/Recover").pressed.connect(open_recovery)
	panel.get_node("Hint/Free").pressed.connect(func() -> void:
		advice_free = true
		hint_level = 3
		display_hint())

func reset() -> void:
	_cancel_work(true)
	token += 1
	history_epoch += 1
	needs_history_rebuild = false
	queued.clear()
	history = CoachHistory.new()
	proof.clear()
	last_signature = ""
	hint_requested = false
	hint_level = 0
	hint_needs_display = false
	advice_free = false
	loss.clear()
	samples.clear()
	refused.clear()
	marked_position = ""
	refusal_count = 0
	trial_mode = false
	preview.clear()
	pending_restore.clear()
	last_black_action.clear()
	stall.clear()
	stall_key = ""
	intent = _clean_intent({"mode":str(game.profile.get("guide",{}).get("mode","guided")), "variant":"first", "seed":0})
	refresh()

func to_dict() -> Dictionary:
	return {"intent":intent.duplicate(true),"history":history.to_dict(),"hint_level":hint_level,
		"last_signature":last_signature,"refused":refused.duplicate(),"samples":samples.duplicate(true)}

func restore(data: Variant,canonical_history: Variant = null,canonical_intent: Variant = null) -> void:
	reset()
	var nested: Dictionary = data if data is Dictionary else {}
	intent = _clean_intent(canonical_intent if canonical_intent is Dictionary else nested.get("intent",intent))
	# Shape-check and stage the saved data without replaying thirteen long
	# histories on the UI thread. Pending proofs cannot authorize recovery.
	var staged := _clean_history(canonical_history if canonical_history is Dictionary else nested.get("history",{}))
	if not staged.is_empty():
		for entry: Dictionary in _history_entries(staged):
			entry["pending_proof"] = entry.get("pending_proof",entry.get("proof",{})).duplicate(true)
			entry.proof = {}
		history.snapshots = staged.snapshots
		history.checkpoint = staged.checkpoint
		history.nearest_anchor = staged.nearest_anchor
		history.branches = staged.branches
		history.decision = int(staged.decision)
	var level: Variant = nested.get("hint_level",0)
	hint_level = clampi(int(level),0,3) if SaveStore._integer(level,0,1000000) else 0
	refused = _clean_refused(nested.get("refused",{}))
	samples = _clean_samples(nested.get("samples",[]))
	last_black_action = _logged_black_move()
	# Force ready_turn to capture/dedupe the actual current decision. A saved
	# signature alone cannot suppress creation of its restored sample or proof.
	last_signature = ""
	if game.board != null and nested.get("last_signature","") == OpponentPolicy.signature(game.board,intent):
		var levels: Dictionary = game.profile.guide.hint_levels
		var key := OpponentPolicy.signature(game.board,intent).sha256_text()
		levels[key] = maxi(int(levels.get(key,0)),hint_level)
	needs_history_rebuild = not history.snapshots.is_empty()
	stall_key = ""

static func _clean_intent(raw: Variant) -> Dictionary:
	var clean := {"mode":"guided","variant":"first","seed":0}
	if not raw is Dictionary: return clean
	if raw.get("mode","") in ["guided","free"]: clean.mode = raw.mode
	if raw.get("variant","") in ["first","A","B","C","D"]: clean.variant = raw.variant
	if SaveStore._integer(raw.get("seed",0),0,2147483647): clean.seed = int(raw.get("seed",0))
	if raw.get("preferred_evasion","") in ["h2g1","h2g2","h2g3","f7h6"]: clean["preferred_evasion"] = raw.preferred_evasion
	if raw.get("chapter","") == "lost_found" and raw.get("fixture","") in ["theirs","yours","both","free"]:
		clean.chapter = "lost_found"
		clean.fixture = raw.fixture
	clean["memory_changes"] = []
	if raw.get("memory_changes",[]) is Array:
		for change: Variant in raw.get("memory_changes",[]).slice(0,32):
			if change is Dictionary and change.get("position_key") is String and change.get("old_move") is String and change.get("new_move") is String:
				clean.memory_changes.append(change.duplicate(true))
	return clean

static func _clean_entry(raw: Variant) -> Dictionary:
	if not Session._safe_entry(raw): return {}
	var clean: Dictionary = raw.duplicate(true)
	clean.intent = _clean_intent(clean.get("intent",{}))
	clean.decision = int(clean.get("decision",0)) if SaveStore._integer(clean.get("decision",0),0,1000000) else 0
	for key: String in ["proof","pending_proof"]:
		if key == "pending_proof" and not clean.has(key): continue
		var saved: Variant = clean.get(key,{})
		if not saved is Dictionary or not saved.get("line",[]) is Array: clean[key] = {}
		elif not saved.get("line",[]).all(func(code:Variant)->bool:return code is String): clean[key] = {}
	clean.signature = OpponentPolicy.signature(BoardState.from_dict(clean.state),clean.intent)
	return clean

static func _history_entries(data: Dictionary) -> Array:
	var result: Array = data.get("snapshots",[]).duplicate()
	for key: String in ["checkpoint","nearest_anchor"]:
		if not data.get(key,{}).is_empty(): result.append(data[key])
	for branch: Array in data.get("branches",[]): result.append_array(branch)
	return result

static func _clean_history(raw: Variant) -> Dictionary:
	if not raw is Dictionary: return {}
	var clean := {"snapshots":[],"checkpoint":{},"nearest_anchor":{},"branches":[],"decision":0}
	if raw.get("snapshots",[]) is Array:
		for entry: Variant in raw.get("snapshots",[]).slice(-CoachHistory.CAPACITY):
			var item := _clean_entry(entry)
			if not item.is_empty(): clean.snapshots.append(item)
	for key: String in ["checkpoint","nearest_anchor"]: clean[key] = _clean_entry(raw.get(key,{}))
	if SaveStore._integer(raw.get("decision",0),0,1000000): clean.decision = int(raw.get("decision",0))
	if raw.get("branches",[]) is Array:
		for branch: Variant in raw.get("branches",[]).slice(-4):
			if not branch is Array: continue
			var items: Array = []
			for entry: Variant in branch.slice(-CoachHistory.CAPACITY):
				var item := _clean_entry(entry)
				if not item.is_empty(): items.append(item)
			if not items.is_empty(): clean.branches.append(items)
	return clean

static func _clean_refused(raw: Variant) -> Dictionary:
	var clean := {}
	if not raw is Dictionary: return clean
	for key: Variant in raw.keys().slice(-128):
		if not key is String or raw[key] != true: continue
		var parser := JSON.new()
		if parser.parse(key) == OK and parser.data is Array and parser.data.size() >= 4 and parser.data[1] is String:
			clean[parser.data[1]] = true
		else: clean[key] = true
	return clean

static func _clean_samples(raw: Variant) -> Array:
	var clean: Array = []
	if not raw is Array: return clean
	for entry: Variant in raw.slice(-12):
		if not entry is Dictionary or not entry.get("signature") is String or not entry.get("position") is String: continue
		var parser := JSON.new()
		if parser.parse(entry.signature) != OK or not parser.data is Array or parser.data.size() < 4 or parser.data[1] != entry.position: continue
		var item := {"signature":entry.signature,"position":entry.position,"checked":entry.get("checked",false)==true,"distance":-1,"black_move":{}}
		for key: String in ["distance","threat_count","fullmove"]:
			if SaveStore._integer(entry.get(key),-1 if key=="distance" else 0,1000000): item[key] = int(entry[key])
		var move: Variant = entry.get("black_move",{})
		if move is Dictionary and ChessRules.action_shape_valid(move): item.black_move = move.duplicate(true)
		clean.append(item)
	return clean

func _logged_black_move() -> Dictionary:
	if not game.move_log is Array or game.move_log.size() < 4: return {}
	var index: int = game.move_log.size()-2 if game.move_log.size()%2==0 else game.move_log.size()-1
	var code: Variant = game.move_log[index]
	if not code is String or code.length() < 4: return {}
	if code.begins_with("P@") and code.length() == 4: return {"kind":"return_pawn","to":ChessRules.square(code.substr(2))}
	if code[0] not in "abcdefgh" or code[2] not in "abcdefgh" or code[1] not in "12345678" or code[3] not in "12345678": return {}
	return {"from":ChessRules.square(code.left(2)),"to":ChessRules.square(code.substr(2,2)),"kind":"cannon" if code.ends_with("c") else ("horse" if code.ends_with("h") else "move")}

func active() -> bool:
	return game.board != null and game.phase == "battle" and not game.in_menu

func trial_available() -> bool:
	return active() or (game.board!=null and game.board.court and game.phase=="opening" and not game.in_menu)

func invalidate() -> void:
	_cancel_work(true)
	token += 1
	history_epoch += 1
	queued.clear()
	proof.clear()
	preview.clear()
	hint_requested = false
	hint_needs_display = false
	stall_key = ""
	game.view.clear_preview()
	refresh()

func ready_turn() -> void:
	if not active() or game.board.turn != -1: return
	var signature := OpponentPolicy.signature(game.board,intent)
	if signature != last_signature:
		_cancel_work()
		token += 1
		proof.clear()
		preview.clear()
		hint_requested = false
		advice_free = false
		hint_level = int(game.profile.get("guide",{}).get("hint_levels",{}).get(signature.sha256_text(),0))
		last_signature = signature
		var meta := {"evasions":game.campaign_evasions,"phase":"battle","theme":game.theme_name}
		if game.get("counter") != null and game.counter.active(): meta.merge(game.counter.history_meta())
		elif game.board.court: meta["chapter"] = "court"
		history.capture(game.board,game.move_log,intent,meta)
		last_black_action = _logged_black_move()
		var step := Session.decision_sample(game.board,intent,last_black_action)
		if not samples.is_empty() and samples[-1].get("signature","") == signature: samples[-1] = step
		else: samples.append(step)
		while samples.size() > 12: samples.pop_front()
		stall_key = ""
	if proof.is_empty():
		queue_job("solve",game.board.copy())
	_start_history_rebuild()
	refresh()

func queue_job(kind: String, state: BoardState) -> void:
	var signature := OpponentPolicy.signature(game.board,intent)
	if kind == "solve" and worker != null and worker_cancellation != null and not worker_cancellation.requested() and worker_token == token and job.get("kind","") == kind and job.get("signature","") == signature: return
	_cancel_work()
	queued = {"kind":kind,"state":state,"intent":intent.duplicate(true),"signature":signature,"queued_at":Time.get_ticks_msec()}
	_start_pending()

func _start_history_rebuild() -> void:
	if history_worker != null or not needs_history_rebuild or not active() or game.board.turn != -1 or game.busy: return
	if history.snapshots.is_empty():
		needs_history_rebuild = false
		return
	var snapshot := history.to_dict()
	var plan := intent.duplicate(true)
	history_job = {"epoch":history_epoch,"signature":OpponentPolicy.signature(game.board,intent),"queued_at":Time.get_ticks_msec()}
	history_cancellation = CoachSolver.Cancellation.new()
	var cancellation := history_cancellation
	history_worker = Thread.new()
	history_worker.start(func() -> Dictionary:
		var began := Time.get_ticks_msec()
		for entry: Dictionary in _history_entries(snapshot):
			if entry.has("pending_proof"):
				entry.proof = entry.pending_proof
				entry.erase("pending_proof")
		var rebuilt := Session.rebuild_history(snapshot,plan,cancellation)
		rebuilt["job_ms"] = Time.get_ticks_msec()-began
		return rebuilt)

func _finish_history_rebuild() -> void:
	if history_worker == null or history_worker.is_alive(): return
	var rebuilt: Dictionary = history_worker.wait_to_finish()
	history_worker = null
	var cancelled := history_cancellation != null and history_cancellation.requested()
	history_cancellation = null
	var fresh: bool = not cancelled and int(history_job.epoch) == history_epoch and active() and game.board.turn == -1 and history_job.signature == OpponentPolicy.signature(game.board,intent)
	var accepted: bool = fresh and rebuilt.get("rebuild",{}).get("trusted",false) and rebuilt.rebuild.get("source_signature","") == history_job.signature
	if accepted:
		# Worker validation already replayed the logs and every promise. Installing
		# the returned value must not replay the entire history on the UI thread.
		var restored := CoachHistory.new()
		restored.snapshots = rebuilt.snapshots.duplicate(true)
		restored.checkpoint = rebuilt.checkpoint.duplicate(true)
		restored.nearest_anchor = rebuilt.nearest_anchor.duplicate(true)
		restored.branches = rebuilt.branches.duplicate(true)
		restored.decision = int(rebuilt.decision)
		history = restored
		history.mark_proven(proof)
		needs_history_rebuild = false
		stall_key = ""
	elif fresh:
		# Invalid old data is not a reason to retry forever or change the board.
		history = CoachHistory.new()
		needs_history_rebuild = false
	rebuild_metrics.append({"ms":rebuilt.get("job_ms",0),"accepted":accepted,"stale":not fresh})
	while rebuild_metrics.size() > 64: rebuild_metrics.pop_front()
	if fresh: refresh()

func _start_pending() -> void:
	if worker != null or queued.is_empty(): return
	job = queued
	queued = {}
	worker_token = token
	var snapshot: BoardState = job.state
	var plan: Dictionary = job.intent
	var kind: String = job.kind
	var recent := samples.duplicate(true)
	var declined := refused.duplicate()
	worker_cancellation = CoachSolver.Cancellation.new()
	var cancellation := worker_cancellation
	worker = Thread.new()
	worker.start(func() -> Dictionary:
		var began := Time.get_ticks_msec()
		if kind == "solve":
			var solver := CoachSolver.new()
			solver.cancellation = cancellation
			var result := solver.solve(snapshot,plan,1200)
			# Inspect all replies only once. Large ticket positions can have
			# dozens of drops, each with dozens of legal answers of its own.
			if not cancellation.requested():
				result["_stall"] = Session.stall_reason(snapshot,recent,result,declined)
				result["_declined"] = declined.has(ChessRules.position_key(snapshot))
			result["job_ms"] = Time.get_ticks_msec()-began
			return result
		var policy := OpponentPolicy.new()
		policy.stop_requested = cancellation.requested
		var reply := policy.choose(snapshot,plan)
		if reply.is_empty(): return {}
		return {"action":reply,"state":ChessRules.apply_action(snapshot,reply).state.to_dict()}
	)

func tick() -> void:
	if worker != null and not worker.is_alive():
		var result: Dictionary = worker.wait_to_finish()
		worker = null
		var cancelled := worker_cancellation != null and worker_cancellation.requested()
		worker_cancellation = null
		if not cancelled and worker_token == token and (active() or job.kind=="reply" and trial_available()) and job.signature == OpponentPolicy.signature(game.board,intent):
			if job.kind == "solve":
				stall = result.get("_stall",{})
				var same_refusal: bool = result.get("_declined",false) == refused.has(ChessRules.position_key(game.board))
				result.erase("_stall")
				result.erase("_declined")
				proof = result
				stall_evaluations += 1
				if not needs_history_rebuild: history.mark_proven(result)
				search_metrics.append({"ms":result.get("job_ms",0),"search_ms":result.get("elapsed_ms",0),"latency_ms":Time.get_ticks_msec()-int(job.queued_at),"timeout":result.get("timed_out",false)})
				if search_metrics.size() > 256: search_metrics.pop_front()
				if not samples.is_empty(): samples[-1].distance = int(result.get("distance",-1)) if result.get("status","") == "proven" else -1
				stall_key = _stall_signature() if same_refusal else ""
				if hint_requested: hint_needs_display = true
				refresh()
			elif not preview.is_empty() and result.has("state"):
				var after := BoardState.from_dict(result.state)
				var report := MovePreview.explain_loss(preview.state,after,result.action)
				var reply_analysis := {"rays":[]}
				var source: int = result.action.get("from",-1)
				if source >= 0 and (absi(preview.state.cells[source]) == ChessRules.CANNON or result.action.get("kind","") == "cannon"):
					# The cannon has already moved in `after`. Its screen relation
					# must be read from the legal position before that reply.
					var ray := MovePreview.cannon_relation(preview.state,source,int(result.action.to))
					if not ray.is_empty(): reply_analysis.rays.append(ray)
				game.view.show_preview(after,preview.action,reply_analysis)
				panel.get_node("Preview/Reason").text = CourtText.line("guide.tick_01") + str(report.get("text",CourtText.line("guide.tick_02")))
				preview["reply"] = result.action
			refresh()
	_start_pending()
	_finish_history_rebuild()
	_start_history_rebuild()
	if hint_needs_display and hint_requested and not game.paused and not game.modal_open and active():
		hint_needs_display = false
		display_hint()

func _cancel_work(include_history: bool = false) -> void:
	if worker_cancellation != null: worker_cancellation.cancel()
	if include_history and history_cancellation != null: history_cancellation.cancel()

func shutdown() -> void:
	_cancel_work(true)
	token += 1
	history_epoch += 1
	needs_history_rebuild = false
	queued.clear()
	if worker != null:
		worker.wait_to_finish()
		worker = null
	if history_worker != null:
		history_worker.wait_to_finish()
		history_worker = null

func request_hint(level: int = 0) -> void:
	if not active() or game.board.turn != -1 or game.busy or game.paused or game.modal_open: return
	if not preview.is_empty(): cancel_preview()
	hint_level = level if level > 0 else mini(3,hint_level+1)
	hint_requested = true
	if not game.profile.has("guide"): game.profile.guide = {"mode":"guided","seen":{},"hint_levels":{}}
	game.profile.guide.hint_levels[last_signature.sha256_text()] = hint_level
	while game.profile.guide.hint_levels.size() > 128:
		game.profile.guide.hint_levels.erase(game.profile.guide.hint_levels.keys()[0])
	if proof.is_empty():
		queue_job("solve",game.board.copy())
		panel.get_node("Hint/Level").text = CourtText.line("guide.request_hint_01") % hint_level
		panel.get_node("Hint/Reason").text = CourtText.line("guide.request_hint_02")
	else: display_hint()
	refresh()

func display_hint() -> void:
	stagnation_reason()
	if proof.get("status","") != "proven" and stall.get("kind","") in ["mate_in_one","draw_move","draw_claim","forced_defence"]:
		var priority: Dictionary = stall.get("action",{})
		game.view.highlight(-1,[])
		panel.get_node("Hint/Level").text = CourtText.line("guide.request_hint_01") % hint_level
		panel.get_node("Hint/Reason").text = str(stall.reason) + (CourtText.line("guide.display_hint_01") if stall.kind == "draw_claim" else "")
		if not priority.is_empty():
			if hint_level >= 2:
				if priority.get("kind","") == "return_pawn": game.view.show_return_source(-1)
				else: game.view.marker(priority.from,Color(.30,.57,.46,.95),true,1.1)
			if hint_level >= 3: game.view.hint_ghost(priority)
		refresh()
		return
	if proof.get("status","") != "proven" and (not advice_free or proof.get("fallback_move",{}).is_empty()):
		panel.get_node("Hint/Level").text = CourtText.line("guide.display_hint_02")
		panel.get_node("Hint/Reason").text = CourtText.line("guide.display_hint_03")
		refresh()
		return
	var action: Dictionary = proof.move if proof.get("status","") == "proven" else proof.fallback_move
	game.view.highlight(-1,[])
	panel.get_node("Hint/Level").text = CourtText.line("guide.request_hint_01") % hint_level
	if proof.get("source","") == "krk":
		panel.get_node("Hint/Level").text = CourtText.line("guide.display_hint_04") % hint_level
	panel.get_node("Hint/Reason").text = proof.reason
	if advice_free: panel.get_node("Hint/Reason").text = CourtText.line("guide.display_hint_05")
	if hint_level >= 2:
		if action.get("kind","") == "return_pawn": game.view.show_return_source(-1)
		else: game.view.marker(action.from,Color(.30,.57,.46,.95),true,1.1)
		var king: int = game.board.cells.find(ChessRules.KING)
		game.view.marker(king,Color(.67,.48,.22,.90),true)
	if hint_level >= 3:
		game.view.hint_ghost(action)
		if proof.get("source","") != "krk":
			panel.get_node("Hint/Reason").text = (CourtText.line("guide.display_hint_06") if action.get("kind","") == "cannon" else (CourtText.line("guide.display_hint_07") if action.get("kind","") == "horse" else CourtText.line("guide.display_hint_08")))
			if action.get("kind","") == "return_pawn": panel.get_node("Hint/Reason").text = CourtText.line("guide.display_hint_09")
		if advice_free: panel.get_node("Hint/Reason").text += CourtText.line("guide.display_hint_10")
	# Advice deliberately neither selects a conversion nor consumes its charge.
	refresh()

func toggle_trial() -> void:
	if not trial_available() or game.busy or game.paused or game.board.turn != -1: return
	if game.phase=="opening": game.lessons.stop_forecast()
	trial_mode = not trial_mode
	if not trial_mode: cancel_preview()
	game.toast(CourtText.line("guide.toggle_trial_01") if trial_mode else CourtText.line("guide.toggle_trial_02"))
	refresh()

func preview_action(action: Dictionary) -> void:
	if not trial_available() or game.busy or game.paused: return
	var report := MovePreview.inspect(game.board,action)
	if not report.legal: return
	_cancel_work()
	token += 1
	queued.clear()
	var seen := []
	for k in ["cannon","horse"]:
		if k in game.profile.guide.get("seen",[]): seen.append(k)
	for code: String in game.move_log:
		if code.length()==5 and code.ends_with("h"): seen.append("horse")
		if code.length()==5 and code.ends_with("c"): seen.append("cannon")
	for score: Dictionary in game.profile.campaign.records:
		for code in score.moves:
			if len(code)==5 and code.ends_with("h"): seen.append("horse")
			if len(code)==5 and code.ends_with("c"): seen.append("cannon")
	var defence := DefenceReport.inspect(report.state,seen)
	report.details = DefenceReport.pages(defence)
	report.page = -1
	report.text = DefenceReport.summary(defence)
	panel.get_node("Preview/Details").text = CourtText.line("tactics.hollow" if not defence.hidden.is_empty() else "tactics.details")
	panel.get_node("Preview/Details").visible = not report.details.is_empty()
	preview = report
	hint_requested = false
	game.view.rook_choice.hide()
	game.view.show_preview(report.state,action,report)
	panel.get_node("Preview/Reason").text = report.text
	refresh()

func next_detail() -> void:
	if preview.is_empty() or not preview.has("details") or preview.details.is_empty(): return
	_cancel_work()
	queued.clear()
	token += 1
	preview.page = (preview.page+2)%(preview.details.size()+1)-1
	var i := int(preview.page)
	game.view.show_preview(preview.state,preview.action,preview)
	var label := preview.text as String
	if i >= 0:
		var detail: Dictionary = preview.details[i]
		label = detail.text
		if detail.has("row"):
			game.view.marker(detail.row.square,Color("#edb05d"),true)
			for source in detail.row.guards: game.view.line(source,detail.row.square)
		else:
			if detail.action.kind in ["cannon","horse"] and detail.action.kind not in game.profile.guide.seen and game.profile.guide.seen is Array:
				game.profile.guide.seen.append(detail.action.kind)
			var reply := ChessRules.apply_action(preview.state,detail.action)
			if reply.ok: game.view.show_preview(reply.state,detail.action,{})
	panel.get_node("Preview/Reason").text = label
	panel.get_node("Preview/Details").text = CourtText.line("tactics.original") if i+1==preview.details.size() else CourtText.line("tactics.next")%[i+2,preview.details.size()]

func preview_reply() -> void:
	if preview.is_empty() or not trial_available() or preview.get("outcome","") != "": return
	queue_job("reply",preview.state.copy())
	panel.get_node("Preview/Reason").text = CourtText.line("guide.preview_reply_01")

func cancel_preview() -> void:
	_cancel_work()
	token += 1
	queued.clear()
	preview.clear()
	game.view.clear_preview()
	if game.selected >= 0:
		game.view.highlight(game.selected,game.selected_moves)
	else: game.view.highlight(-1,[])
	if active() and game.board.turn == -1 and proof.is_empty(): ready_turn()
	refresh()

func commit_preview() -> void:
	if preview.is_empty() or not trial_available() or game.busy: return
	if preview.signature != MovePreview.signature(game.board):
		cancel_preview()
		return
	var action: Dictionary = preview.action.duplicate()
	preview.clear()
	trial_mode = false
	game.perform(action)

func before_move(action: Dictionary) -> void:
	if not active(): return
	moves_before = game.board.copy()
	if game.board.turn == -1:
		last_black_action = action.duplicate(true)
		var meta := {"evasions":game.campaign_evasions,"phase":"battle","theme":game.theme_name}
		if game.get("counter") and game.counter.active(): meta.merge(game.counter.history_meta())
		elif game.board.court: meta.chapter = "court"
		history.capture(game.board,game.move_log,intent,meta)
		if not proof.is_empty() and not needs_history_rebuild: history.mark_proven(proof)
		loss.clear()
	token += 1
	history_epoch += 1
	queued.clear()
	preview.clear()
	hint_requested = false
	hint_needs_display = false
	game.view.clear_preview()
	refresh()

func after_move(action: Dictionary, moving_side: int) -> void:
	if not active(): return
	if moving_side == -1: last_black_action = action.duplicate(true)
	if moving_side == 1 and moves_before != null:
		loss = MovePreview.explain_loss(moves_before,game.board,action)
		if not loss.is_empty():
			game.say(CourtText.line("speakers.herald"),loss.text)
	if game.board.turn == -1: ready_turn()

func _stall_signature() -> String:
	return OpponentPolicy.signature(game.board,intent)+JSON.stringify([proof.get("status",""),proof.get("signature",""),proof.get("distance",0),refused.has(ChessRules.position_key(game.board))])

func stagnation_reason() -> String:
	if not active() or game.board.turn != -1: return ""
	var key := _stall_signature()
	if key != stall_key:
		stall = Session.stall_reason(game.board,samples,proof,refused)
		stall_key = key
		stall_evaluations += 1
	return str(stall.get("reason","")) if stall.get("offer_recovery",false) else ""

func open_recovery(last_only: bool = false) -> void:
	if not active() or game.busy or game.board.turn != -1 or ChessRules.evaluate_outcome(game.board) != "": return
	if needs_history_rebuild:
		pending_restore.clear()
		_start_history_rebuild()
		game.toast(CourtText.line("guide.open_recovery_01"))
		return
	restore_needs_proof = not last_only
	pending_restore = history.last_decision(game.board,intent) if last_only else history.latest_anchor(game.board,intent)
	if pending_restore.is_empty():
		var label: String = game.return_label()
		game.show_modal(label+"？",CourtText.line("guide.open_recovery_02"),[
			[label,func() -> void: game.resume_at_counter()], [CourtText.line("guide.open_recovery_03"),cancel_recovery]])
		return
	var restored := BoardState.from_dict(pending_restore.state)
	var depth: int = maxi(1,(game.move_log.size()-pending_restore.move_log.size()+1)/2)
	var description := CourtText.line("guide.open_recovery_04") % depth
	if not loss.is_empty(): description += " " + str(loss.text)
	if last_only: description += CourtText.line("guide.open_recovery_05")
	var revived: Array[String] = []
	for i in range(64):
		if restored.cells[i] < 0 and game.board.cells[i] != restored.cells[i]:
			var name: String = GameContent.PIECE_NAMES[absi(restored.cells[i])]
			if name not in revived: revived.append(name)
	if not revived.is_empty(): description += CourtText.line("guide.open_recovery_06") + "、".join(revived) + "。"
	if restored.black_box > game.board.black_box: description += CourtText.line("guide.open_recovery_07")
	if restored.black_relic > game.board.black_relic: description += CourtText.line("guide.open_recovery_08")
	var old_index: int = pending_restore.move_log.size()
	var rewind: Array = game.move_log.slice(old_index)
	var pairs: Array[String] = []
	for j in range(0,mini(4,rewind.size()),2):
		var pair := CourtText.line("guide.open_recovery_09")+str(rewind[j])
		if j+1 < rewind.size(): pair += CourtText.line("guide.open_recovery_10")+str(rewind[j+1])
		pairs.append(pair)
	description += CourtText.line("guide.open_recovery_11") + " / ".join(pairs) + (CourtText.line("guide.open_recovery_12") % rewind.size() if rewind.size()>4 else "") + CourtText.line("guide.open_recovery_13")
	var old_action: Dictionary = {}
	if old_index < game.move_log.size(): old_action = ChessRules.find_action(restored,game.move_log[old_index])
	if not old_action.is_empty(): game.view.show_preview(restored,old_action,{})
	game.show_modal(CourtText.line("guide.open_recovery_14") if depth == 1 else CourtText.line("guide.open_recovery_15"),description,[[CourtText.line("guide.open_recovery_16") % depth,confirm_recovery],[CourtText.line("guide.open_recovery_17"),cancel_recovery]])
	game.position_modal_side()

func confirm_recovery() -> void:
	if pending_restore.is_empty() or not active(): return
	var restored := history.restore(pending_restore,restore_needs_proof)
	if restored.is_empty():
		cancel_recovery(false)
		game.toast(CourtText.line("guide.confirm_recovery_01"))
		return
	game.archive_branch(restored.move_log.size())
	game.generation += 1
	token += 1
	history_epoch += 1
	queued.clear()
	game.board = BoardState.from_dict(restored.state)
	game.move_log = restored.move_log.duplicate()
	intent = restored.intent.duplicate(true)
	game.campaign_evasions = int(restored.meta.get("evasions",0))
	game.busy = false
	game.paused = false
	game.get_tree().paused = false
	game.phase = "battle"
	game.in_menu = false
	last_signature = ""
	proof.clear()
	samples.clear()
	last_black_action = _logged_black_move()
	stall_key = ""
	hint_needs_display = false
	needs_history_rebuild = history.nearest_anchor.get("proof",{}).get("status","") != "proven"
	pending_restore.clear()
	loss.clear()
	if game.board.court: game.set_theme("hall" if game.board.white_box == 1 else "ink")
	game.view.present(game.board)
	if game.get("counter") != null and game.counter.active(): game.counter.after_move()
	game.show_phase()
	game.say(CourtText.line("speakers.herald"),CourtText.line("guide.confirm_recovery_02"))
	game.queue_game_save()

func cancel_recovery(declined: bool = true) -> void:
	if declined and active():
		refused[ChessRules.position_key(game.board)] = true
		refusal_count += 1
	stall_key = ""
	pending_restore.clear()
	game.view.present(game.board)
	game.hide_modal()
	game._refresh_controls()
	refresh()

func dismiss_recovery() -> void:
	refusal_count += 1
	refused[ChessRules.position_key(game.board)] = true
	stall_key = ""
	refresh()

func set_mode(mode: String) -> void:
	if mode not in ["guided","free"]: return
	# An assistance preference changes the guide now, the opponent next match.
	game.profile.guide.mode = mode
	game.generation += 1
	invalidate()
	last_signature = ""
	needs_history_rebuild = not history.snapshots.is_empty()
	game.hide_modal()
	if game.board.turn == -1: ready_turn()
	game.queue_game_save()
	game.toast(CourtText.line("guide.set_mode_01") if mode == "guided" else CourtText.line("guide.set_mode_02"))

func open_box() -> void:
	if not active() or game.busy or game.paused: return
	game.show_modal(CourtText.line("guide.open_box_01"),"",[
		[CourtText.line("guide.open_box_02") if game.profile.guide.mode == "free" else CourtText.line("guide.open_box_03"),func()->void:set_mode("guided" if game.profile.guide.mode == "free" else "free")],
		[CourtText.line("guide.open_box_04"),func()->void:open_recovery(true)],
		[CourtText.line("guide.open_box_05"),open_recovery],
		[CourtText.line("guide.open_box_06"),func()->void:game.hide_modal();request_hint(3)],
		[CourtText.line("guide.open_box_07"),func()->void:game.hide_modal();refresh()],
		[CourtText.line("guide.open_box_08"),func()->void:
			game.hide_modal()
			var lessons: Variant = game.get("lessons")
			if lessons != null and lessons.has_method("open_library"): lessons.open_library()]])

func refresh() -> void:
	if not is_instance_valid(panel): return
	var usable: bool = trial_available() and not game.modal_open and not game.paused
	panel.visible = usable
	panel.get_node("Tools").visible = usable
	panel.get_node("Tools/Trial").text = CourtText.line("guide.refresh_01") if trial_mode else CourtText.line("speakers.trial")
	panel.get_node("Tools/Trial").disabled = game.busy or game.board == null or game.board.turn != -1
	panel.get_node("Tools/Box").disabled = game.busy
	panel.get_node("Tools/Box").visible = active()
	panel.get_node("Preview").visible = usable and not preview.is_empty()
	panel.get_node("Preview/Reply").disabled = preview.get("outcome","") != ""
	panel.get_node("Hint").visible = usable and hint_requested and preview.is_empty()
	var assessed: bool = usable and not game.busy and not proof.is_empty() and last_signature == OpponentPolicy.signature(game.board,intent)
	var reason := stagnation_reason() if assessed and preview.is_empty() else ""
	var priority: bool = proof.get("status","") != "proven" and stall.get("kind","") in ["mate_in_one","draw_move","draw_claim","forced_defence"]
	panel.get_node("Hint/More").visible = hint_level < 3
	panel.get_node("Hint/Direct").visible = hint_level < 3
	panel.get_node("Hint/Recover").visible = proof.get("status","") == "unresolved" and not priority
	panel.get_node("Hint/Free").visible = proof.get("status","") == "unresolved" and not advice_free and not priority
	panel.get_node("Recovery").visible = usable and not game.busy and not reason.is_empty() and not hint_requested and refusal_count < 2 and game.profile.guide.mode != "free"
	if panel.get_node("Recovery").visible and stall.get("kind") == "repeat": mark_departure()
	panel.get_node("Recovery/Reason").text = reason
	if game.get("counter") != null and game.counter.active(): game.counter.refresh_layout()

func mark_departure() -> void:
	if marked_position == last_signature or game.selected >= 0 or game.board == null: return
	var key := ChessRules.position_key(game.board)
	for i in range(samples.size()-2,-1,-1):
		if samples[i].get("position") != key: continue
		var old: Dictionary = samples[i+1].get("black_move",{})
		if not old.has("from") or not old.has("to") or game.board.cells[old.from] >= 0: return
		marked_position = last_signature
		var tint := Color(.67,.60,.38,.58)
		game.view.dashed(old.from,old.to,tint)
		game.view.marker(old.to,tint,true,.8)
		for action: Dictionary in ChessRules.legal_actions(game.board):
			if action.get("from",old.from) == old.from: continue
			stall.reason = CourtText.line("guide.mark_departure_01")+ChessRules.coord(old.from)+CourtText.line("guide.mark_departure_02")+ChessRules.coord(action.from)+CourtText.line("guide.mark_departure_03")+GameContent.PIECE_NAMES[absi(game.board.cells[action.from])]+"。"
			break
		return
