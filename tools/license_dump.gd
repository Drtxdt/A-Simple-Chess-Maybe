extends SceneTree

func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute("res://assets/licenses")
	var file := FileAccess.open("res://assets/licenses/GODOT-LICENSE.txt",FileAccess.WRITE)
	file.store_string(Engine.get_license_text())
	file.close()
	file = FileAccess.open("res://assets/licenses/GODOT-THIRD-PARTY.txt",FileAccess.WRITE)
	for item: Dictionary in Engine.get_copyright_info():
		file.store_line(str(item.name))
		for part: Dictionary in item.parts:
			file.store_line(str(part.copyright))
			file.store_line(str(part.license))
	var licenses := Engine.get_license_info()
	for name in licenses:
		file.store_line("\n"+str(name)+"\n"+str(licenses[name]))
	file.close()
	print("Engine licenses recorded")
	quit()
