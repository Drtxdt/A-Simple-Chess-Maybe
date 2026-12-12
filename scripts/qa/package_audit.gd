extends SceneTree
## Pinned console engine --main-pack <EXE> --script audits the actual embedded pack.
var files: Array[String] = []
var failures: Array[String] = []

func walk(path: String) -> void:
	for name: String in DirAccess.get_files_at(path): files.append(path.path_join(name))
	for name: String in DirAccess.get_directories_at(path):
		if name in [".",".."]: continue
		walk(path.path_join(name))

func _initialize() -> void:
	var report_path := "user://qa/package_audit.json"
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--report="): report_path = arg.trim_prefix("--report=")
	walk("res://")
	files.sort()
	var bytes := 0
	var manifest: Dictionary = {}
	var hashes: Dictionary = {}
	for path: String in files:
		var lower := path.to_lower()
		var disallowed := false
		for segment: String in ["/.env","/addons/","/chess_goal/","/tools/","/tests/","/builds/","/.git/","/.venv/","/_user/","/.editor/","/.godot/editor/","/profile.json","/profile.backup.json"]:
			if lower.contains(segment): disallowed = true
		if lower.contains("editor_settings") or lower.contains("editor_doc_cache"): disallowed = true
		if lower.get_extension() in ["wav","mp3","ogg","opus","flac","aiff","mid","midi","blend","psd","kra","editor"]: disallowed = true
		if disallowed: failures.append("Unexpected packaged file: "+path)
		var file := FileAccess.open(path,FileAccess.READ)
		if file == null:
			failures.append("Cannot inspect packaged file: "+path)
			continue
		var length := file.get_length()
		bytes += length
		manifest[path] = length
		hashes[path] = FileAccess.get_sha256(path)
		file.close()
	if files.size() < 100: failures.append("Resource inventory is unexpectedly incomplete")
	if not str(ProjectSettings.get_setting("autoload/ForgeRuntime","")).is_empty(): failures.append("Editor debug bridge autoload is enabled")
	if FileAccess.file_exists("res://addons/godot_forge/plugin.cfg"): failures.append("Editor plugin was exported")
	for path: String in ["res://scenes/SeatStage.tscn","res://scenes/effects/coverage.tscn","res://scenes/ui/seat_desk.tscn","res://scenes/ui/tactics.tscn","res://assets/seat_art/mesh/Carbon.res","res://assets/seat_art/mesh/ReservedCup.res","res://scenes/main.tscn","res://scenes/scorebook.tscn","res://assets/data/coach_proofs_v05.json","res://scenes/world/field_box.tscn","res://scenes/world/north_pass.tscn","res://scenes/world/supper.tscn","res://assets/data/coach_graph.json","res://assets/data/krk.bin","res://assets/data/coach_proofs_v04.json","res://scenes/world/lost_found.tscn","res://assets/shaders/ink_carving.gdshader"]:
		if not ResourceLoader.exists(path) and not FileAccess.file_exists(path): failures.append("Missing production resource: "+path)
	for book: String in CourtText.BOOKS:
		if not FileAccess.file_exists(CourtText.FOLDER+book+".json"): failures.append("Missing court text "+book)
	var report := {"completed":true,"failures":failures,"file_count":files.size(),"resource_bytes":bytes,
		"version":ProjectSettings.get_setting("application/config/version",""),"engine":Engine.get_version_info().string,
		"scope":"Actual exported resource pack; network behavior and native inputs are tested separately.","files":manifest,"sha256":hashes}
	DirAccess.make_dir_recursive_absolute(report_path.get_base_dir())
	var output := FileAccess.open(report_path,FileAccess.WRITE)
	if output == null:
		printerr("FAIL: Cannot write package audit report")
		quit(1)
		return
	output.store_string(JSON.stringify(report,"\t"))
	output.close()
	print(JSON.stringify({"completed":true,"failures":failures,"files":files.size(),"bytes":bytes}))
	quit(0 if failures.is_empty() else 1)
