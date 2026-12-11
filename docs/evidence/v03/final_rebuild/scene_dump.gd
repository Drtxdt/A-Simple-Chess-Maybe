extends SceneTree
## Convert compiled scenes to text for diagnostic comparison; never instantiate.
func _initialize() -> void:
	var folder := ""
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--output="): folder = arg.trim_prefix("--output=")
	DirAccess.make_dir_recursive_absolute(folder)
	for path: String in ["res://scenes/main.tscn","res://scenes/board.tscn"]:
		if not ResourceLoader.exists(path): continue
		var resource := load(path)
		var destination := folder.path_join(path.get_file())
		if ResourceSaver.save(resource,destination) != OK: quit(1); return
	quit()
