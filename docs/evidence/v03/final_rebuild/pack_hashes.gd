extends SceneTree
## Audit an actual embedded PCK with the pinned console engine. No game mutation.
var paths: Array[String] = []
func walk(path: String) -> void:
	for name: String in DirAccess.get_files_at(path): paths.append(path.path_join(name))
	for name: String in DirAccess.get_directories_at(path):
		if name not in [".",".."]: walk(path.path_join(name))
func _initialize() -> void:
	var output := ""
	var dump := ""
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--report="): output = arg.trim_prefix("--report=")
		if arg.begins_with("--dump="): dump = arg.trim_prefix("--dump=")
	walk("res://")
	paths.sort()
	var hashes := {}
	for path: String in paths:
		hashes[path] = FileAccess.get_sha256(path)
		if not dump.is_empty() and path.begins_with("res://.godot/exported/") and path.ends_with(".scn"):
			DirAccess.make_dir_recursive_absolute(dump)
			var binary := FileAccess.open(dump.path_join(path.get_file()),FileAccess.WRITE)
			binary.store_buffer(FileAccess.get_file_as_bytes(path))
			binary.close()
	var file := FileAccess.open(output,FileAccess.WRITE)
	if file == null: quit(1); return
	file.store_string(JSON.stringify({"completed":true,"file_count":paths.size(),"sha256":hashes},"  "))
	file.close()
	print("Embedded pack hashes: ",paths.size())
	quit()
