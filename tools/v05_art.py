"""Apply the Blender exports after tools/author_scene.py & author_lost_found.py.

No Blender installation needed for this step. Reapplying is idempotent.
"""
import json
import re
import shutil
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT/'art'
DATA = json.loads((SOURCE/'bindings.json').read_text(encoding='utf8'))
FONT = 'assets/fonts/Reading.tres'


def write(file, body):
    dest = ROOT/file
    dest.parent.mkdir(parents=True,exist_ok=True)
    dest.write_text(body.strip()+'\n',encoding='utf8',newline='\n')


def col(code):
    return 'Color('+', '.join(f'{int(code[i:i+2],16)/255:.5f}' for i in (0,2,4))+', 1)'


def vec(p):
    return 'Vector3('+', '.join(f'{x:.6f}' for x in p)+')'


def materials():
    for name, (warm,wash,kind,metal,roughness,grain) in DATA['palette'].items():
        write(f'assets/materials/v05_{name}.tres',f'''
[gd_resource type="ShaderMaterial" format=3]
[ext_resource type="Shader" path="res://assets/shaders/surface.gdshader" id="1"]
[resource]
shader = ExtResource("1")
shader_parameter/base_color = {col(warm)}
shader_parameter/ink_color = {col(wash)}
shader_parameter/ferryman_color = {col(warm)}
shader_parameter/carved = {float(kind==0)}
shader_parameter/material_kind = {kind}
shader_parameter/grain = {grain}
shader_parameter/roughness_amount = {roughness}
shader_parameter/metallic_amount = {metal}
''')


class Scene:
    def __init__(self, root=None):
        self.deps={}
        self.nodes=[]
        if root:
            self.nodes.append(f'[node name="{root}" type="Node3D"]\n')

    def ext(self, path, kind):
        assert (ROOT/path).exists(), path
        key = 'north_'+Path(path).stem
        self.deps[key]=f'[ext_resource type="{kind}" path="res://{path}" id="{key}"]'
        return f'ExtResource("{key}")'

    def model(self, name, parent, key, mat, visibility=None):
        mesh=self.ext(f'assets/models/v05_{key}.obj','ArrayMesh')
        material=self.ext(f'assets/materials/{mat}.tres','Material')
        result=f'[node name="{name}" type="MeshInstance3D" parent="{parent}"]\n'
        result+=f'mesh = {mesh}\nmaterial_override = {material}\n'
        if visibility is not None:
            result+='visible = '+str(visibility).lower()+'\n'
        return result

    def label(self, text, size, pos, tint, name='Glyph'):
        font=self.ext(FONT,'FontVariation')
        self.nodes.append(f'''[node name="{name}" type="Label3D" parent="."]
text = "{text}"
font = {font}
font_size = 120
pixel_size = {size:.7f}
position = {vec(pos)}
rotation = Vector3(-1.570796, 0, 0)
modulate = {col(tint)}
outline_size = 1
outline_modulate = {col(tint)}
double_sided = false
no_depth_test = false
cast_shadow = 0
render_priority = 1
''')

    def resources(self):
        return '\n'.join(self.deps[k] for k in sorted(self.deps))+'\n'

    def save(self, dest):
        write(dest,'[gd_scene format=3]\n\n'+self.resources()+'\n'+'\n'.join(self.nodes))


def props():
    for root,pieces in DATA['props'].items():
        scene=Scene(root)
        if root=='FieldBox':
            scene.nodes.append('''[node name="Lid" type="Node3D" parent="."]
position = Vector3(0, 0.08, -0.119)
rotation = Vector3(-1.9, 0, 0)
''')
            for child,i,x in [('Cannon',7,-.105),('Horse',8,.105)]:
                ref=scene.ext(f'scenes/pieces/white_{i}.tscn','PackedScene')
                scene.nodes.append(f'''[node name="{child}" parent="." instance={ref}]
position = Vector3({x}, 0.04, 0)
scale = Vector3(0.344, 0.21, 0.344)
''')
        else:
            scene.label('~interface.north_pass_fort',.00058,(.0,.047,-.041),'4c2a1a','Fort')
            scene.label('~interface.north_pass_service',.00042,(.0,.047,.058),'8f321c','Service')
        for parent,name,key,mat in pieces:
            scene.nodes.append(scene.model(name,parent,key,'v05_'+mat))
        scene.save('scenes/world/'+('field_box' if root=='FieldBox' else 'north_pass')+'.tscn')


def effects():
    for kind, records in DATA['splits'].items():
        scene=Scene('Break')
        for i, record in enumerate(records):
            node='Cleaving'+str(i)
            scene.nodes.append(f'''[node name="{node}" type="Node3D" parent="."]
position = {vec(record['center'])}
metadata/center = {vec(record['center'])}
metadata/angle = {record['angle']:.6f}
''')
            for mat,key in record['layers'].items():
                material={'ivory':'white','brass':'gold','cut':'v05_cut'}[mat]
                scene.nodes.append(scene.model(mat.title(),node,key,material))
        scene.save(f'scenes/effects/v05_break_{kind}.tscn')


def chess():
    for side in ('white','black'):
        for family in ('hall','ink','death'):
            path='scenes/pieces/'+('' if family=='hall' else family+'/')
            for i in range(1,9):
                body,trim=side,'gold'
                if family=='ink':
                    body,trim=f'wash_{side}_body',f'wash_{side}_trim'
                elif family=='death':
                    body,trim='death_'+side,'death_gold'
                if i>=7:
                    trim='wash_cinnabar' if family=='ink' else 'v05_seal'
                scene=Scene('Piece')
                scene.nodes.append(scene.model('Carving','.',f'{family}_{i}_body',body))
                scene.nodes.append(scene.model('Inlay','.',f'{family}_{i}_inlay',trim))
                if i>=7:
                    scene.label('炮' if i==7 else '馬',.00255,(0,.18,0),'a71406' if side=='white' else 'ee6331')
                scene.save(path+f'{side}_{i}.tscn')
        scene=Scene('ReturnedPawn')
        scene.nodes.append(scene.model('Carving','.','hall_1_body','counter_'+('ivory' if side=='white' else 'ebony')))
        scene.nodes.append(scene.model('Inlay','.','hall_1_inlay','counter_brass'))
        scene.nodes.append(scene.model('RepairSeam','.','mended','v05_brass'))
        scene.save(f'scenes/pieces/{side}_return_1.tscn')


def actors():
    for src in (SOURCE/'hands').glob('gauntlet_*.obj'):
        shutil.copyfile(src,ROOT/'assets/models'/('carved_'+src.name))
    for actor,parts in DATA['actors'].items():
        scene=Scene()
        dest=f'scenes/world/{actor}.tscn'
        source=(ROOT/dest).read_text(encoding='utf8')
        source=re.sub(r'^\[ext_resource .* id="north_\w+"\]\n','',source,flags=re.M)
        replacements={}
        for parent,name,key,mat in parts:
            body=scene.model(name,parent,key,'v05_'+mat,not (name.startswith('Ferryman') or
                              'Reach' in name or name.endswith('MovingCuff')))
            if name.endswith('MovingCuff'):
                body+='position = Vector3(0, 0.07, -0.163)\nrotation = Vector3(1.570796, 0, 0)\n'
            replacements[(parent,name)]=body
        blocks=re.split(r'(?=^\[node )',source,flags=re.M)
        result=[]
        for block in blocks:
            header=re.match(r'\[node name="([^"]+)"[^\]]*? parent="([^"]+)"',block)
            if header:
                name,parent=header.groups()
                if (parent,name) in replacements:
                    result.append(replacements.pop((parent,name))+'\n')
                    continue
                if name in ('Little','Index','Ring','Middle'):
                    # The thumb and index oppose each other. Keep the old
                    # finger pivots and animation names, correct handedness.
                    x=(1.5-('Little','Ring','Middle','Index').index(name))*.051
                    if parent.startswith('LeftArm'): x=-x
                    block=re.sub(r'^position = .+$','position = '+vec((x,-.008,.069)),block,flags=re.M)
                if actor=='caretaker' and name=='Nameplate':
                    block=re.sub(r'^text = .+$','text = "~speakers.clerk"',block,flags=re.M)
                if actor=='caretaker' and name=='Hair':
                    block=re.sub(r'^visible = .+\n','',block,flags=re.M).rstrip()+'\nvisible = false\n\n'
            result.append(block)
        text=''.join(result).rstrip()+'\n'
        if replacements:
            text+='\n'+'\n'.join(replacements.values())
        at=text.index('[ext_resource ')
        write(dest,text[:at]+scene.resources()+text[at:])


if __name__=='__main__':
    materials()
    chess()
    props()
    effects()
    actors()
    print('North Pass applied', DATA['statistics'])
