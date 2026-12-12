extends SceneTree
## Offline source review, only enabled in a dedicated copy of the project.
var dest: String
var take: String
var shots: Dictionary = {}
var lens: Camera3D

func _initialize() -> void:
    var args := OS.get_cmdline_user_args()
    if "--qa" not in args or not FileAccess.file_exists("res://builds/allow-studies") or not str(ProjectSettings.get_setting("autoload/ForgeRuntime","")).is_empty() or DisplayServer.get_name()=="headless":
        printerr("Use the isolated art study project in a rendering window.")
        quit(2)
        return
    take=args[-1]
    if take!=take.validate_filename():
        quit(2)
        return
    dest=ProjectSettings.globalize_path("res://builds/evidence/"+take)
    if DirAccess.make_dir_recursive_absolute(dest)!=OK:
        quit(2)
        return
    run.call_deferred()

func shot(id: String, about: String) -> void:
    for i in range(5): await RenderingServer.frame_post_draw
    var img := root.get_texture().get_image()
    if img.save_png(dest.path_join(id+".png"))!=OK:
        printerr("Cannot write ",id)
        quit(1)
        return
    shots[id]={"description":about,"width":img.get_width(),"height":img.get_height(),"camera":str(lens.transform),"fov":lens.fov,"projection":lens.projection}
    print("Shot ",id)

func flat(source: String) -> ShaderMaterial:
    var mat := ShaderMaterial.new()
    mat.shader = Shader.new()
    mat.shader.code = source
    return mat

func bench() -> void:
    var rig := (load("res://scenes/Bench.tscn") as PackedScene).instantiate()
    root.add_child(rig)
    lens=rig.get_node("Camera")
    var source := FileAccess.get_file_as_string("res://art/last_seat/legacy.gdshader")
    var old := flat(source)
    var unlit := flat(source.replace(".044+rim*.134+UV.x*.11","0.0"))
    var work := load("res://assets/seat_art/workwear.tres") as ShaderMaterial
    var mats := [old,unlit,work]
    var label := ["old","no_emit","cut"]
    for m in range(3):
        for j in range(6):
            var coupon := rig.get_node("Coupon"+str(j)) as MeshInstance3D
            coupon.material_override=mats[m]
            var packed := coupon.mesh.surface_get_arrays(0)
            assert(packed[Mesh.ARRAY_TEX_UV2].size()==packed[Mesh.ARRAY_VERTEX].size())
            assert(packed[Mesh.ARRAY_CUSTOM0].size()==4*packed[Mesh.ARRAY_VERTEX].size())
        await shot(label[m],"Wood, paper, cloth, bone, metal, glaze")
        var old_lens := lens.transform
        lens.position=Vector3(0,1.319,4.344)
        await shot(label[m]+"_far","Same objects, representative hand size")
        lens.transform=old_lens

func run() -> void:
    if take.begins_with("bench"): await bench()
    elif take.begins_with("cuts"): await cuts()
    elif take.begins_with("lineup") or take.begins_with("north") or take.begins_with("company") or take.begins_with("values"): await history()
    else: await actor()
    var report: Dictionary = {"scope":"Offline Godot source fixture, HUD disabled. No input or package assertions.",
        "base":"9fb320c + stagecraft study","take":take,"engine":Engine.get_version_info().string,
        "gpu":RenderingServer.get_video_adapter_name(),"frames":shots}
    var out:=FileAccess.open(dest.path_join("shots.json"),FileAccess.WRITE)
    out.store_string(JSON.stringify(report,"\t"))
    out.close()
    quit()

func actor() -> void:
    var game: Node=(load("res://scenes/main.tscn") as PackedScene).instantiate()
    root.add_child(game)
    while game.booting: await process_frame
    if not game.qa_mode:
        quit(2)
        return
    var world: Node3D=game.get_node("World")
    lens=game.camera
    var stage: Node3D=world.get_node("SeatStage")
    game.set_process(false)
    stage.set_process(false)
    game.profile.settings.overhead=false
    game.hide_modal()
    game.ui.hide()
    game.audience.clear_table()
    game.seats._prepare()
    game.seats.panel.hide()
    var number:=take.left(2).to_int()
    var board:=SeatPositions.start(number)
    game.board=board
    game.apply_camera(false)
    game.view.present(board)
    var baseline: Node3D=(load("res://scenes/Reference.tscn") as PackedScene).instantiate()
    world.add_child(baseline)
    baseline.set_process(false)
    var old_mat:=flat(FileAccess.get_file_as_string("res://art/last_seat/legacy.gdshader"))
    baseline.show_seat(number)
    baseline.set_obstacles(board)
    for m in baseline.find_children("*","MeshInstance3D",true,false):
        if m.material_override and m.material_override.resource_path=="res://assets/seat_art/surface.tres":
            m.material_override=old_mat
    await shot("before","Reference puppet. Original surface, same board and lens.")
    baseline.hide()
    stage.show_seat(number)
    stage.set_obstacles(board)
    stage.reveal(.0,-1)
    await shot("table","Live game viewpoint. No HUD.")
    var cast: Node3D=stage._visitor
    var control=load("res://scripts/view/seat_performer.gd")
    for cue in [&"look",&"understand",&"shift",&"prop",&"withdraw"]:
        control.pose(stage,cast,number,cue,stage._point(19),.137,false)
        await shot(str(cue),"Production lens, sampled cue "+str(cue))
    control.pose(stage,cast,number,&"prop",stage._point(19),.137,false)
    var hand:=cast.get_node("East/Palm") as Node3D
    var aim:=hand.to_global(Vector3(0,.012,.106))
    lens.position=aim+Vector3(-.231,.521,.419)
    lens.look_at(aim)
    lens.fov=37.5
    await shot("hand","Finger, wrist and sleeve detail.")
    if number==20:
        control.gloves(cast,1.)
        await shot("gloved","Wearing the glove")
        control.gloves(cast,.416)
        await shot("peel","Glove pulled over the knuckles")
        control.gloves(cast,.0)
        var glove:=stage.get_node("Room20/Glove1") as MeshInstance3D
        lens.position=glove.global_position+Vector3(-.193,.481,-.431)
        lens.look_at(glove.global_position+Vector3(.0,.024,.044))
        lens.fov=33.
        await shot("empty","Five fingered glove, wrist open")
    if number==14:
        control.pose(stage,cast,number,&"wait",stage._point(19),.137,false)
        var original:=stage.get_node("Room14/Contract/Original") as MeshInstance3D
        var carbon:=stage.get_node("Room14/Contract/Carbon") as MeshInstance3D
        var middle:=Vector3(0.,.766,-.511)
        for sheet in [original,carbon]:
            sheet.show()
            sheet.position=middle+Vector3(-.222 if sheet==original else .222,0,0)
            sheet.rotation=Vector3(.615,0,0)
            sheet.scale=Vector3.ONE*1.62
            sheet.get_node("Bun").show()
        lens.position=middle+Vector3(0,.986,1.131)
        lens.fov=31.
        lens.look_at(middle)
        for f in [0.,.33,.632,.882]:
            var hit: Vector3 = control.tear(original,carbon,f,1.)
            var expected:=original.to_global(Vector3(.137,.006,-.212+.424*f))
            assert(hit.distance_to(expected)<.0008)
            await shot("tear"+str(roundi(f*100)),"Deforming edge, continuous static shader sample")
        control.tear(original,carbon,1.,0.)
        original.hide()
        carbon.hide()
    control.pose(stage,cast,number,&"wait",stage._point(19),.137,false)
    var head:=cast.get_node("Head") as Node3D
    lens.position=head.global_position+Vector3(.33,.273,1.691)
    lens.look_at(head.global_position)
    lens.fov=38.5
    await shot("face","Resting mask.")
    control.pose(stage,cast,number,&"shift",stage._point(19),.137,false)
    await shot("reaction","Received a counter.")
    control.pose(stage,cast,number,&"wait",stage._point(19),.137,false)
    var portrait:=cast.duplicate() as Node3D
    world.add_child(portrait)
    portrait.transform=cast.transform
    stage.hide()
    for n in world.get_children():
        if n is Node3D and n!=portrait and not (n is Light3D or n is Camera3D): n.hide()
    lens.environment=neutral(Color(.061,.053,.073))
    lens.projection=Camera3D.PROJECTION_ORTHOGONAL
    lens.size=2.786
    aim=portrait.global_position+Vector3.UP*1.022
    lens.position=aim+Vector3(0,0,4)
    lens.look_at(aim)
    await shot("front","Orthographic, table removed")
    lens.position=aim+Vector3(4,0,.0)
    lens.look_at(aim)
    await shot("side","Right elevation")
    var ink:=black()
    for m in portrait.find_children("*","MeshInstance3D",true,false):
        m.material_override=ink
    lens.environment=neutral(Color.WHITE)
    lens.position=aim+Vector3(.776,.02,4)
    lens.look_at(aim)
    await shot("silhouette","Black enamel cutout")
    game.seats.shutdown()
    game.audience.shutdown()
    game.counter.shutdown()

func neutral(col: Color) -> Environment:
    var bg := Environment.new()
    bg.background_mode=Environment.BG_COLOR
    bg.background_color=col
    bg.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
    bg.ambient_light_color=Color(.85,.72,.62)
    bg.ambient_light_energy=.299
    return bg

func black() -> ShaderMaterial:
    return flat("shader_type spatial; render_mode unshaded,cull_disabled; void fragment(){ALBEDO=vec3(0.);}")

func cuts() -> void:
    lens=Camera3D.new()
    root.add_child(lens)
    lens.projection=Camera3D.PROJECTION_ORTHOGONAL
    lens.size=4.391
    lens.position=Vector3(0,1.19,4.436)
    var key:=DirectionalLight3D.new()
    root.add_child(key)
    key.rotation=Vector3(-.468,-.742,.068)
    var stock: Array[MeshInstance3D]=[]
    for j in range(3):
        var piece:=MeshInstance3D.new()
        root.add_child(piece)
        piece.position.x=(j-1)*2.448
        piece.rotation.y=.184
        stock.append(piece)
    for person in ["Cook","Binder","Caller"]:
        for style in ["solid","clay"]:
            var clay:=StandardMaterial3D.new()
            clay.albedo_color=Color(.56,.54,.52)
            clay.roughness=.848
            lens.environment=neutral(Color.WHITE if style=="solid" else Color(.091,.092,.097))
            for j in range(3):
                stock[j].mesh=load("res://assets/seat_art/mesh/Draft"+person+"ABC"[j]+".res") as ArrayMesh
                stock[j].material_override=black() if style=="solid" else clay
            await shot(person+"_"+style,"A, B, C. Rough volume study. Constant stance within each cast.")

func history() -> void:
    var game: Node=(load("res://scenes/main.tscn") as PackedScene).instantiate()
    root.add_child(game)
    while game.booting: await process_frame
    if not game.qa_mode:
        quit(2)
        return
    var world: Node3D=game.get_node("World")
    lens=game.camera
    game.set_process(false)
    game.profile.settings.overhead=false
    game.hide_modal()
    game.ui.hide()
    game.audience.clear_table()
    game.seats._prepare()
    game.seats.panel.hide()
    var stage: Node3D=world.get_node("SeatStage")
    stage.set_process(false)
    stage.hide()
    if take.begins_with("values"):
        await values(game,world,stage)
    elif take.begins_with("company"):
        for num in [7,8,9,10,11,12,13,15,16,17,18,19,21]:
            var board:=SeatPositions.start(19 if num==21 else num)
            game.board=board
            game.apply_camera(false)
            game.view.present(board)
            stage.show_seat(num)
            stage.set_obstacles(board)
            stage.reveal(.0,-1)
            await shot("table"+str(num),"Seat "+str(num)+" at rest")
            if num!=17 and num!=19:
                stage.look_at_square(19)
                await shot("study"+str(num),"Reading a landing on square 19")
    elif take.begins_with("north"):
        for theme in ["hall","counter","death"]:
            game.set_theme(theme)
            game.board=ChessRules.from_fen("8/8/8/1K2B1P2/8/2qr1n2/8/8 b - - 0 1")
            game.view.present(game.board)
            var actor: Node3D=world.get_node("Caretaker" if theme=="counter" else "Opponent")
            world.get_node("Opponent").visible=theme!="counter"
            actor.show()
            actor.set_process(false)
            game.apply_camera(false)
            await shot(theme,"Older room, standard lens")
            var head:=actor.get_node("Head") as Node3D
            lens.position=head.global_position+Vector3(.31,.291,1.861)
            lens.look_at(head.global_position)
            lens.fov=38.5
            await shot(theme+"_face","Older room, face and shoulders")
    else:
        for theme in ["hall","ink","death"]:
            game.set_theme(theme)
            world.get_node("Opponent").hide()
            world.get_node("Caretaker").hide()
            game.board=ChessRules.from_fen("8/8/1KQRBNP1/8/8/1kqrbnp1/8/8 b - - 0 1")
            game.view.present(game.board)
            game.profile.settings.overhead=false
            game.apply_camera(false)
            await shot(theme,"Both sides, normal seated view")
            var env: Environment=world.get_node("Environment").environment
            lens.environment=env.duplicate()
            lens.environment.adjustment_enabled=true
            lens.environment.adjustment_saturation=0.
            await shot(theme+"_gray","Same lens and light, no saturation")
            lens.environment=env.duplicate()
            lens.environment.tonemap_exposure=env.tonemap_exposure*.56
            await shot(theme+"_dark","Same lens and light, 56% exposure")
            lens.environment=null
            game.profile.settings.overhead=true
            game.apply_camera(false)
            await shot(theme+"_over","Player overhead camera")
            game.view.present(ChessRules.from_fen("8/8/8/8/1PNBRQK1/8/8/8 b - - 0 1"))
            lens.position=Vector3(.0,.779,1.673)
            lens.fov=40.
            lens.look_at(Vector3(0,.242,.0))
            await shot(theme+"_side","King to pawn at inspection size")
            var isolated:=Node3D.new()
            root.add_child(isolated)
            var ink:=black()
            var metrics: Dictionary={}
            for square in game.view.pieces:
                var p: Node3D=game.view.pieces[square]
                var copy:=p.duplicate() as Node3D
                isolated.add_child(copy)
                copy.global_transform=p.global_transform
                var bounds:=AABB()
                var faces:=0
                for mesh in copy.find_children("*","MeshInstance3D",true,false):
                    mesh.material_override=ink
                    faces+=mesh.mesh.get_faces().size()/3
                    bounds=bounds.merge(mesh.transform*mesh.get_aabb())
                metrics[absi(game.view.state.cells[square])]={
                    "width":bounds.size.x*.79,"height":bounds.size.y*.79,"depth":bounds.size.z*.79,"triangles":faces}
            world.hide()
            lens.environment=neutral(Color.WHITE)
            await shot(theme+"_cut","Silhouette only. Dimensions in board space, square side .54.")
            shots[theme+"_cut"]["geometry_by_kind"]=metrics
            lens.environment=null
            isolated.free()
            world.show()
    game.seats.shutdown()
    game.audience.shutdown()
    game.counter.shutdown()

## Squint study. Quarter linear 3D resolution removes grain while keeping
## the primary shapes, practical sources, depth and plate exposure.
func values(game: Node, world: Node3D, stage: Node3D) -> void:
    var before := root.scaling_3d_scale
    var alg := root.scaling_3d_mode
    root.scaling_3d_mode=Viewport.SCALING_3D_MODE_BILINEAR
    for num in [1,6,14,20,0]:
        stage.clear_stage()
        if num==1 or num==0:
            game.set_theme("hall" if num==1 else "death")
            world.get_node("Opponent").show()
            world.get_node("Opponent").set_process(false)
        else:
            game.seats._prepare()
            game.seats.panel.hide()
            stage.show_seat(num)
        game.board=ChessRules.from_fen("8/8/8/1K2B1P2/8/2qr1n2/8/8 b - - 0 1")
        game.view.present(game.board)
        game.apply_camera(false)
        if num>1:
            stage.set_obstacles(game.board)
            stage.reveal(.0,-1)
        var key: String={0:"death",1:"hall",6:"kitchen",14:"press",20:"guest"}[num]
        lens.environment=world.get_node("Environment").environment.duplicate()
        lens.environment.adjustment_enabled=true
        lens.environment.adjustment_saturation=.0
        root.scaling_3d_scale=.25
        await shot(key+"_small","Gray study at one quarter of each 3D dimension")
        root.scaling_3d_scale=before
        await shot(key+"_gray","Gray study at the full 3D resolution")
        lens.environment=null
        await shot(key,"Production materials. Six pieces in the same positions.")
    root.scaling_3d_mode=alg
