class_name SaveStore
extends RefCounted

const VERSION := 1
var root: String = "user://"
var recovered: bool = false

func _init(directory: String = "user://") -> void:
	root = directory
	DirAccess.make_dir_recursive_absolute(root)

static func _parse(text: String) -> Variant:
	var parser := JSON.new()
	return parser.data if parser.parse(text) == OK else null

func load_profile() -> Dictionary:
	recovered = false
	for name in ["profile.json","profile.backup.json"]:
		var path := root.path_join(name)
		if not FileAccess.file_exists(path):
			continue
		var envelope: Variant = _parse(FileAccess.get_file_as_string(path))
		if not envelope is Dictionary or int(envelope.get("version",0)) != VERSION:
			continue
		if not envelope.get("body") is String: continue
		var body: String = envelope.body
		if body.sha256_text() != envelope.get("sha256",""):
			continue
		var parsed: Variant = _parse(body)
		if parsed is Dictionary and _valid_profile(parsed):
			recovered = name != "profile.json"
			return parsed
	return fresh_profile()

static func _valid_profile(profile: Dictionary) -> bool:
	var defaults := fresh_profile()
	for key in defaults:
		if not profile.has(key) or typeof(profile[key]) != typeof(defaults[key]): return false
	for key in defaults.settings:
		if not profile.settings.has(key) or not profile.settings[key] is bool: return false
	for key in defaults.ledger:
		if not profile.ledger.has(key): return false
		if key == "debt_unlocked":
			if not profile.ledger[key] is bool: return false
		elif not profile.ledger[key] is float and not profile.ledger[key] is int: return false
		elif profile.ledger[key] < 0: return false
	return true

static func fresh_profile() -> Dictionary:
	return {"tutorial_done":false,"relic":false,"fate":"","practice":[],
		"ledger":{"deaths":0,"revivals":0,"failures":0,"debts":0,"debt_unlocked":false,"retries":0},
		"settings":{"overhead":false,"reduced_motion":false,"fullscreen":false},"session":{}}

func save_profile(profile: Dictionary) -> bool:
	var body := JSON.stringify(profile)
	var envelope := JSON.stringify({"version":VERSION,"body":body,"sha256":body.sha256_text()})
	var path := root.path_join("profile.json")
	var temporary := root.path_join("profile.tmp")
	var file := FileAccess.open(temporary,FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(envelope)
	file.flush()
	file.close()
	# Only back up an intact current file; a corrupt main must not overwrite recovery.
	if FileAccess.file_exists(path):
		var old: Variant = _parse(FileAccess.get_file_as_string(path))
		if old is Dictionary and str(old.get("body","")).sha256_text() == old.get("sha256",""):
			DirAccess.copy_absolute(path,root.path_join("profile.backup.json"))
	return DirAccess.rename_absolute(temporary,path) == OK


