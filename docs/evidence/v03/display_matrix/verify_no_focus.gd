extends SceneTree

func _initialize() -> void:
	var configured := bool(ProjectSettings.get_setting("display/window/size/no_focus", false))
	var actual := root.unfocusable
	var packaged_scene := ResourceLoader.exists("res://scenes/main.tscn")
	print(JSON.stringify({"no_focus_setting":configured,"root_unfocusable":actual,
		"packaged_scene_exists":packaged_scene,"project_path":ProjectSettings.globalize_path("res://")}))
	quit(0 if configured and actual and packaged_scene else 1)
