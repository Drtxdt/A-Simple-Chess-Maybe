extends SceneTree
## Run only in an independent copy of the immutable 0.3.2 core.
var failures: Array = []
var checks := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures.append(label)

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2:
		printerr("Expected manifest and report paths")
		quit(2)
		return
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var project_root := args[0].get_base_dir().get_base_dir().get_base_dir().get_base_dir().get_base_dir()
	var observations: Array = []
	check(SaveStore.VERSION == 3, "Old snapshot remains schema 3")
	for slot: Dictionary in manifest.slots:
		for item: Dictionary in slot.files:
			var path := project_root.path_join(item.snapshot)
			var bytes := FileAccess.get_file_as_string(path)
			check(bytes.sha256_text() == item.sha256, slot.id + " frozen bytes")
			var decoded := SaveStore._decode(bytes)
			check(not decoded.is_empty(), slot.id + " old decoder accepts " + item.name)
			if decoded.is_empty(): continue
			check(decoded.fate == item.fate and decoded.ledger.debts == item.ledger.debts, slot.id + " verdict and debt restored")
			if not decoded.session.is_empty():
				check(SaveStore.valid_board(decoded.session.board), slot.id + " restored board valid")
			var destination := "user://baseline/" + str(slot.id) + "/" + str(item.name)
			DirAccess.make_dir_recursive_absolute(destination)
			DirAccess.copy_absolute(path, destination.path_join("profile.json"))
			var store := SaveStore.new(destination)
			var loaded := store.load_profile()
			check(store.diagnostic == "" and loaded == decoded, slot.id + " actual disk restore identical")
			check(FileAccess.get_file_as_string(path).sha256_text() == item.sha256, slot.id + " original still untouched")
			observations.append({"slot": slot.id, "file": item.name, "fate": loaded.fate, "ledger": loaded.ledger,
				"phase": loaded.session.get("phase", ""), "board": loaded.session.get("board", {}), "schema": loaded.schema_version})
	var report := {"checks": checks, "failures": failures, "engine": Engine.get_version_info().string,
		"scope": "0.3.2 immutable core copied to independent minimal project; isolated disk restores before 0.4 SaveStore edits", "observations": observations}
	var file := FileAccess.open(args[1], FileAccess.WRITE)
	file.store_string(JSON.stringify(report, "  "))
	file.close()
	print(JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)
