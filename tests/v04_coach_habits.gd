extends SceneTree
## Programmed player habits, not a claim about human completion rates.
const HABITS := ["refuse_all","one_hint","capture_only","check_only","king_only","convert_repeatedly","same_piece","manual_trials"]
var policy := OpponentPolicy.new()
var solver := CoachSolver.new(policy)
var intent := {"mode":"guided","variant":"first","seed":0}
var errors := []
var rng := RandomNumberGenerator.new()

func _initialize() -> void:
	rng.seed = 604021
	var games := []
	var summary := {}
	for habit: String in HABITS:
		var totals := {"games":0,"total_black_decisions":0,"worst_black_decisions":0,"repeated_positions":0,"hints":0,"trials":0,"voluntary_draws":0,"rewinds":0,"outcomes":{}}
		var first_uses := []
		for evasion: String in ["h2g1","h2g2","h2g3","f7h6"]:
			var game := _game(habit,evasion)
			games.append(game)
			totals.games += 1
			totals.total_black_decisions += game.decisions
			totals.worst_black_decisions = maxi(totals.worst_black_decisions,game.decisions)
			for field: String in ["repeated_positions","hints","trials","voluntary_draws"]: totals[field] += int(game[field])
			totals.outcomes[game.outcome] = int(totals.outcomes.get(game.outcome,0))+1
			totals["mean_black_decisions"] = float(totals.total_black_decisions)/float(totals.games)
			if game.first_own_conversion_decision > 0: first_uses.append(game.first_own_conversion_decision)
		totals["first_own_conversion_decisions"] = first_uses
		totals["never_converted"] = totals.games - first_uses.size()
		totals["voluntary_draw_rate"] = float(totals.voluntary_draws)/float(totals.games)
		totals["rewind_rate"] = float(totals.rewinds)/float(totals.games)
		summary[habit] = totals
		print("habit ",habit," ",JSON.stringify(totals))
	var report := {"scope":"32 deterministic scripted games. The cannon has already appeared after the first real player choice Qh7. Counts and conversion indices start after the assigned check evasion. Each game is capped at 40 further decisions. Use the named category when available and any legal move otherwise. No recovery accepted, no claim about humans.",
		"seed":604021,"summary":summary,"games":games,"failures":errors}
	var file := FileAccess.open("res://tests/output/v04_coach_habits.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(report))
	file.close()
	print(JSON.stringify({"games":games.size(),"failures":errors}))
	quit(0 if errors.is_empty() else 1)

func _game(habit: String,evasion: String) -> Dictionary:
	var board := Prologue.checkpoint()
	var game := {"habit":habit,"evasion":evasion,"initial":board.to_dict(),"intent":intent,"steps":[],"decisions":0,"hints":0,"trials":0,
		"repeated_positions":0,"voluntary_draws":0,"rewinds":0,"first_visible_cannon_decision":0,"first_own_conversion_decision":-1,"outcome":""}
	board = _play(board,ChessRules.find_action(board,evasion),game)
	board = _play(board,policy.choose(board,intent),game)
	var previous := {}
	var seen := {}
	while ChessRules.evaluate_outcome(board)=="" and game.decisions<40:
		var key := ChessRules.position_key(board)
		if seen.has(key): game.repeated_positions += 1
		seen[key] = true
		var claim := ChessRules.draw_claim(board)
		if not claim.is_empty() and habit in ["refuse_all","king_only","same_piece"]:
			game.voluntary_draws = 1
			game["draw_claim"] = claim
			game.outcome = "claimed_draw"
			break
		var choices := ChessRules.legal_actions(board)
		var action := {}
		if habit=="one_hint" and game.hints==0:
			var proof := solver.solve(board,intent,500)
			game.hints = 1
			action = proof.move if proof.status=="proven" else proof.fallback_move
		elif habit=="manual_trials":
			var input := JSON.stringify(board.to_dict())
			var best := -1000000
			for candidate: Dictionary in choices:
				var trial := ChessRules.apply_action(board,candidate).state as BoardState
				var outcome := ChessRules.evaluate_outcome(trial)
				var score := 100000 if outcome=="black_win" else -100000 if outcome!="" else CoachSolver._shape_score(trial)
				game.trials += 1
				if score>best:
					best = score
					action = candidate
			if JSON.stringify(board.to_dict())!=input: errors.append(habit+" trial changed actual board")
		else:
			var preferred := choices.filter(func(candidate:Dictionary)->bool:return _matches(board,candidate,habit,previous))
			var pool: Array = preferred if not preferred.is_empty() else choices
			action = pool[rng.randi_range(0,pool.size()-1)]
		if action.is_empty() or not choices.has(action):
			errors.append(habit+" illegal player action")
			break
		if action.kind=="cannon" and game.first_own_conversion_decision<0: game.first_own_conversion_decision=game.decisions+1
		previous = action
		board = _play(board,action,game)
		game.decisions += 1
		if ChessRules.evaluate_outcome(board)!="": break
		board = _play(board,policy.choose(board,intent),game)
	if game.outcome=="": game.outcome = ChessRules.evaluate_outcome(board)
	if game.outcome=="": game.outcome = "ongoing_at_cap"
	game["final"] = board.to_dict()
	game["legal_continuation_count"] = ChessRules.legal_actions(board).size()
	return game

func _play(board: BoardState,action: Dictionary,game: Dictionary) -> BoardState:
	if action.is_empty() or not ChessRules.legal_actions(board).has(action):
		errors.append(str(game.habit)+" illegal actual action")
		return board
	var next := ChessRules.apply_action(board,action).state as BoardState
	game.steps.append({"move":ChessRules.uci(action),"before_signature":OpponentPolicy.signature(board,intent),"state":next.to_dict(),"outcome":ChessRules.evaluate_outcome(next)})
	return next

func _matches(board: BoardState,action: Dictionary,habit: String,previous: Dictionary) -> bool:
	match habit:
		"capture_only": return board.cells[action.to]>0
		"check_only": return ChessRules.in_check(ChessRules.apply_unchecked(board,action),1)
		"king_only": return board.cells[action.from]==-ChessRules.KING
		"convert_repeatedly": return action.kind=="cannon"
		"same_piece": return not previous.is_empty() and action.from==previous.to
	return true
