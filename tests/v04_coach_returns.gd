extends SceneTree
const Campaign = preload("res://scripts/core/lost_found_campaign.gd")
const Content = preload("res://scripts/core/lost_found_content.gd")
var errors: Array = []
var checked := 0
func demand(ok: bool,label: String) -> void:
	checked += 1
	if not ok: errors.append(label)
func _initialize() -> void:
	for fixture: String in ["theirs","yours","both"]:
		var origin: BoardState = Campaign.fixture_origin(fixture)
		var board := origin.copy()
		var intent := {"mode":"guided","variant":"first","seed":0,"chapter":"lost_found","fixture":fixture}
		var meta := {"chapter":"lost_found","fixture":fixture,"origin_ply":0,"origin":origin.to_dict()}
		var policy := OpponentPolicy.new()
		var solver := CoachSolver.new(policy)
		var initial_proof := solver.solve(board,intent,500)
		demand(initial_proof.status=="proven" and initial_proof.distance<=2,fixture+" immediate chapter guidance")
		demand(solver.verify_line(board,intent,initial_proof.line),fixture+" chapter guidance replays")
		var history := CoachHistory.new()
		var log := []
		for code: String in Content.CONTINUATIONS[fixture]:
			if board.turn == -1: history.capture(board,log,intent,meta)
			var action := ChessRules.find_action(board,code)
			demand(not action.is_empty(),fixture+" canonical action "+code)
			if action.is_empty(): continue
			if action.kind == "return_pawn":
				demand(not action.has("from"),"return has no fictitious source")
				demand(not CoachSolver.explain(board,action).is_empty(),"return hint explanation")
				var hint := {"status":"proven","move":action,"distance":2,"signature":OpponentPolicy.signature(board,intent)}
				demand(CoachSession._proof_matches(board,[CoachSession.decision_sample(board,intent)],hint),"return matches legal proof action")
				var ai := ChessAI.new()
				ai._priority(board,action)
				ChessAI.teaching_priority(board,action)
			if board.turn == 1: demand(ChessRules.uci(policy.choose(board,intent))==code,fixture+" actual white return")
			board = ChessRules.apply_action(board,action).state
			log.append(code)
			demand(ChessRules.evaluate_outcome(board)!="black_win" or code==Content.CONTINUATIONS[fixture][-1],"no premature return mate")
		demand(ChessRules.evaluate_outcome(board)=="black_win",fixture+" real final mate")
		var normalized := CoachHistory.from_dict(history.to_dict())
		demand(normalized.snapshots.size()==history.snapshots.size(),fixture+" chapter-local history preserved")
		var rebuilt := CoachSession.rebuild_history(history.to_dict(),intent)
		demand(rebuilt.rebuild.trusted,fixture+" chapter-local history rebuilt")
		var changed := origin.copy()
		changed.black_ticket = 1-changed.black_ticket
		demand(OpponentPolicy.signature(changed,intent)!=OpponentPolicy.signature(origin,intent),"ticket belongs in signature")
		var other := intent.duplicate()
		other.fixture = "free"
		demand(OpponentPolicy.signature(origin,other)!=OpponentPolicy.signature(origin,intent),"fixture belongs in signature")
		changed = origin.copy()
		changed.fullmove += 1
		demand(OpponentPolicy.signature(changed,intent)!=OpponentPolicy.signature(origin,intent),"fullmove belongs in signature")
		var polluted := history.to_dict()
		polluted.snapshots[0].meta.origin.black_ticket = 1-int(origin.black_ticket)
		demand(CoachHistory.from_dict(polluted).snapshots.size()<history.snapshots.size(),"invented chapter origin rejected")
	# A ticket still offers material. Do not call this a bare-king position.
	var bare := ChessRules.from_fen("7k/8/8/8/8/8/8/K7 b - - 0 1")
	bare.black_ticket = 1
	bare.repetition = {ChessRules.position_key(bare):1}
	demand(CoachSession.stall_reason(bare,[],{},{}).kind!="bare_king","unused ticket remains an opportunity")
	var report := {"checks":checked,"failures":errors}
	var file := FileAccess.open("res://tests/output/v04_coach_returns.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"  "))
	file.close()
	print(JSON.stringify(report))
	quit(0 if errors.is_empty() else 1)
