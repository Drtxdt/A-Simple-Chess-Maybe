extends SceneTree
## The old OBJ importer flips V. Verify sampled bands on the final resources.
func _initialize() -> void:
    if "--qa" not in OS.get_cmdline_user_args() or not str(ProjectSettings.get_setting("autoload/ForgeRuntime","")).is_empty():
        quit(2)
        return
    var path:="res://assets/models/"
    var checked:=0
    var errors:=0
    var kinds:={}
    for file in DirAccess.get_files_at(path):
        if not file.begins_with("v05_") or not file.ends_with(".obj"): continue
        var src:=path+file
        if FileAccess.get_file_as_string(src).find("\nvt ")<0: continue
        var mesh:=load(src) as ArrayMesh
        var arrays:=mesh.surface_get_arrays(0)
        var uv: PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV]
        var zone:=floori(uv[0].y)
        var first:=uv[0].x
        var high:=first
        var low:=first
        for mark in uv:
            if floori(mark.y)!=zone or zone<2 or zone>8 or mark.x<-.002 or mark.x>1.002:
                printerr("Invalid band ",file," at ",mark)
                errors+=1
                break
            high=maxf(mark.x,high)
            low=minf(mark.x,low)
        if high-low>.121: kinds[zone]=kinds.get(zone,0)+1
        checked+=1
    print("OBJ contact masks ",checked,". Varying by class ",kinds,". Errors ",errors)
    quit(0 if checked>=122 and kinds.size()==7 and errors==0 else 1)
