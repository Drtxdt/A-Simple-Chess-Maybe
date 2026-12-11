extends SceneTree
## Campaign transaction rollback across a real deferred filesystem failure.
const Fixtures = preload("res://tests/v03_narrative_test.gd")
const Director = preload("res://scripts/flow/narrative_controller.gd")
const Queue = preload("res://scripts/flow/save_coordinator.gd")
const Memory = preload("res://scripts/core/encounter_memory.gd")
var checks := 0
var failures: Array[String] = []
var games: Array = []
var pending_result: Dictionary = {}
var finished := false
var base := "user://tests/v03_save_transaction_" + str(Time.get_ticks_usec())

class DelayedStore extends SaveStore:
	func _init(path: String) -> void: super(path)
	func save_profile(profile: Dictionary) -> bool:
		OS.delay_msec(120)
		return super.save_profile(profile)

class AsyncGame extends Fixtures.GameStub:
	var saves := Queue.new()
	var save_barrier_depth := 0
	var closing := false
	func _process(_delta: float) -> void: saves.tick()
	func capture() -> void:
		profile.session = {"phase": phase, "theme": theme_name, "board": board.to_dict(), "move_log": move_log.duplicate(), "coach": coach.to_dict(), "narrative": narrative.to_dict()}
	func queue_game_save() -> bool:
		capture()
		saves.enqueue(profile, store, false, generation)
		return true
	func save_game_durable() -> bool:
		capture()
		save_barrier_depth += 1
		var ticket := saves.enqueue(profile, store, true, generation)
		var ok := await saves.wait_for(ticket, get_tree())
		save_barrier_depth -= 1
		return ok
	func _exit_tree() -> void:
		if narrative: narrative.shutdown()
		saves.flush_sync()

func _initialize() -> void: call_deferred("run")

func check(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		failures.append(why)
		printerr("FAIL: ", why)

func new_game(name: String) -> AsyncGame:
	var game := AsyncGame.new()
	root.add_child(game)
	game.store = DelayedStore.new(base.path_join(name))
	game.narrative = Director.new(game)
	game.narrative.ensure_match()
	games.append(game)
	return game

func play_fixture(game: AsyncGame, line: String) -> void:
	for code: String in line.split(" "):
		var action := ChessRules.find_action(game.board, code)
		check(not action.is_empty(), "Transaction fixture move is legal: " + code)
		game.board = ChessRules.apply_action(game.board, action).state
		game.move_log.append(code)

func transact(game: AsyncGame, kind: String) -> void:
	match kind:
		"settle": pending_result = await game.narrative.settle("black_win")
		"verdict": pending_result = await game.narrative.verdict("execute")
		"loan": pending_result = await game.narrative.confirm_debt()
	finished = true

func begin_transaction(game: AsyncGame, kind: String) -> void:
	finished = false
	pending_result = {}
	call_deferred("transact", game, kind)
	while game.save_barrier_depth == 0 and not finished: await process_frame
	check(not finished and game.busy, "Pending " + kind + " holds the gameplay lock before disk completes")

func finish_transaction() -> void:
	while not finished: await process_frame

func obstruct(game: AsyncGame) -> void:
	DirAccess.make_dir_recursive_absolute(game.store.root.path_join("profile.tmp"))

func clear_obstruction(game: AsyncGame) -> void:
	DirAccess.remove_absolute(game.store.root.path_join("profile.tmp"))

func prepare_loan(game: AsyncGame) -> void:
	var origin := ChessRules.from_fen("7k/8/5KQ1/8/8/8/8/8 w - - 0 1")
	game.board = origin
	game.move_log = []
	game.narrative.recording_origin = origin.to_dict()
	play_fixture(game, "g6g7")
	check((await game.narrative.settle("white_win")).accepted, "Real rules-derived loss is committed before the debt fixture")
	check(game.narrative.before_death(), "Death fixture captures its actual lost board")
	game.phase = "death_intro"
	game.board = ChessRules.from_fen(GameContent.DEATH[0].fen)
	check(await game.save_game_durable(), "Pre-loan death visit is durable")
	check(not game.narrative.offer_debt().is_empty(), "Debt receipt prepared without charge")

func run() -> void:
	var game := new_game("settle_and_verdict")
	play_fixture(game, "h2g3 h7g7 a2a4 g7g6 a4h4")
	var previous := JSON.stringify(game.profile)
	obstruct(game)
	await begin_transaction(game, "settle")
	check(not FileAccess.file_exists(game.store.root.path_join("profile.json")), "Queued win is not mistaken for a durable award")
	await finish_transaction()
	check(not pending_result.accepted and JSON.stringify(game.profile) == previous and not game.busy, "Deferred settlement failure restores prior profile and gameplay lock")
	clear_obstruction(game)
	check((await game.narrative.settle("black_win")).accepted, "Failed asynchronous settlement can retry the same match")
	game.phase = "verdict"
	previous = JSON.stringify(game.profile)
	obstruct(game)
	await begin_transaction(game, "verdict")
	check(SaveStore.new(game.store.root).load_profile().fate == "", "Tentative verdict is absent from actual disk until success")
	await finish_transaction()
	check(not pending_result.accepted and JSON.stringify(game.profile) == previous and game.phase == "verdict", "Deferred verdict failure rolls back reward and presentation phase")
	clear_obstruction(game)
	check((await game.narrative.verdict("execute")).accepted and SaveStore.new(game.store.root).load_profile().fate == "execute", "Retried verdict reports success only after durable result")
	var loan := new_game("loan_failure")
	await prepare_loan(loan)
	previous = JSON.stringify(loan.profile)
	obstruct(loan)
	await begin_transaction(loan, "loan")
	check(SaveStore.new(loan.store.root).load_profile().ledger.debts == 0, "Unfinished receipt never appears as a recorded debt")
	await finish_transaction()
	check(not pending_result.accepted and JSON.stringify(loan.profile) == previous and not loan.narrative.pending_loan.is_empty(), "Deferred receipt failure keeps the exact retryable confirmation")
	clear_obstruction(loan)
	var accepted: Dictionary = await loan.narrative.confirm_debt()
	check(accepted.accepted and accepted.returned and loan.profile.ledger.debts == 1, "Retried receipt and return commit exactly one loan")
	var saved_loan := SaveStore.new(loan.store.root).load_profile()
	check(saved_loan.session.phase == "battle" and saved_loan.session.theme == "ink" and saved_loan.ledger.debts == 1, "Committed return contains coherent board, phase and world")
	var return_failure := new_game("return_failure")
	await prepare_loan(return_failure)
	var old_id: String = return_failure.profile.campaign.current_match.id
	await begin_transaction(return_failure, "loan")
	while return_failure.profile.campaign.current_match.id == old_id: await process_frame
	# The receipt has completed. The second delayed write is the new attempt.
	obstruct(return_failure)
	await finish_transaction()
	check(pending_result.accepted and not pending_result.returned, "A failed return does not undo an already-durable loan")
	check(return_failure.phase == "revival" and return_failure.profile.campaign.current_match.id == old_id and return_failure.profile.ledger.debts == 1, "Failed return restores the paid death visit with a usable return choice")
	var epoch: int = return_failure.generation
	clear_obstruction(return_failure)
	check(await return_failure.narrative.return_from_death(), "Paid return can retry after its own write failure")
	check(return_failure.generation > epoch and return_failure.profile.ledger.debts == 1 and return_failure.profile.ledger.retries == 1, "Return retry keeps monotonically newer save epochs and no duplicate debt/attempt cost")
	check(SaveStore.new(return_failure.store.root).load_profile().session.phase == "battle", "Return retry survives a fresh disk reader")
	var stale := new_game("obsolete_callback")
	play_fixture(stale, "h2g3 h7g7 a2a4 g7g6 a4h4")
	check((await stale.narrative.settle("black_win")).accepted, "Old match is genuinely settled before stale callback test")
	stale.phase = "verdict"
	await begin_transaction(stale, "verdict")
	stale.generation += 1
	stale.profile = SaveStore.fresh_profile()
	stale.narrative.restore({})
	stale.narrative.ensure_match()
	stale.phase = "arrival"
	stale.board = Prologue.opening()
	stale.move_log = []
	stale.busy = false
	stale.queue_game_save()
	await finish_transaction()
	check(not pending_result.accepted and pending_result.get("reason", "") == "superseded", "Old transaction completion does not mutate a newer game")
	await stale.saves.flush_async(self)
	check(stale.profile.fate == "" and stale.phase == "arrival" and SaveStore.new(stale.store.root).load_profile().fate == "", "Newest game remains both visible and durable after stale completion")
	var report := {"checks": checks, "failures": failures, "scope": "real asynchronous filesystem-failure campaign transactions with rules-derived fixture records"}
	var file := FileAccess.open("res://tests/output/v03_save_transaction.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(report, "  "))
	file.close()
	print(JSON.stringify(report))
	for instance: Node in games: instance.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
