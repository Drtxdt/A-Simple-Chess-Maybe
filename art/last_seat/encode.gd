extends SceneTree
## Offline only. Run automatically by tools/seat_art.py in a private staging project.
## The colour and two surface parameters are authored on Blender faces; shared
## vertex data avoids a draw call per finish on every articulated digit.
func _initialize() -> void:
	var work: String = OS.get_cmdline_user_args()[0]
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(work.path_join("meshes.json")))
	DirAccess.make_dir_recursive_absolute("res://assets/seat_art/mesh")
	var total := 0
	for key: String in manifest:
		var f := FileAccess.open(work.path_join(key+".raw"),FileAccess.READ)
		var size := f.get_32()
		var count := f.get_32()
		var pos := PackedVector3Array()
		var nor := PackedVector3Array()
		var col := PackedColorArray()
		var uv := PackedVector2Array()
		var cut := PackedVector2Array()
		var contact := PackedByteArray()
		var painted: bool = manifest[key].size() > 2
		if painted:
			cut.resize(size)
			contact.resize(4 * size)
		pos.resize(size)
		nor.resize(size)
		col.resize(size)
		uv.resize(size)
		for i in range(size):
			pos[i] = Vector3(f.get_float(),f.get_float(),f.get_float())
			nor[i] = Vector3(f.get_float(),f.get_float(),f.get_float())
			if nor[i].length_squared() < .5: nor[i] = Vector3.UP
			col[i] = Color8(f.get_8(),f.get_8(),f.get_8(),f.get_8())
			uv[i] = Vector2(f.get_float(),f.get_float())
			if painted:
				cut[i] = Vector2(f.get_float(),f.get_float())
				for channel in 4:
					contact[4*i + channel] = f.get_8()
		var items: Array = []
		items.resize(Mesh.ARRAY_MAX)
		items[Mesh.ARRAY_VERTEX] = pos
		items[Mesh.ARRAY_NORMAL] = nor
		items[Mesh.ARRAY_COLOR] = col
		items[Mesh.ARRAY_TEX_UV] = uv
		if painted:
			items[Mesh.ARRAY_TEX_UV2] = cut
			items[Mesh.ARRAY_CUSTOM0] = contact # CUSTOM_RGBA8_UNORM
		items[Mesh.ARRAY_INDEX] = f.get_buffer(count*4).to_int32_array()
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,items)
		var path := "res://assets/seat_art/mesh/"+key+".res"
		if f.get_position() != f.get_length() or mesh.get_surface_count() != 1 or ResourceSaver.save(mesh, path, ResourceSaver.FLAG_COMPRESS) != OK:
			printerr("Packing failed at ",key)
			quit(1)
			return
		total += count/3
	print("Carved ",manifest.size()," mesh files (",total," triangles)")
	quit()
