extends SceneTree
## Run in an isolated test project to extract compiled scene payloads from
## two local exports. FileAccess avoids loading or instancing those scenes.
func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size()!=3 or not args[0].is_absolute_path() or not args[0].ends_with(".exe") or not args[2].replace("\\","/").contains("/tests/output/"):
		quit(2)
		return
	var inventory: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[1]))
	if not ProjectSettings.load_resource_pack(args[0]) or DirAccess.make_dir_recursive_absolute(args[2])!=OK:
		quit(1)
		return
	var count := 0
	for path: String in inventory.sha256:
		if not path.ends_with(".scn"): continue
		var src := FileAccess.get_file_as_bytes(path)
		if src.is_empty() or inventory.sha256[path]!=FileAccess.get_sha256(path):
			quit(1)
			return
		var output := FileAccess.open(args[2].path_join(path.get_file()),FileAccess.WRITE)
		output.store_buffer(src)
		output.close()
		count+=1
	print("Verified scene files ",count)
	quit(0 if count>0 else 1)
