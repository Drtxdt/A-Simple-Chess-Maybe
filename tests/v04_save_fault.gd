extends SceneTree
## Child for v04_save_faults.py. Only that harness may terminate this process.
var options: Dictionary = {}

func write_file(path: String, value: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(value)
	file.flush()
	file.close()

func _initialize() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--") and "=" in arg:
			var pair := arg.trim_prefix("--").split("=", true, 1)
			options[pair[0]] = pair[1]
	if not options.has("report") or not options.has("stage"):
		printerr("Run through the isolated v04_save_faults.py harness")
		quit(2)
		return
	var store := SaveStore.new("user://fault")
	if options.stage == "reload":
		var restored := store.load_profile()
		var board := BoardState.from_dict(restored.session.get("board", {}))
		write_file(options.report, JSON.stringify({"valid": board != null and LostFoundCampaign.valid_session(restored.session),
			"recovered": store.recovered, "board": restored.session.get("board", {}), "moves": restored.session.get("move_log", []),
			"events": restored.session.get("chapter2", {}).get("event_log", []), "memories": restored.chapter2.memories,
			"debts": restored.ledger.debts, "settled": restored.chapter2.settled}))
		quit()
		return
	# The unlock fixture represents a validated old verdict; no player profile is read.
	var profile := SaveStore.fresh_profile()
	profile.fate = "release"
	profile.campaign.first_victory = {"legacy": true, "fate": "release", "match_id": "legacy-02", "record": {}}
	profile.ledger.debts = 3
	var origin := LostFoundCampaign.fixture_origin("both")
	profile = LostFoundCampaign.begin_match(profile, "both", origin, "fault-match").profile
	if not store.save_profile(profile): quit(3); return
	var action := ChessRules.find_action(origin, "P@h6")
	var returned: BoardState = ChessRules.apply_action(origin, action).state
	var accepted := LostFoundCampaign.update_position(profile, returned, ["P@h6"])
	if not accepted.accepted: quit(4); return
	if options.stage == "temporary":
		write_file(store.root.path_join("profile.tmp"), "{interrupted-transaction")
	elif options.stage != "before_commit":
		if not store.save_profile(accepted.profile): quit(5); return
	write_file(options.report, JSON.stringify({"ready": true, "stage": options.stage,
		"before": origin.to_dict(), "after": returned.to_dict(), "accepted": true}))
	if options.get("close", "forced") == "graceful":
		# The production close coordinator is tested separately in scene integration.
		# This fixture proves the accepted immutable snapshot can finish on clean exit.
		if not store.save_profile(accepted.profile): quit(6); return
		quit()
	else:
		# Await the harness's actual process kill after the durable/readiness barrier.
		pass
