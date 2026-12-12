"""Fixed lighting and camera. Purposefully kept outside the shipping scene."""
from pathlib import Path
def scene(root,Scene):
    s=Scene()
    s.node(None,'Bench')
    s.node('','Camera','Camera3D',(0,.722,1.894),'fov = 38.5\nrotation = Vector3(-0.241,0,0)')
    s.node('','Key','DirectionalLight3D',extras='rotation = Vector3(-0.623, -0.782, 0.12)\nlight_color = Color(1,0.862,0.712,1)\nlight_energy = 1.57\nshadow_enabled = true')
    s.light('','UpperLeft',(-1,.805,1.18),'1,0.915,0.81',.518,2.406)
    s.light('','Kicker',(.806,.527,-.62),'0.32,0.513,1',1.97,2.15)
    for i in range(6): s.mesh('', 'Coupon'+str(i),'Gauge'+str(i),((i-2.5)*.363,.0,0.))
    mat=s.extref('Material','assets/seat_art/workwear.tres','work')
    s.node('','Slate','MeshInstance3D',(0,-.032,0),'mesh = SubResource("Box")')
    s.node('','Wall','MeshInstance3D',(0,.0,-1.0),'mesh = SubResource("Back")')
    s.lines.insert(0,'''[sub_resource type="StandardMaterial3D" id="Mat"]
albedo_color = Color(0.146,0.136,0.154,1)
roughness = 0.81

[sub_resource type="BoxMesh" id="Box"]
size = Vector3(9,0.081,6.0)
material = SubResource("Mat")

[sub_resource type="BoxMesh" id="Back"]
size = Vector3(9,6,0.04)
material = SubResource("Mat")
''')
    s.save(root/'scenes/Bench.tscn')
