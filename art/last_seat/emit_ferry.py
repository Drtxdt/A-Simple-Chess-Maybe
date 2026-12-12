"""Static scene authoring for the six borrowed silhouettes."""
from pathlib import Path
import shutil
def emit(out, author, Scene):
    dest=out/'assets/seat_art/ferry'
    dest.mkdir(exist_ok=True,parents=True)
    for team,stone in [('white','Bone'),('black','Onyx')]:
        for k in range(1,7):
            s=Scene()
            s.node(None,'Piece')
            s.mesh('','Carving','Ferry'+stone+str(k))
            s.save(dest/f'{team}_{k}.tscn')
    for name in ('mirror','tide'):
        shutil.copyfile(author/(name+'.gdshader'),dest/(name+'.gdshader'))
        (dest/(name+'.tres')).write_text(f"""[gd_resource type="ShaderMaterial" format=3]
[ext_resource type="Shader" path="res://assets/seat_art/ferry/{name}.gdshader" id="shader"]
[resource]
shader = ExtResource("shader")
""")
    s=Scene()
    s.node(None,'Shoal',pos=(0,.548,0))
    s.extref('Material','assets/seat_art/ferry/mirror.tres','wake')
    s.extref('Material','assets/seat_art/ferry/tide.tres','tide')
    s.lines.insert(0,'\n[sub_resource type="PlaneMesh" id="pool"]\nsize = Vector2(55,55)')
    for sign in (-1,1):
        for i,(x,z,k) in enumerate([(1.76,-1.74,1.),(3.21,-4.5,.84),(4.65,-7.1,.65),(7.41,-11.2,.5)]):
            key=str(sign)+'_'+str(i)
            s.mesh('','Lamp'+key,'FerryLamp',(x*sign,0,z),extras=f'scale = Vector3({k},{k},{k})',shadow=False)
            s.extref('ArrayMesh','assets/seat_art/mesh/FerryWake.res','shadow')
            s.node('','Wake'+key,'MeshInstance3D',(x*sign,0,z),
                f'mesh = ExtResource("shadow")\ncast_shadow = 0\nmaterial_override = ExtResource("wake")\nscale = Vector3({k},{-k},{k})')
            if i==0:
                s.light('','Pearl'+key,(x*sign,.36,z),'0.4, 0.817, 1.0',.74,2.78)
    s.node('','Tide','MeshInstance3D',extras='mesh = SubResource("pool")\nmaterial_override = ExtResource("tide")\ncast_shadow = 0')
    s.save(dest/'shoal.tscn')
