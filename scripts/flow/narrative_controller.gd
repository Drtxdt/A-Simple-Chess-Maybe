class_name NarrativeController
extends RefCounted
## The director presents records. Only the shared rules and campaign transaction
## layer may settle a game; all inspection boards are disposable copies.

const Memory = preload("res://scripts/core/encounter_memory.gd")
const Lessons = preload("res://scripts/core/lesson_model.gd")
const DEATH_PHASES := ["death_intro", "death", "death_fail", "revival"]

var game: Node
var panel: Control
var death_snapshot: Dictionary = {}
var pending_loan: Dictionary = {}
var memory_seen: Dictionary = {}
var continue_started: Array = []
var continue_offered: Array = []
var recording_origin: Dictionary = {}
var recording_offset := 0
var skip_continue := false
var mate_source := -1
var seal_turn: Tween
var replay_record: Dictionary = {}
var _verified_record: Dictionary = {}
var replay_state: BoardState
var trial_state: BoardState
var replay_ply := 0
var replay_source := -1
var replay_return: Dictionary = {}
var _animation_token := 0
var _settle_worker: Thread
var _settle_token := 0
var _settle_depth_held := false
var _return_worker: Thread
var _return_job: Dictionary = {}
var _return_cache: Dictionary = {}
var _return_ready := true
var _return_key := ""
var _return_token := 0
var _loan_offer_token := 0
var _return_wait_active := false
var preparation_metrics: Array = []

func _init(target: Node) -> void:
	game = target
	panel = game.get_node_or_null("UI/Root/CoachTable") as Control
	if panel:
		_connect("Replay/Back", func() -> void: replay_step(-1))
		_connect("Replay/Forward", func() -> void: replay_step(1))
		_connect("Replay/Trial", toggle_replay_trial)
		_connect("Replay/Close", close_replay)

func _connect(path: String, callback: Callable) -> void:
	var button := panel.get_node_or_null(path) as Button
	if button and not button.pressed.is_connected(callback): button.pressed.connect(callback)

func _current() -> Dictionary:
	return game.profile.get("campaign", {}).get("current_match", {})

func _persist() -> bool:
	if game.phase == "replay": return false
	return game.queue_game_save() == true if game.has_method("queue_game_save") else game.save_game() == true

func _durable() -> bool:
	return await game.save_game_durable() if game.has_method("save_game_durable") else game.save_game() == true

func _owns_commit(epoch: int, id: String) -> bool:
	return game.generation == epoch and str(_current().get("id", "")) == id

func _rollback_profile(previous: Dictionary) -> void:
	# A camera/accessibility choice made while a disk operation is pending is
	# independent of the transaction being retried.
	previous.settings = game.profile.settings.duplicate(true)
	game.profile = previous

func _preparation_started() -> void:
	_settle_depth_held = true
	if game.get("save_prepare_depth") != null: game.save_prepare_depth += 1

func _preparation_finished() -> void:
	if not _settle_depth_held: return
	_settle_depth_held = false
	if is_instance_valid(game) and game.get("save_prepare_depth") != null: game.save_prepare_depth = maxi(0, game.save_prepare_depth - 1)

func shutdown() -> void:
	_settle_token += 1
	_return_token += 1
	_loan_offer_token += 1
	if _settle_worker != null:
		_settle_worker.wait_to_finish()
		_settle_worker = null
	_preparation_finished()
	if _return_worker != null:
		_return_worker.wait_to_finish()
		_return_worker = null

func _clear_return_cache() -> void:
	_return_token += 1
	_loan_offer_token += 1
	_return_cache = {}
	_return_key = ""
	_return_ready = death_snapshot.is_empty() or death_snapshot.get("returned", false)

func ensure_match() -> Dictionary:
	if _current().is_empty(): begin_match(false, "first")
	# An imported live position remains playable even if its historical log
	# cannot be trusted. Record only the real moves made after this boundary.
	if recording_origin.is_empty() and game.profile.get("session", {}).get("history_trusted", true) == false and game.board != null:
		if SaveStore.valid_board(game.board.to_dict()):
			recording_origin = game.board.to_dict()
			recording_offset = game.move_log.size()
	if game.coach: game.coach.intent = _current().get("intent", {}).duplicate(true)
	return _current().duplicate(true)

func begin_match(repay: bool = false, variant: String = "first") -> Dictionary:
	_settle_token += 1
	game.profile = Memory.begin_match(game.profile, repay, variant)
	if game.coach: game.coach.intent = _current().intent.duplicate(true)
	death_snapshot.clear()
	_clear_return_cache()
	pending_loan.clear()
	mate_source = -1
	recording_origin.clear()
	recording_offset = 0
	return _current().duplicate(true)

func is_ordinary() -> bool:
	if game.board and game.board.court: return game.board.white_box == 1
	# Old imports may start with a plausible move but lack a trustworthy origin.
	if recording_offset != 0 or recording_origin.is_empty() or not OpeningFreedom.is_plain(game.move_log): return false
	return SaveStore.same_state(BoardState.from_dict(recording_origin),OpeningFreedom.plain_opening())

func reset_recording() -> void:
	# Explicit restoration to the canonical checkpoint has its own complete,
	# verifiable opening prefix, even if this attempt began from an old import.
	recording_origin = (ChessRules.court_opening() if game.board.court else Prologue.opening()).to_dict()
	recording_offset = 0

func settle(outcome: String, claimed: bool = false) -> Dictionary:
	var rejected := {"accepted": false, "outcome": "", "repaid": 0, "repay": false}
	if _settle_worker != null: return rejected
	if game.board == null or game.phase not in ["battle", "mate_view", "verdict", "draw", "repayment_done"]: return rejected
	var actual: String = ChessRules.evaluate_outcome(game.board)
	if actual.is_empty() and claimed and ChessRules.can_claim_draw(game.board): actual = "claimed_draw"
	if actual.is_empty() or actual != outcome: return rejected
	ensure_match()
	var repayment: bool = _current().get("repay", false)
	var origin := BoardState.from_dict(recording_origin) if not recording_origin.is_empty() else Prologue.opening()
	var previous_phase: String = game.phase
	var previous_busy: bool = game.busy
	var epoch: int = game.generation
	var id := str(_current().id)
	var token := _settle_token
	var signature := OpponentPolicy.signature(game.board, _current().intent)
	game.busy = true
	_preparation_started()
	# The worker owns these complete immutable snapshots. It cannot touch the
	# live profile, scene, or save queue while replaying a long actual game.
	var snapshot: Dictionary = game.profile.duplicate(true)
	var terminal: BoardState = game.board.copy()
	var log: Array = game.move_log.slice(recording_offset).duplicate(true)
	var thread := Thread.new()
	_settle_worker = thread
	var started := thread.start(func() -> Dictionary:
		var began := Time.get_ticks_usec()
		var prepared := Memory.settle_match(snapshot, terminal, log, origin, claimed)
		prepared["preparation_ms"] = (Time.get_ticks_usec() - began) / 1000.0
		return prepared)
	if started != OK:
		_settle_worker = null
		_preparation_finished()
		game.busy = previous_busy
		return {"accepted": false, "reason": "prepare_failed"}
	while _settle_worker == thread and thread.is_alive(): await game.get_tree().process_frame
	if _settle_worker != thread: return {"accepted": false, "reason": "superseded"}
	var result: Dictionary = thread.wait_to_finish()
	_settle_worker = null
	_preparation_finished()
	if token != _settle_token or not _owns_commit(epoch, id) or game.board == null or signature != OpponentPolicy.signature(game.board, _current().intent):
		return {"accepted": false, "reason": "superseded"}
	preparation_metrics.append({"kind": "settle", "ms": result.get("preparation_ms", 0.0), "plies": log.size()})
	while preparation_metrics.size() > 64: preparation_metrics.pop_front()
	result["repay"] = repayment
	if not result.accepted:
		game.busy = previous_busy
		return result
	var previous_profile: Dictionary = game.profile.duplicate(true)
	# Only these campaign fields belong to settlement. Settings and any other
	# independent live choices made during preparation retain their latest value.
	var updated: Dictionary = game.profile.duplicate(true)
	updated.campaign = result.profile.campaign
	updated.ledger = result.profile.ledger
	if updated.has("seat") and game.get("audience") != null and game.audience.progress(): SeatLedger.keep_loss(updated)
	result.profile = updated
	game.profile = updated
	# The caller can render this terminal directly. A repayment loss never opens
	# the death room and cannot create a new borrowing cycle.
	if repayment and actual != "black_win": game.phase = "repayment_done"
	var saved := await _durable()
	if not _owns_commit(epoch, id): return {"accepted": false, "reason": "superseded"}
	game.busy = previous_busy
	if not saved:
		_rollback_profile(previous_profile)
		game.phase = previous_phase
		return {"accepted": false, "outcome": actual, "repaid": 0, "repay": repayment, "reason": "save_failed"}
	return result

func verdict(fate: String) -> Dictionary:
	if game.phase not in ["mate_view", "verdict"] or game.board == null or ChessRules.evaluate_outcome(game.board) != "black_win": return {"accepted": false}
	var result := Memory.apply_verdict(game.profile, fate)
	if not result.accepted: return result
	var previous_profile: Dictionary = game.profile.duplicate(true)
	var previous_phase: String = game.phase
	var previous_busy: bool = game.busy
	var epoch: int = game.generation
	var id := str(_current().id)
	game.busy = true
	game.profile = result.profile
	game.phase = "departure" if game.get("audience") else "other_continue"
	var saved := await _durable()
	if not _owns_commit(epoch, id): return {"accepted": false, "reason": "superseded"}
	game.busy = previous_busy
	if not saved:
		_rollback_profile(previous_profile)
		game.phase = previous_phase
		return {"accepted": false, "reason": "save_failed"}
	return result

# Retain the captured prop on the rail. Under its base the first hint of
# vermilion is visible before a sentence can explain it. Inspecting the mate
# remains playable throughout. The hand actually takes it at the verdict.
func rook_on_rail() -> void:
	if (not game.board.court and not is_ordinary()) or game.move_log.is_empty() or game.move_log[0] != OpeningFreedom.ROOK_TAKEN: return
	var prop: Node3D = game.get_node_or_null("World/CapturedRook")
	if prop == null: return
	if seal_turn and seal_turn.is_valid(): seal_turn.kill()
	prop.show()
	if game.phase == "battle":
		prop.position = Vector3(1.32,.225,-.22)
		prop.rotation = Vector3.ZERO
		prop.scale = Vector3.ONE*.395
		return
	game.get_node("World/Relic").hide()
	prop.position = Vector3(1.275,.29,.24)
	var facing := Vector3(.78 if not game.profile.settings.overhead else .12,0,PI)
	prop.scale = Vector3.ONE*.56
	if _quick() or game.phase == "verdict":
		prop.rotation = facing
	else:
		seal_turn = prop.create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		seal_turn.tween_property(prop,"rotation",facing,1.1)

func advance_mate() -> bool:
	if game.phase != "mate_view" or ChessRules.evaluate_outcome(game.board) != "black_win": return false
	game.view.clear_preview()
	mate_source = -1
	game.phase = "inventory" if game.get("audience") else "verdict"
	game.show_phase()
	_persist()
	return true

func before_death() -> bool:
	if game.board == null or game.phase != "battle" or ChessRules.evaluate_outcome(game.board) != "white_win": return false
	ensure_match()
	if _current().get("repay", false): return false
	var id := str(_current().get("id", ""))
	if death_snapshot.get("match_id", "") == id: return true
	var coaching: Dictionary = game.coach.to_dict() if game.coach else {}
	var anchor: Dictionary = {}
	if game.coach: anchor = game.coach.history.latest_anchor(game.board, _current().intent)
	death_snapshot = {"match_id": id, "visit_id": "loss-" + id, "board": game.board.to_dict(),
		"move_log": game.move_log.duplicate(true), "coach": coaching, "anchor": anchor,
		"returned": false, "loan_confirmed": false, "court": game.board.court, "ordinary": is_ordinary()}
	_clear_return_cache()
	# latest_anchor has just verified this live history's actual proof. Reusing
	# that result does not reparse thirteen long logs every time a receipt opens.
	_return_cache = {"destination": "anchor", "entry": anchor.duplicate(true)} if not anchor.is_empty() else {"destination": "checkpoint", "entry": {}}
	_return_key = _recovery_key()
	_return_ready = not anchor.is_empty() or not _has_pending_recovery(death_snapshot)
	if not _return_ready: _start_return_validation()
	pending_loan.clear()
	return true

func _return_target() -> Dictionary:
	_finish_return_validation()
	if _return_key != _recovery_key() and not death_snapshot.is_empty(): _return_ready = false
	if _return_ready:
		return _return_cache.duplicate(true) if not _return_cache.is_empty() else {"destination": "checkpoint", "entry": {}}
	_start_return_validation()
	return {"destination": "pending", "entry": {}}

func _recovery_key() -> String:
	return JSON.stringify([_current().get("id", ""), _current().get("intent", {}), death_snapshot.get("visit_id", "")])

static func _return_candidates(snapshot: Dictionary) -> Array:
	var entries: Array = []
	if snapshot.get("anchor", {}) is Dictionary and not snapshot.get("anchor", {}).is_empty(): entries.append(snapshot.anchor)
	var coaching: Variant = snapshot.get("coach", {})
	var history: Variant = coaching.get("history", {}) if coaching is Dictionary else {}
	if history is Dictionary:
		if history.get("snapshots", []) is Array:
			for item: Variant in history.get("snapshots", []):
				if item is Dictionary: entries.append(item)
		for field: String in ["nearest_anchor", "checkpoint"]:
			if history.get(field, {}) is Dictionary and not history.get(field, {}).is_empty(): entries.append(history[field])
	return entries

static func _has_pending_recovery(snapshot: Dictionary) -> bool:
	for entry: Dictionary in _return_candidates(snapshot):
		if entry.get("pending_proof", {}) is Dictionary and entry.get("pending_proof", {}).get("status", "") == "proven": return true
	return false

static func _verify_return_target(snapshot: Dictionary, intent: Dictionary) -> Dictionary:
	var fallback := {"destination": "checkpoint", "entry": {}}
	var raw_board: Variant = snapshot.get("board", {})
	if not raw_board is Dictionary or not SaveStore.valid_board(raw_board): return fallback
	var origin := BoardState.from_dict(raw_board)
	if ChessRules.evaluate_outcome(origin) != "white_win": return fallback
	# A valid proof is not enough: the anchor must be an actual prefix of this
	# recorded defeat, including rights, clocks, repetitions and last move.
	var loss := CoachHistory._normalize({"state": raw_board, "move_log": snapshot.get("move_log", []), "intent": intent, "meta":{"chapter":"court"} if origin.court else {}})
	if loss.is_empty(): return fallback
	var candidates := _return_candidates(snapshot)
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return (a.get("move_log", []).size() if a.get("move_log", []) is Array else -1) > (b.get("move_log", []).size() if b.get("move_log", []) is Array else -1))
	var seen: Dictionary = {}
	var history := CoachHistory.new()
	for raw: Dictionary in candidates:
		if not raw.get("move_log", []) is Array or raw.get("move_log", []).size() >= loss.move_log.size(): continue
		var log: Array = raw.get("move_log", [])
		if loss.move_log.slice(0, log.size()) != log: continue
		var candidate := raw.duplicate(true)
		if candidate.has("pending_proof"): candidate.proof = candidate.pending_proof
		var proof: Variant = candidate.get("proof", {})
		if not proof is Dictionary or proof.get("status", "") != "proven" or not proof.get("line", []) is Array: continue
		var key := JSON.stringify([log, proof.get("line", [])])
		if seen.has(key): continue
		seen[key] = true
		var checked := CoachHistory._normalize(candidate)
		if checked.is_empty() or not history._valid(checked, intent): continue
		return {"destination": "anchor", "entry": history._adapt(checked, intent)}
	return fallback

func _start_return_validation() -> void:
	if _return_worker != null or _return_ready: return
	var snapshot := death_snapshot.duplicate(true)
	var intent: Dictionary = _current().get("intent", {}).duplicate(true)
	_return_job = {"token": _return_token, "key": _recovery_key()}
	_return_worker = Thread.new()
	var started := _return_worker.start(func() -> Dictionary:
		var began := Time.get_ticks_usec()
		var target := _verify_return_target(snapshot, intent)
		target["validation_ms"] = (Time.get_ticks_usec() - began) / 1000.0
		return target)
	if started != OK: _return_worker = null

func _finish_return_validation() -> void:
	if _return_worker == null or _return_worker.is_alive(): return
	var target: Dictionary = _return_worker.wait_to_finish()
	_return_worker = null
	if int(_return_job.token) != _return_token or _return_job.key != _recovery_key(): return
	_return_cache = target
	_return_key = _return_job.key
	_return_ready = true
	preparation_metrics.append({"kind": "recovery", "ms": target.get("validation_ms", 0.0)})
	while preparation_metrics.size() > 64: preparation_metrics.pop_front()

func recovery_target() -> Dictionary:
	var token := _return_token
	var target := _return_target()
	while target.destination == "pending":
		if _return_worker == null: return {"destination": "pending", "entry": {}}
		await game.get_tree().process_frame
		if token != _return_token: return {"destination": "pending", "entry": {}}
		target = _return_target()
	return target

func _offer_when_ready(token: int, id: String) -> void:
	var target := await recovery_target()
	if token != _loan_offer_token or str(_current().get("id", "")) != id or game.get("closing") == true: return
	if target.destination != "pending": offer_debt()

func offer_debt() -> Dictionary:
	if game.busy or game.phase not in DEATH_PHASES or game.phase == "revival": return {}
	if _current().is_empty(): return {}
	if _current().get("repay", false) or death_snapshot.get("returned", false): return {}
	var target := _return_target()
	if target.destination == "pending":
		_loan_offer_token += 1
		game.show_modal(CourtText.line("speakers.death"), CourtText.line("death.offer_debt_01"), [[CourtText.line("death.offer_debt_02"), cancel_debt]])
		call_deferred("_offer_when_ready", _loan_offer_token, str(_current().id))
		return {"pending": true}
	var visit := str(death_snapshot.get("visit_id", "loss-" + str(_current().id)))
	pending_loan = Memory.prepare_loan(game.profile, visit, target.destination)
	if not pending_loan.is_empty() and target.destination == "checkpoint" and (death_snapshot.get("ordinary",false) or death_snapshot.get("court",false)):
		pending_loan.text = CourtText.line("death.offer_debt_03")
	if pending_loan.is_empty(): return {}
	var receipt := CourtText.line("death.offer_debt_04")
	var lost: Array = death_snapshot.get("move_log",[])
	var cut: int = target.entry.get("move_log",[]).size() if target.destination == "anchor" else (0 if death_snapshot.get("ordinary",false) or death_snapshot.get("court",false) else Prologue.COUNTER.size())
	if cut + 1 < lost.size():
		receipt += CourtText.line("death.offer_debt_05") % [lost[cut],lost[cut+1]]
		if cut + 2 < lost.size(): receipt += CourtText.line("death.offer_debt_06") % (lost.size()-cut)
		receipt += "。"
	receipt += CourtText.line("death.offer_debt_07") % int(game.profile.ledger.debts)
	game.show_modal(CourtText.line("speakers.death"), receipt, [
		[pending_loan.text, confirm_debt], [CourtText.line("death.offer_debt_02"), cancel_debt]])
	return pending_loan.duplicate(true)

func cancel_debt() -> void:
	# Preparing and declining a receipt are intentionally not saved.
	_loan_offer_token += 1
	pending_loan.clear()
	game.hide_modal()
	game.paused = false
	game.get_tree().paused = false
	game.show_phase()
	game._refresh_controls()
	refresh()

func confirm_debt() -> Dictionary:
	var rejected := {"accepted": false}
	if pending_loan.is_empty() or game.phase not in DEATH_PHASES: return rejected
	var receipt := pending_loan.duplicate(true)
	var result := Memory.confirm_loan(game.profile, receipt)
	if not result.accepted: return result
	var previous_profile: Dictionary = game.profile.duplicate(true)
	var previous_snapshot := death_snapshot.duplicate(true)
	var previous_busy: bool = game.busy
	var epoch: int = game.generation
	var id := str(_current().id)
	game.busy = true
	game.profile = result.profile
	death_snapshot["loan_confirmed"] = true
	death_snapshot["visit_id"] = receipt.visit_id
	death_snapshot["match_id"] = receipt.match_id
	death_snapshot["returned"] = false
	pending_loan.clear()
	# Commit the receipt before any animation or board replacement. A resumed
	# death visit can complete the already-paid return without borrowing again.
	var saved := await _durable()
	if not _owns_commit(epoch, id): return {"accepted": false, "reason": "superseded"}
	game.busy = previous_busy
	if not saved:
		_rollback_profile(previous_profile)
		death_snapshot = previous_snapshot
		pending_loan = receipt
		return {"accepted": false, "reason": "save_failed"}
	result["returned"] = false if game.get("closing") == true else await return_from_death()
	return result

func return_from_death() -> bool:
	if _return_wait_active: return false
	if game.phase not in DEATH_PHASES or _current().get("repay", false) or death_snapshot.get("returned", false): return false
	var won: bool = game.phase in ["death", "revival"] and game.board != null and ChessRules.evaluate_outcome(game.board) == "black_win"
	var receipt_id := str(_current().get("id", "")) + "/" + str(death_snapshot.get("visit_id", ""))
	var paid: bool = death_snapshot.get("loan_confirmed", false) and game.profile.campaign.loan_receipts.has(receipt_id)
	if not won and not paid: return false
	var recovery_epoch: int = game.generation
	var recovery_id := str(_current().get("id", ""))
	var recovery_busy: bool = game.busy
	_return_wait_active = true
	game.busy = true
	var target := await recovery_target()
	_return_wait_active = false
	if not _owns_commit(recovery_epoch, recovery_id) or game.get("closing") == true: return false
	game.busy = recovery_busy
	if target.destination == "pending" or game.phase not in DEATH_PHASES: return false
	var coaching: Dictionary = death_snapshot.get("coach", {}).duplicate(true)
	var previous_id := str(_current().get("id", ""))
	var new_profile := Memory.begin_attempt(game.profile)
	if new_profile.get("seat",{}).get("pending",{}).get("id")==previous_id:
		if not SeatLedger.return_from_death(new_profile,previous_id): return false
	if new_profile.campaign.current_match.get("id", "") == _current().get("id", ""): return false
	var previous := {"profile": game.profile.duplicate(true), "board": game.board.copy(), "move_log": game.move_log.duplicate(),
		"phase": game.phase, "theme": game.theme_name, "evasions": game.campaign_evasions, "generation": game.generation,
		"coach": game.coach.to_dict() if game.coach else {}, "narrative": to_dict(), "busy": game.busy}
	game.profile = new_profile
	if memory_seen.has(previous_id): memory_seen[_current().id] = memory_seen[previous_id]
	recording_origin.clear()
	recording_offset = 0
	game.generation += 1
	var epoch: int = game.generation
	var id := str(_current().id)
	game.busy = true
	game.paused = false
	game.get_tree().paused = false
	game.in_menu = false
	game.hide_modal()
	if game.coach:
		game.coach.restore(coaching)
		game.coach.intent = _current().intent.duplicate(true)
	if target.destination == "anchor":
		var entry: Dictionary = target.entry
		if game.coach: game.coach.history.restore(entry)
		game.board = BoardState.from_dict(entry.state)
		game.move_log = entry.move_log.duplicate()
		game.campaign_evasions = int(entry.get("meta", {}).get("evasions", 0))
	elif death_snapshot.get("ordinary",false) or death_snapshot.get("court",false):
		game.board = ChessRules.court_opening() if death_snapshot.get("court",false) else Prologue.opening()
		game.move_log = []
		game.campaign_evasions = 0
		if game.coach:
			game.coach.reset()
			game.coach.intent = _current().intent.duplicate(true)
	else:
		game.board = Prologue.checkpoint()
		game.move_log = Prologue.COUNTER.duplicate()
		game.campaign_evasions = 0
	game.profile.ledger.retries = int(game.profile.ledger.retries) + 1
	death_snapshot["returned"] = true
	game.phase = "opening" if game.move_log.is_empty() else "battle"
	var plain: bool = bool(death_snapshot.get("ordinary",false)) and not game.move_log.is_empty()
	game.theme_name = "hall" if plain or game.phase == "opening" else "ink"
	if game.board.court:
		game.theme_name = "hall" if game.board.white_box == 1 else "ink"
		recording_origin = ChessRules.court_opening().to_dict()
	elif plain: recording_origin = OpeningFreedom.plain_opening().to_dict()
	var saved := await _durable()
	if not _owns_commit(epoch, id): return false
	if not saved:
		_rollback_profile(previous.profile)
		game.board = previous.board
		game.move_log = previous.move_log
		game.phase = "revival" if paid else previous.phase
		game.campaign_evasions = previous.evasions
		# Epochs remain monotonic even when the proposed return is rolled back.
		# Otherwise later saves of the restored death room would be stale writes.
		game.busy = previous.busy
		if game.coach: game.coach.restore(previous.coach)
		restore(previous.narrative)
		game.set_theme(previous.theme)
		game.view.present(game.board)
		game.show_phase()
		return false
	game.busy = false
	if game.get("closing") == true: return true
	game.set_theme(game.theme_name)
	game.view.present(game.board)
	game.show_phase()
	game.say(CourtText.line("speakers.father"), CourtText.line("archive.return_from_death_01"))
	return true

func _fate() -> String:
	return str(_current().get("verdict", game.profile.get("fate", "")))

func play_other_continue(fate: String = "") -> void:
	if game.get("closing") == true: return
	var id := str(_current().get("id", ""))
	var settlement: Dictionary = game.profile.campaign.settlements.get(id, {})
	if settlement.get("outcome", "") != "black_win" or settlement.get("verdict", "").is_empty(): return
	if fate.is_empty(): fate = str(settlement.verdict)
	if fate != settlement.verdict: return
	if id in continue_offered:
		offer_rematch()
		return
	if game.busy: return
	_animation_token += 1
	var token := _animation_token
	var generation: int = game.generation
	var previous_started := continue_started.duplicate()
	if id not in continue_started: continue_started.append(id)
	while continue_started.size() > 32: continue_started.pop_front()
	skip_continue = false
	game.phase = "other_continue"
	game.busy = true
	game.in_menu = false
	game.hide_modal()
	# Persist a resumable presentation stage; closing the game cannot undo fate.
	if not _persist():
		continue_started = previous_started
		game.busy = false
		return
	var actor := game.get_node_or_null("World/Opponent")
	var camera := game.get_node_or_null("World/Camera") as Camera3D
	var camera_position := camera.position if camera else Vector3.ZERO
	var lift: Tween
	var motion: Tween
	if actor:
		actor.visible = true
		# Keep the player in the opposite chair. The slip rests just beyond the board.
		actor.position = Vector3(0, -.05, -1.65)
		actor.rotation.y = 0.0
		actor.show_continue(true, fate == "execute")
	if actor and is_ordinary() and not game.move_log.is_empty() and game.move_log[0] == "e4b7":
		await _show_captured_rook(actor,token,generation)
		if _interrupted(token,generation):
			_abort_continue(token,lift,motion,camera,camera_position)
			return
	game.say(CourtText.line("speakers.herald"), CourtText.line("archive.play_other_continue_01"))
	_label("UI/Root/Header/Status", "")
	_visible("UI/Root/Dialogue", true)
	_visible("UI/Root/BottomActions", continue_started.size() >= 3)
	var next_button := game.get_node_or_null("UI/Root/BottomActions/Next") as Button
	if next_button and continue_started.size() >= 3:
		next_button.text = CourtText.line("archive.play_other_continue_02")
		next_button.disabled = false
	if camera and not _quick():
		lift = game.get_node("World").create_tween()
		lift.tween_property(camera, "position", camera_position + Vector3(0, .48, -.18), .65)
	await _beat(1.25, token, generation)
	if _interrupted(token, generation):
		_abort_continue(token, lift, motion, camera, camera_position)
		return
	if actor:
		motion = actor.play_memory("continue", .08 if _quick() else 1.85)
		while motion and motion.is_valid() and motion.is_running() and not skip_continue:
			await game.get_tree().process_frame
			if _interrupted(token, generation):
				_abort_continue(token, lift, motion, camera, camera_position)
				return
		if skip_continue: actor.cancel_performance()
		actor.set_impression(true)
	game.say(CourtText.line("speakers.death"), CourtText.line("archive.play_other_continue_03") if int(game.profile.ledger.debts) > 0 else CourtText.line("archive.play_other_continue_04"))
	var record: Dictionary = game.profile.campaign.get("last_record", {})
	if _trusted_record(record):
		var floor_ply := 2 if record.moves.slice(0, 2) == Prologue.COUNTER else 0
		# Only the last few moves turn back. Never make a long game play backwards in full.
		for ply in range(record.states.size() - 2, maxi(floor_ply,record.states.size()-6) - 1, -1):
			if skip_continue: break
			var frame := Memory.replay(record, ply)
			if frame.get("ok", false):
				game.view.present(frame.state)
				var code := str(record.moves[ply])
				var source := ChessRules.square(code.substr(0, 2))
				var destination := ChessRules.square(code.substr(2, 2))
				game.view.line(destination, source, Color(.50, .43, .31, .7))
			await _beat(.32, token, generation)
			if _interrupted(token, generation):
				_abort_continue(token, lift, motion, camera, camera_position)
				return
	await _beat(1.45, token, generation)
	if _interrupted(token, generation):
		_abort_continue(token, lift, motion, camera, camera_position)
		return
	if camera: camera.position = camera_position
	game.busy = false
	if id not in continue_offered: continue_offered.append(id)
	while continue_offered.size() > 32: continue_offered.pop_front()
	offer_rematch()

func _show_captured_rook(actor: OpponentActor, token: int, generation: int) -> void:
	# The captured rook is a table prop, never a second board piece or a new right.
	var prop: Node3D = game.get_node("World/CapturedRook")
	game.get_node("World/Relic").hide()
	prop.position = Vector3(1.32,.265,.24)
	prop.scale = Vector3.ONE*.55
	prop.rotation = Vector3.ZERO
	prop.show()
	var destination := Vector3(1.04,.76,.26)
	var motion := actor.perform_move(prop.global_position,destination,1.5,Vector3.INF,.16)
	# Pinch the side so the fingers do not hide the small seal on the base.
	actor.carry_offset = Vector3(.17,.018,-.01)
	actor.from_point = prop.global_position+actor.carry_offset
	actor.to_point = destination+actor.carry_offset
	motion.pause()
	var elapsed := 0.0
	var duration := .01 if _quick() else 1.5
	while elapsed < duration:
		await game.get_tree().process_frame
		if _interrupted(token,generation): return
		if game.paused: continue
		elapsed += game.get_process_delta_time()
		actor.progress = minf(.72,elapsed/duration*.72)
		if actor.progress >= .34: prop.global_position = actor.carried_position()
	prop.global_position = destination
	actor.progress = .72
	elapsed = 0.0
	duration = .01 if _quick() else .75
	while elapsed < duration:
		await game.get_tree().process_frame
		if _interrupted(token,generation): return
		if game.paused: continue
		elapsed += game.get_process_delta_time()
		prop.rotation.z = smoothstep(0.0,1.0,minf(elapsed/duration,1.0))*PI
		prop.rotation.x = smoothstep(0.0,1.0,minf(elapsed/duration,1.0))*(.16 if game.profile.settings.overhead else .90)
	game.say(CourtText.line("speakers.guest"),CourtText.line("archive.show_captured_rook_01"))
	await _beat(1.6,token,generation)
	if _interrupted(token,generation): return
	actor.cancel_performance()
	prop.hide()

func _abort_continue(token: int, lift: Tween, motion: Tween, camera: Camera3D, camera_position: Vector3) -> void:
	if lift and lift.is_valid(): lift.kill()
	if motion and motion.is_valid(): motion.kill()
	# A new game may already own the shared actor and camera. Never clean up a
	# later presentation or move from an obsolete coroutine.
	if token != _animation_token or game.phase != "other_continue": return
	game.get_node("World/CapturedRook").hide()
	game.busy = false
	var actor := game.get_node_or_null("World/Opponent")
	if actor: actor.cancel_performance()
	if camera: camera.position = camera_position
	game.view.present(game.board)

func _quick() -> bool:
	return game.qa_mode or bool(game.profile.get("settings", {}).get("reduced_motion", false))

func _interrupted(token: int, generation: int) -> bool:
	return token != _animation_token or generation != game.generation or game.in_menu or game.phase != "other_continue"

func _beat(seconds: float, token: int, generation: int) -> void:
	var elapsed := 0.0
	var last := Time.get_ticks_msec()
	while elapsed < (.01 if _quick() else seconds) and not skip_continue:
		await game.get_tree().process_frame
		if _interrupted(token, generation): return
		var now := Time.get_ticks_msec()
		if not game.paused: elapsed += (now - last) / 1000.0
		last = now

func skip_other_continue() -> bool:
	if game.phase != "other_continue" or continue_started.size() < 3: return false
	skip_continue = true
	return true

func offer_rematch() -> void:
	game.phase = "rematch_offer"
	game.busy = false
	game.hide_modal()
	var options: Array = [[CourtText.line("archive.offer_rematch_01"), func() -> void: start_rematch(false)]]
	if int(game.profile.ledger.debts) > 0: options.append([CourtText.line("archive.offer_rematch_02"), func() -> void: start_rematch(true)])
	options.append([CourtText.line("archive.offer_rematch_03"), func() -> void: open_replay()])
	options.append([CourtText.line("archive.offer_rematch_04"), decline_rematch])
	var eligible: bool = game.get("counter") != null and game.counter.eligible()
	if eligible: options.insert(0,[CourtText.line("archive.offer_rematch_05"),game.counter.collect_pawn])
	var plain := is_ordinary()
	if not plain:
		options.insert(1,[CourtText.line("archive.offer_rematch_06"), func() -> void: start_rematch(false,true)])
	var line := CourtText.line("archive.offer_rematch_07") if plain else CourtText.line("archive.offer_rematch_08")
	if bool(game.profile.get("settings",{}).get("reduced_motion",false)):
		line = CourtText.line("archive.offer_rematch_09")
	game.show_modal(CourtText.line("archive.offer_rematch_10"), CourtText.line("archive.offer_rematch_11") if eligible else line, options)
	if eligible:
		game.position_modal_side()
		game.scrim.color = Color(.01,.018,.024,.16)
		game.counter.offer_pawn()
	_persist()
	refresh()

func decline_rematch() -> void:
	_animation_token += 1
	game.busy = false
	game.phase = "epilogue"
	_persist()
	game.show_main_menu()

func start_rematch(repay: bool = false, from_start: bool = false) -> bool:
	if game.busy or game.phase == "replay": return false
	if repay and int(game.profile.ledger.debts) <= 0: return false
	_animation_token += 1
	game.generation += 1
	game.paused = false
	game.get_tree().paused = false
	game.in_menu = false
	game.hide_modal()
	if game.coach: game.coach.reset()
	var reopen := from_start or is_ordinary()
	begin_match(repay, "auto")
	game.board = Prologue.opening() if reopen else Prologue.checkpoint()
	game.move_log = [] if reopen else Prologue.COUNTER.duplicate()
	game.campaign_evasions = 0
	game.phase = "opening" if reopen else "battle"
	var actor := game.get_node_or_null("World/Opponent")
	if actor: actor.show_continue(false)
	game.set_theme("hall" if reopen else "ink")
	game.view.present(game.board)
	game.show_phase()
	_persist()
	return true

func old_rook_reply(change: Dictionary) -> bool:
	return change.get("old_move","") == "g4f5" and change.get("new_move","") == "g4h4"

func memory_for(action: Dictionary) -> Dictionary:
	if game.phase != "battle" or game.board == null or game.board.turn != 1: return {}
	if not action.has("from") or not action.has("to"): return {}
	var id := str(_current().get("id", ""))
	if id.is_empty() or memory_seen.has(id): return {}
	var change := Memory.memory_change(game.board, _current().get("intent", {}))
	if change.is_empty() or ChessRules.uci(action) != change.new_move: return {}
	var previous := ChessRules.find_action(game.board, change.old_move)
	if previous.is_empty(): return {}
	memory_seen[id] = change.record_hash
	while memory_seen.size() > 32: memory_seen.erase(memory_seen.keys()[0])
	change["old_action"] = previous
	change["old_target"] = previous.to
	game.say(CourtText.line("speakers.guest"), CourtText.line("archive.memory_for_01"))
	if old_rook_reply(change):
		game.view.marker(ChessRules.square("a2"),Color(.82,.65,.34),true)
		game.view.dashed(ChessRules.square("a2"),ChessRules.square("f2"),Color(.74,.56,.29,.7))
		game.get_node("World/Opponent").look_at_square(game.view.to_global(BoardView.point(ChessRules.square("a2"))),.84)
	_persist()
	return change

func inspect_mate(square: int) -> Dictionary:
	if game.phase != "mate_view" or game.board == null or ChessRules.evaluate_outcome(game.board) != "black_win": return {}
	var report := Lessons.mate_report(game.board)
	if square < 0 or square >= 64: return report
	game.view.clear_preview()
	game.view.highlight(-1, [])
	if mate_source >= 0 and square != mate_source:
		for action: Dictionary in ChessRules.pseudo_actions(game.board, mate_source):
			if int(action.to) != square: continue
			var trial := Lessons.trial_defence(game.board, action)
			if trial.is_empty(): continue
			game.view.show_preview(trial.state, action, {})
			var king: int = trial.state.cells.find(ChessRules.KING)
			for guard: int in trial.guards: game.view.danger(guard, king)
			var reason := CourtText.line("death.inspect_mate_01")
			if mate_source == int(report.king) and not trial.guards.is_empty():
				reason = CourtText.line("death.inspect_mate_02") % GameContent.PIECE_NAMES[absi(trial.state.cells[int(trial.guards[0])])]
			game.say(CourtText.line("speakers.herald"), reason)
			trial["report"] = report
			trial["action"] = action
			return trial
	if square == int(report.king):
		mate_source = square
		game.view.marker(square, Color(.65, .45, .22), true)
		for escape: Dictionary in report.escapes: game.view.marker(escape.square, Color(.66, .31, .18, .75), true, .65)
		for source: int in report.attackers: game.view.danger(source, square)
		game.say(CourtText.line("speakers.herald"), CourtText.line("death.inspect_mate_03"))
	elif square in report.attackers:
		mate_source = -1
		game.view.danger(square, report.king)
		for guard: int in ChessRules.attackers(game.board, square, -1): game.view.line(guard, square, Color(.30, .51, .39))
		game.say(CourtText.line("speakers.herald"), CourtText.line("death.inspect_mate_04"))
	elif game.board.cells[square] > 0:
		mate_source = square
		game.view.highlight(square, ChessRules.pseudo_actions(game.board, square))
		game.say(CourtText.line("speakers.herald"), CourtText.line("death.inspect_mate_05"))
	else:
		for escape: Dictionary in report.escapes:
			if int(escape.square) != square: continue
			for guard: int in escape.guards: game.view.danger(guard, square)
			game.say(CourtText.line("speakers.herald"), escape.reason)
			return escape.duplicate(true)
	return report

func _trusted_record(record: Dictionary) -> bool:
	# Reopening the same offer refreshes several panels in one frame.
	# Reuse only an exact deep copy, never a hash supplied by a caller.
	if record.is_empty(): return false
	if record == _verified_record: return true
	if record.get("hash", "") != Memory.record_hash(record): return false
	if not record.get("moves", []) is Array or not record.get("states", []) is Array: return false
	var start := BoardState.from_dict(record.get("start", {}))
	var final := BoardState.from_dict(record.get("final", {}))
	if start == null or final == null: return false
	var verified := Memory.make_record(start, record.moves, final, record.get("intent", {}))
	if verified.is_empty(): return false
	if JSON.parse_string(JSON.stringify(verified.states)) != JSON.parse_string(JSON.stringify(record.states)): return false
	_verified_record = record.duplicate(true)
	return true

func open_replay(record: Dictionary = {}) -> bool:
	if game.busy or game.phase == "replay": return false
	if record.is_empty(): record = game.profile.campaign.get("last_record", {})
	if not _trusted_record(record):
		game.toast(CourtText.line("death.open_replay_01"))
		return false
	replay_return = {"phase": game.phase, "theme": game.theme_name, "in_menu": game.in_menu, "paused": game.paused}
	replay_record = record.duplicate(true)
	replay_ply = 0
	replay_source = -1
	trial_state = null
	game.generation += 1
	game.hide_modal()
	game.paused = false
	game.get_tree().paused = false
	game.in_menu = false
	game.phase = "replay"
	game.clear_selection()
	game.show_phase()
	_render_replay()
	return true

func replay_step(delta: int) -> bool:
	if game.phase != "replay" or replay_record.is_empty(): return false
	trial_state = null
	replay_source = -1
	replay_ply = clampi(replay_ply + delta, 0, replay_record.states.size() - 1)
	_render_replay()
	return true

func toggle_replay_trial() -> void:
	if game.phase != "replay" or replay_state == null: return
	if trial_state != null:
		trial_state = null
	elif ChessRules.evaluate_outcome(replay_state).is_empty():
		trial_state = replay_state.copy()
	else:
		game.toast(CourtText.line("death.toggle_replay_trial_01"))
	replay_source = -1
	_render_replay()

func replay_return_pawn() -> void:
	if game.phase != "replay" or trial_state == null: return
	var choices := ChessRules.legal_actions(trial_state).filter(func(a:Dictionary)->bool: return a.get("kind","") == "return_pawn")
	if choices.is_empty(): return
	replay_source = -2
	game.view.highlight(-1,choices)
	game.say(CourtText.line("speakers.trial"),CourtText.line("cases.select_return_03"))

func replay_click(square: int) -> Dictionary:
	if game.phase != "replay" or square < 0 or square >= 64 or replay_state == null: return {}
	var shown: BoardState = trial_state if trial_state != null else replay_state
	if trial_state == null:
		var info := Lessons.inspect_piece(shown, square)
		if not info.is_empty(): game.say(info.name, info.rule)
		return info
	if replay_source == -2:
		var drop := ChessRules.find_action(shown,"P@"+ChessRules.coord(square))
		if not drop.is_empty(): return replay_apply(drop)
		replay_source = -1
	if replay_source >= 0:
		var choices: Array = ChessRules.legal_actions(shown).filter(func(action: Dictionary) -> bool: return int(action.get("from",-1)) == replay_source and action.to == square)
		if choices.size() == 1: return replay_apply(choices[0])
		if choices.size() > 1:
			var options: Array = []
			for action: Dictionary in choices:
				var choice := action.duplicate(true)
				var text := CourtText.line("death.replay_click_01") if action.get("kind", "") == "cannon" else CourtText.line("death.replay_click_02")
				if action.get("kind","") == "horse": text = CourtText.line("menu.update_piece_text_03")
				if int(action.get("promotion", 0)) > 0: text = CourtText.line("death.replay_click_03") + str(GameContent.PIECE_NAMES[int(action.promotion)])
				options.append([text, func() -> void: game.hide_modal(); replay_apply(choice)])
			options.append([CourtText.line("death.replay_click_04"), func() -> void: game.hide_modal()])
			game.show_modal(CourtText.line("speakers.trial"), CourtText.line("death.replay_click_05"), options)
			return {"choices": choices}
	if shown.cells[square] * shown.turn > 0:
		replay_source = square
		var actions: Array = ChessRules.legal_actions(shown).filter(func(action: Dictionary) -> bool: return int(action.get("from",-1)) == square)
		game.view.highlight(square, actions)
		return {"selected": square, "moves": actions}
	game.toast(CourtText.line("death.replay_click_06"))
	return {}

func replay_apply(action: Dictionary) -> Dictionary:
	if game.phase != "replay" or trial_state == null: return {"ok": false}
	var result := ChessRules.apply_action(trial_state, action)
	if not result.ok: return result
	trial_state = result.state
	replay_source = -1
	_render_replay()
	var terminal := ChessRules.evaluate_outcome(trial_state)
	if not terminal.is_empty(): game.say(CourtText.line("speakers.trial"), CourtText.line("death.replay_apply_01"))
	return {"ok": true, "state": trial_state.copy(), "outcome": terminal, "readonly": true}

func _render_replay() -> void:
	var frame := Memory.replay(replay_record, replay_ply)
	if not frame.get("ok", false): return
	replay_state = frame.state
	game.view.present(trial_state if trial_state != null else replay_state)
	if game.get("audience"):
		game.rule_label.text = CourtText.line("death.try_return") if trial_state and ChessRules.ticket(trial_state,trial_state.turn) else CourtText.line("menu.update_piece_text_14")
	_label("UI/Root/Header/Status", CourtText.line("death.render_replay_01") % [replay_ply, frame.total])
	game.say(CourtText.line("speakers.trial") if trial_state != null else CourtText.line("speakers.replay"), CourtText.line("death.render_replay_02") if trial_state != null else CourtText.line("death.render_replay_03"))
	refresh()

func close_replay() -> void:
	if game.phase != "replay" or replay_return.is_empty(): return
	var previous := replay_return.duplicate(true)
	replay_record.clear()
	replay_return.clear()
	replay_state = null
	trial_state = null
	replay_source = -1
	game.phase = previous.phase
	game.in_menu = false
	game.set_theme(previous.theme)
	game.view.present(game.board)
	game.show_phase()
	game.paused = previous.paused
	game.get_tree().paused = previous.paused
	if game.get("audience") and game.audience.study == "record":
		game.audience.book.ply = replay_ply
		game.audience.leave_study()
	elif previous.in_menu: game.show_main_menu()
	elif previous.phase == "rematch_offer": offer_rematch()
	elif game.phase == "battle" and game.board.turn == 1 and not game.paused: game.start_opponent()
	refresh()

func _label(path: String, text: String) -> void:
	var label := game.get_node_or_null(path) as Label
	if label: label.text = text

func _visible(path: String, show: bool) -> void:
	var node := game.get_node_or_null(path) as CanvasItem
	if node: node.visible = show

func refresh() -> void:
	if not game.get("audience") and game.phase in ["rematch_offer", "other_continue"] and not _fate().is_empty():
		var actor := game.get_node_or_null("World/Opponent")
		if actor:
			actor.visible = true
			actor.show_continue(true, _fate() == "execute")
			if game.phase == "rematch_offer": actor.set_impression(true)
		if game.phase == "rematch_offer":
			var record: Dictionary = game.profile.campaign.get("last_record", {})
			if _trusted_record(record):
				var floor_ply := 2 if record.moves.slice(0, 2) == Prologue.COUNTER else 0
				game.view.present(BoardState.from_dict(record.states[floor_ply]))
	if panel:
		var replaying: bool = game.phase == "replay" and not game.in_menu and not game.modal_open
		panel.get_node("Replay").visible = replaying
		if replaying:
			panel.show()
			for path: String in ["Tools", "Recovery", "Preview", "Hint"]: panel.get_node(path).hide()
			panel.get_node("Replay/Back").disabled = replay_ply <= 0
			panel.get_node("Replay/Forward").disabled = replay_record.is_empty() or replay_ply >= replay_record.get("states", []).size() - 1
			panel.get_node("Replay/Trial").text = CourtText.line("death.refresh_01") if trial_state != null else CourtText.line("death.refresh_02")
	if game.phase == "mate_view":
		_label("UI/Root/Header/Status", CourtText.line("interface.mate"))
		_visible("UI/Root/Side", true)
		_visible("UI/Root/Dialogue", true)
		_visible("UI/Root/BottomActions", true)
		var next := game.get_node_or_null("UI/Root/BottomActions/Next") as Button
		if next: next.text = CourtText.line("death.refresh_03") if game.get("audience") else CourtText.line("interface.verdict")

func to_dict() -> Dictionary:
	# Replay, trial boards and unconfirmed receipts never enter the save.
	return {"death_snapshot": death_snapshot.duplicate(true), "memory_seen": memory_seen.duplicate(true),
		"continue_started": continue_started.duplicate(), "continue_offered": continue_offered.duplicate(),
		"recording_origin": recording_origin.duplicate(true), "recording_offset": recording_offset}

func restore(data: Dictionary) -> void:
	_animation_token += 1
	_settle_token += 1
	var actor := game.get_node_or_null("World/Opponent")
	if actor: actor.show_continue(false)
	pending_loan.clear()
	death_snapshot = data.get("death_snapshot", {}).duplicate(true) if data.get("death_snapshot", {}) is Dictionary else {}
	if not death_snapshot.is_empty() and not death_snapshot.get("returned", false):
		var board := BoardState.from_dict(death_snapshot.get("board", {}))
		if board != null and (not SaveStore.valid_board(board.to_dict()) or ChessRules.evaluate_outcome(board) != "white_win"): death_snapshot.clear()
	_clear_return_cache()
	if not _return_ready: _start_return_validation()
	memory_seen = data.get("memory_seen", {}).duplicate(true) if data.get("memory_seen", {}) is Dictionary else {}
	continue_started = data.get("continue_started", []).duplicate() if data.get("continue_started", []) is Array else []
	continue_offered = data.get("continue_offered", []).duplicate() if data.get("continue_offered", []) is Array else []
	recording_origin = data.get("recording_origin", {}).duplicate(true) if data.get("recording_origin", {}) is Dictionary else {}
	if not recording_origin.is_empty() and not SaveStore.valid_board(recording_origin): recording_origin.clear()
	recording_offset = maxi(0, int(data.get("recording_offset", 0))) if not recording_origin.is_empty() else 0
	if game.phase == "other_continue": game.phase = "rematch_offer"
	if game.phase == "replay": game.phase = "battle"
	if game.phase in DEATH_PHASES and death_snapshot.get("loan_confirmed", false) and not death_snapshot.get("returned", false):
		var receipt_id := str(_current().get("id", "")) + "/" + str(death_snapshot.get("visit_id", ""))
		if game.profile.campaign.loan_receipts.has(receipt_id): game.phase = "revival"
