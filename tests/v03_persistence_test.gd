extends SceneTree

var failures: Array[String] = []
var checks := 0
var directory := "user://tests/v03_persistence_" + str(Time.get_ticks_usec())

func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures.append(message)
		printerr("FAIL: ", message)

func write_file(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()

func legacy_envelope(profile: Dictionary) -> String:
	var old := profile.duplicate(true)
	old.erase("schema_version")
	old.erase("campaign")
	old.erase("guide")
	old.ledger.erase("repaid")
	var body := JSON.stringify(old)
	return JSON.stringify({"version": 1, "body": body, "sha256": body.sha256_text()})

func played(moves: Array) -> BoardState:
	var board := Prologue.opening()
	var history: Array = []
	for uci: String in moves:
		var action := ChessRules.find_action(board, uci)
		check(not action.is_empty(), "Fixture legal " + uci)
		board = ChessRules.apply_action(board, action).state
		history.append(uci)
		if history == Prologue.COUNTER: board = Prologue.lend(board)
	return board

func test_migration(phase: String, moves: Array, position: BoardState, trust: bool) -> void:
	var old_directory := directory.path_join("old_" + phase)
	var new_directory := directory.path_join("new_" + phase)
	var old := SaveStore.fresh_profile()
	old.ledger.debts = 2
	old.practice = ["cannon"]
	old.session = {"phase": phase, "move_log": moves, "board": position.to_dict(), "theme": "ink"}
	if phase == "epilogue":
		old.fate = "release"
		old.relic = false
	var original := legacy_envelope(old)
	write_file(old_directory.path_join("profile.json"), original)
	var store := SaveStore.new(new_directory)
	var result := store.load_or_migrate(old_directory)
	check(store.migrated, "Migrated " + phase)
	check(result.schema_version == SaveStore.VERSION and result.ledger.debts == 2, "Fields preserved " + phase)
	check(result.session.board == JSON.parse_string(JSON.stringify(position.to_dict())), "Board exactly preserved " + phase)
	check(result.session.history_trusted == trust, "Replay trust " + phase)
	check(FileAccess.get_file_as_string(old_directory.path_join("profile.json")) == original, "Old file byte preserved " + phase)
	check(result.practice == ["cannon"], "Practice independent " + phase)
	result.ledger.debts = 1
	check(store.save_profile(result), "Migrated profile saves " + phase)
	var second := store.load_or_migrate(old_directory)
	check(not store.migrated and second.ledger.debts == 1, "Migration only once " + phase)
	if not trust: check(result.session.coach_history.is_empty(), "No invented history " + phase)
	if phase == "epilogue": check(second.campaign.first_victory.fate == "release" and not second.relic, "Old verdict retained")

func _initialize() -> void:
	var store := SaveStore.new(directory.path_join("atomic"))
	var profile := SaveStore.fresh_profile()
	check(store.save_profile(profile), "Initial save")
	profile.ledger.debts = 2
	check(store.save_profile(profile), "Second save creates backup")
	var current := FileAccess.get_file_as_string(store.root.path_join("profile.json"))
	write_file(store.root.path_join("profile.tmp"), "{interrupted")
	check(store.load_profile().ledger.debts == 2, "Half-written temporary ignored")
	check(FileAccess.get_file_as_string(store.root.path_join("profile.json")) == current, "Loading is read only")
	write_file(store.root.path_join("profile.json"), "{interrupted")
	var restored := store.load_profile()
	check(store.recovered and restored.ledger.debts == 0, "Corrupt primary recovers intact backup")
	check(store.save_profile(restored), "Recovered backup can repair primary")
	check(not store.load_profile().is_empty() and not store.recovered, "Repaired primary selected")
	var bad := profile.duplicate(true)
	bad.session = {"phase": "battle", "board": Prologue.checkpoint().to_dict()}
	bad.session.board.black_relic = 2
	check(not store.save_profile(bad), "Out of range charge rejected")
	bad.session.board = Prologue.checkpoint().to_dict()
	bad.session.board.castling = 16
	check(not store.save_profile(bad), "Out of range castle rejected")
	bad.session.board = Prologue.checkpoint().to_dict()
	bad.session.board.repetition = {"position": -1}
	check(not store.save_profile(bad), "Negative repetition rejected")
	bad.session.board = ChessRules.from_fen("8/8/8/8/8/4K3/4k3/8 b - - 0 1").to_dict()
	check(not store.save_profile(bad), "Adjacent kings rejected")
	bad.session.board = ChessRules.from_fen("7K/8/8/8/8/8/8/k7 b k - 0 1").to_dict()
	check(not store.save_profile(bad), "Impossible castling rights rejected")
	bad.session.board = ChessRules.from_fen("7K/8/8/8/8/8/8/k7 b - d3 0 1").to_dict()
	check(not store.save_profile(bad), "Impossible en passant rejected")
	for item: Dictionary in GameContent.TUTORIAL + GameContent.PRACTICE + GameContent.DEATH:
		if item.fen == "7K/8/8/8/3q3R/8/8/k7 b - - 0 1":
			check(not SaveStore.valid_board(ChessRules.from_fen(item.fen).to_dict()), "Known 0.2 queen lesson already checks wrong king")
			continue
		check(SaveStore.valid_board(ChessRules.from_fen(item.fen).to_dict()), "Authored board valid " + str(item.get("name")))
	var moves: Array = Prologue.COUNTER.duplicate()
	moves.append_array(["h2g1", "e6d7", "a2h2", "h7h2"])
	test_migration("battle", moves, played(moves), true)
	test_migration("death", moves, ChessRules.from_fen(GameContent.DEATH[0].fen), false)
	test_migration("invalid_history", ["e4h7", "b7h7c", "h2a8"], Prologue.checkpoint(), false)
	var final_moves: Array = Prologue.COUNTER.duplicate()
	final_moves.append_array(Prologue.LINES[0])
	test_migration("epilogue", final_moves, played(final_moves), true)
	var old_new := directory.path_join("legacy_new")
	write_file(old_new.path_join("profile.json"), legacy_envelope(SaveStore.fresh_profile()))
	var migrated_new := SaveStore.new(directory.path_join("new_new")).load_or_migrate(old_new)
	check(migrated_new.session.is_empty(), "New legacy profile remains new")
	var only_backup := directory.path_join("legacy_backup")
	write_file(only_backup.path_join("profile.json"), "broken")
	write_file(only_backup.path_join("profile.backup.json"), legacy_envelope(profile))
	var backup_store := SaveStore.new(directory.path_join("new_backup"))
	check(backup_store.load_or_migrate(only_backup).ledger.debts == 2 and backup_store.recovered, "Migration uses only valid backup")
	var audit := SaveStore.audit_session({"move_log": moves, "board": played(moves).to_dict()})
	check(audit.trusted and audit.history.snapshots.size() == 3, "Replayed snapshots include two previous black decisions and the current one")
	var wrong_clock := played(moves).to_dict()
	wrong_clock.halfmove += 1
	check(not SaveStore.audit_session({"move_log": moves, "board": wrong_clock}).trusted, "Replay compares clocks")
	var wrong_rights := played(moves).to_dict()
	wrong_rights.black_relic = 0
	check(not SaveStore.audit_session({"move_log": moves, "board": wrong_rights}).trusted, "Replay compares loan rights")
	var wrong_count := played(moves).to_dict()
	wrong_count.repetition[ChessRules.position_key(played(moves))] = 2
	check(not SaveStore.audit_session({"move_log": moves, "board": wrong_count}).trusted, "Replay compares repetition history")
	# A real long 0.2 detour, retained as a history fixture; no AI is used here.
	var long_moves := Array("e4h7 b7h7c h2g1 e6d7 a2h2 h7h2 g1h2 d7g4 f7e5 g4e6 d6e7 e6d5 h2g3 d5e4 g3f4 e4d5 e7f8 d5g2 f8c5 g2d5 f4f5 d5b3 c5d4 b3d5 e5d3 d5c4 d3e5 c4b5 d4e3 b5e2".split(" "))
	var long_state := played(long_moves)
	var long_audit := SaveStore.audit_session({"move_log": long_moves, "board": long_state.to_dict()})
	check(long_audit.trusted and long_audit.history.snapshots.size() == 13, "Migration retains thirteen actual decision snapshots")
	check(SaveStore.same_state(BoardState.from_dict(long_audit.history.snapshots[-1].state), long_state), "Migration ring ends at the current black decision")
	var long_profile := SaveStore.fresh_profile()
	long_profile.session = {"phase": "battle", "board": long_state.to_dict(), "move_log": long_moves,
		"coach_history": long_audit.history, "intent": {"mode": "guided", "variant": "first", "seed": 0}}
	var long_store := SaveStore.new(directory.path_join("thirteen"))
	check(long_store.save_profile(long_profile), "Thirteen snapshots save to disk")
	var long_loaded := SaveStore.new(long_store.root).load_profile()
	check(long_loaded.session.coach_history.snapshots.size() == 13, "Fresh store instance restores all thirteen snapshots")
	check(SaveStore.same_state(BoardState.from_dict(long_loaded.session.board), long_state), "Thirteen-snapshot disk round trip keeps exact state")
	var report := {"checks": checks, "failures": failures, "engine": Engine.get_version_info().string}
	write_file("res://tests/output/v03_persistence.json", JSON.stringify(report, "  "))
	print(JSON.stringify(report))
	quit(0 if failures.is_empty() else 1)
