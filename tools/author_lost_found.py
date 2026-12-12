"""Offline authoring of the caretaker's counter, costume and accessible controls."""
from pathlib import Path
import math
import re
import stage_workshop as shop

ROOT = Path(__file__).resolve().parents[1]

def write(path,data):
    (ROOT/path).write_text(data,encoding='utf-8')

def vec(*values):
    return 'Vector3(' + ', '.join(f'{x:.5f}' for x in values) + ')'

class Scene:
    def __init__(self, name, kind='Node3D'):
        self.ext, self.resources, self.nodes = [], [], []
        self.node(name, kind, None)
    def external(self, path, kind='PackedScene'):
        item = (path, kind)
        if item not in self.ext: self.ext.append(item)
        return f'ExtResource("{self.ext.index(item)+1}")'
    def res(self, kind, props):
        self.resources.append((kind,props))
        return f'SubResource("R{len(self.resources)}")'
    def node(self, name, kind, parent='.', props=None, instance=None):
        head = f'[node name="{name}"'
        head += f' instance={instance}' if instance else f' type="{kind}"'
        if parent is not None: head += f' parent="{parent}"'
        self.nodes.append(head+']\n'+'\n'.join(f'{k} = {v}' for k,v in (props or {}).items()))
    def box(self, name, size, position, material, parent='.', rotation=None):
        props = {'mesh':self.res('BoxMesh',{'size':vec(*size)}),'position':vec(*position),'material_override':material}
        if rotation: props['rotation'] = vec(*rotation)
        self.node(name,'MeshInstance3D',parent,props)
    def cylinder(self, name, radius, height, position, material, parent='.'):
        self.node(name,'MeshInstance3D',parent,{'mesh':self.res('CylinderMesh',{'top_radius':radius,'bottom_radius':radius,'height':height,'radial_segments':24}),'position':vec(*position),'material_override':material})
    def label(self,name,text,position,parent='.',size=36):
        self.node(name,'Label3D',parent,{'text':'"'+text+'"','position':vec(*position),'font':self.external('assets/fonts/Reading.tres','Font'),'font_size':size,'pixel_size':.00175,'modulate':'Color(0.16,0.12,0.09,1)','outline_size':0,'cast_shadow':0})
    def parts(self,group,items,parent='.'):
        for name,model,finish in items:
            path=model.export(write,'counter_'+group.lower()+'_'+name.lower())
            self.node(name,'MeshInstance3D',parent,{'mesh':self.external(path,'ArrayMesh'),'material_override':self.external('assets/materials/counter_'+finish+'.tres','Material')})
    def save(self,path):
        lines = ['[gd_scene format=3]']
        lines += [f'[ext_resource type="{kind}" path="res://{path}" id="{i+1}"]' for i,(path,kind) in enumerate(self.ext)]
        for i,(kind,props) in enumerate(self.resources):
            lines += [f'\n[sub_resource type="{kind}" id="R{i+1}"]'] + [f'{k} = {v}' for k,v in props.items()]
        lines += ['\n'+node for node in self.nodes]
        (ROOT/path).write_text('\n'.join(lines)+'\n',encoding='utf-8')

def material(name, color, roughness=.8, metal=0, kind=0):
    path=ROOT/f'assets/materials/counter_{name}.tres'
    color_text='Color('+','.join(str(x) for x in color)+',1)'
    path.write_text(f'''[gd_resource type="ShaderMaterial" format=3]
[ext_resource type="Shader" path="res://assets/shaders/surface.gdshader" id="1"]
[resource]
shader = ExtResource("1")
shader_parameter/base_color = {color_text}
shader_parameter/ink_color = {color_text}
shader_parameter/ferryman_color = {color_text}
shader_parameter/material_kind = {kind}
shader_parameter/carved = {1.0 if name in ['ivory','ebony','skin'] else 0.0}
shader_parameter/grain = 0.65
shader_parameter/roughness_amount = {roughness}
shader_parameter/metallic_amount = {metal}
''',encoding='utf-8')

def build():
    # Three authored tests retained for repeatable GPU material comparisons.
    for name,color in [('walnut',(.23,.112,.057)),('honey',(.34,.205,.108)),('smoked',(.102,.085,.069))]: material(name,color,.71)
    material('brass',(.655,.502,.279),.56,.48,4)
    material('paper',(.744,.673,.525),.94,0,1)
    material('carbon',(.048,.086,.112),.9,0,1)
    material('cloth',(.145,.247,.302),.91,0,3)
    material('cuff',(.517,.464,.334),.87,0,3)
    material('skin',(.58,.411,.278),.71)
    material('ivory',(.82,.743,.541),.71)
    material('ebony',(.122,.147,.168),.69)
    material('hair',(.438,.437,.414),.91,0,3)
    material('leather',(.331,.228,.139),.79)
    material('trim',(.102,.155,.211),.89,0,3)
    material('glazing',(.151,.328,.383),.92,0,5)
    material('light',(1,.731,.386),.92,0,5)
    material('maple',(.55,.47,.32),.84)
    author_return_pawns()
    s=Scene('LostFound')
    mats={name:s.external('assets/materials/counter_'+name+'.tres','Material') for name in ['walnut','honey','smoked','brass','paper','carbon','cloth','cuff']}
    s.box('CounterTop',(3.26,.15,3.0),(0,.025,0),mats['walnut'])
    s.box('CounterFront',(3.2,.45,.12),(0,-.24,1.48),mats['walnut'])
    for x in [-1.59,1.59]: s.box('Edge'+str(x),(.025,.035,3.0),(x,.11,0),mats['brass'])
    s.box('Floor',(14,.1,14),(0,-1.65,0),mats['smoked'])
    s.box('BackWall',(12,5,.16),(0,.8,-4.1),mats['cloth'])
    s.parts('archive',shop.archive_back())
    s.parts('linings',shop.linings())
    drawer=Scene('CaseDrawer')
    drawer.parts('drawer',shop.cabinetwork())
    drawer.save('scenes/world/case_drawer.tscn')
    for side in [-1,1]:
        s.node('CounterLight'+str(side),'OmniLight3D','.',{'position':vec(side*1.37,1.232,-2.23),'light_color':'Color(1,0.736,0.461,1)','light_energy':1.54,'omni_range':2.71})
        x=side*2.55
        s.box('Cabinet'+str(side),(1.85,3.1,.65),(x,.0,-3.3),mats['smoked'])
        for row in range(7):
            for col in range(3):
                dx=x+(col-1)*.59; y=-1.29+row*.44
                name=f'Drawer{side}_{row}_{col}'
                # Different pulls give shadows and the impression that someone works here.
                depth = .06 if (row+col*2+side*3)%9 == 0 else .0
                s.node(name,'Node3D','.',{'position':vec(dx, y,-2.92+depth)},s.external('scenes/world/case_drawer.tscn'))
                s.label('Number',str(100+row*3+col+(21 if side==1 else 0)),(0,.056,.192),name,size=33)
        for j in range(2):
            s.box('DrawerSlip'+str(side)+'_'+str(j),(.35,.024,.32),(.037*j,.168+j*.025,0),
                  mats['paper' if j else 'carbon'],'Drawer'+str(side)+'_4_1',(0,.144*j,0))
    s.node('Portrait','SpotLight3D','.',{'position':vec(-.561,2.302,-.431),'rotation':vec(-.46,-.411,0),'light_color':'Color(0.97,0.885,0.746,1)','light_energy':1.2,'spot_range':3.0,'spot_angle':37.0})
    for name,x,z,side in [('WhiteSlot',-1.32,-.24,1),('BlackSlot',1.32,.05,-1)]:
        s.node(name,'Node3D','.',{'position':vec(x,.13,z)})
        s.box('Tray',(.43,.025,.72),(0,-.02,0),mats['carbon'],name)
        for dx in [-.222,.222]: s.box('Rim'+str(dx),(.018,.045,.74),(dx,0,0),mats['brass'],name)
        for dz in [-.36,.36]:
            s.box('End'+str(dz),(.43,.044,.024),(0,0,dz),mats['honey'],name)
        s.cylinder('Socket',.116,.006,(0,-.004,0),mats['brass'],name)
        s.cylinder('Bed',.103,.003,(0,-.001,0),mats['smoked'],name)
        s.node('Pawn','Node3D',name,{'scale':vec(.38,.38,.38),'rotation':vec(0,math.pi if side==1 else 0,0)},s.external('scenes/pieces/'+('white' if side==1 else 'black')+'_return_1.tscn'))
        s.box('Ticket',(.27,.007,.20),(0,.003,.235),mats['paper'],name)
        for dz in [-.074,.074]:
            s.box('Rule'+str(dz),(.23,.001,.008),(0,.004,dz),mats['honey'],name+'/Ticket')
        for j in range(4):
            s.box('Pin'+str(j),(.015,.002,.009),(-.12,.004,-.042+.028*j),mats['carbon'],name+'/Ticket')
        for layer in range(3): s.box('Layer'+str(layer),(.27,.0015,.20),(layer*.001,-.003-layer*.0017,0),mats['carbon'] if layer==1 else mats['paper'],name+'/Ticket')
        s.cylinder('Used',.033,.009,(0,.011,.23),mats['carbon'],name)
        s.node('Halo','Node3D',name,{'visible':'false'},s.external('scenes/effects/marker.tscn'))
    s.node('Folio','Node3D','.',{'position':vec(0,.088,1.27)})
    s.box('Base',(1.095,.04,.367),(0,0,.02),mats['smoked'],'Folio')
    s.box('Lip',(1.10,.052,.019),(0,.011,.206),mats['honey'],'Folio')
    s.box('Edge',(1.09,.005,.022),(0,.037,.206),mats['brass'],'Folio')
    s.box('Pull',(.18,.034,.054),(0,.012,.231),mats['brass'],'Folio')
    for name,x in [('TicketLeft',-.27),('TicketRight',.27)]:
        s.node(name,'Node3D','.',{'position':vec(x,.135,1.27),'scale':vec(1,1,.75)})
        s.box('Paper',(.48,.012,.32),(0,0,0),mats['paper'],name)
        s.box('CopyLayer',(.48,.007,.32),(.003,-.009,0),mats['carbon'],name,(0,.009,0))
        s.box('Tissue',(.48,.005,.32),(-.001,-.014,-.003),mats['paper'],name,(0,-.021,0))
        s.parts('receipt',shop.receipt(),name)
        s.box('Notch',(.035,.015,.05),(.228 if name=='TicketLeft' else -.228,0,-.06),mats['carbon'],name)
    s.node('Promotion','Node3D','.',{'position':vec(0,.174,1.432),'visible':'false'})
    s.box('Rack',(1.55,.022,.315),(0,-.016,0),mats['smoked'],'Promotion')
    for k in [-1,1]:
        s.box('Moulding'+str(k),(1.556,.021,.015),(0,-.009,.151*k),mats['brass'],'Promotion')
    for i,kind in enumerate([5,4,3,2]):
        s.cylinder('Socket'+str(i),.137,.007,((i-1.5)*.37,-.003,0),mats['brass'],'Promotion')
        s.cylinder('Pad'+str(i),.122,.006,((i-1.5)*.37,-.001,0),mats['cuff'],'Promotion')
        s.node('P'+str(i),'Node3D','Promotion',{'position':vec((i-1.5)*.37,0,0),'scale':vec(.348,.348,.348)},s.external(f'scenes/pieces/black_{kind}.tscn'))
    s.node('Swatches','Node3D','.',{'visible':'false','position':vec(0,.14,1.22)})
    for i,name in enumerate(['walnut','honey','smoked']): s.box(name,(.54,.02,.32),((i-1)*.63,0,0),mats[name],'Swatches')
    s.save('scenes/world/lost_found.tscn')
    keepsake=Scene('Keepsake')
    keepsake.node('Ticket','Node3D','.',{'scale':vec(1.225,1,1.045)})
    keepsake.box('TicketStock',(.48,.012,.32),(0,0,0),keepsake.external('assets/materials/counter_paper.tres','Material'),'Ticket')
    keepsake.parts('receipt',shop.receipt(),'Ticket')
    keepsake.box('Notch',(.057,.017,.056),(.285,0,-.062),keepsake.external('assets/materials/counter_carbon.tres','Material'))
    keepsake.node('Pawn','Node3D','.',{'scale':vec(.495,.495,.495),'rotation':vec(0,math.pi,0)},keepsake.external('scenes/pieces/white_return_1.tscn'))
    keepsake.save('scenes/world/keepsake.tscn')
    author_actor()
    author_ui()
    author_captured_rook()
    integrate()

def author_captured_rook():
    s=Scene('CapturedRook')
    s.nodes[0]+='\nscale = Vector3(0.395,0.395,0.395)'
    s.node('Rook',None,'.',{'position':vec(0,-.24,0)},instance=s.external('scenes/pieces/white_4.tscn'))
    s.node('BottomSeal','Label3D','.',{'text':'"炮"','font':s.external('assets/fonts/Reading.tres','Font'),'font_size':120,'pixel_size':.00225,'position':vec(0,-.245,0),'rotation':vec(math.pi/2,0,0),'modulate':'Color(0.63,0.056,0.012,1)','outline_size':0,'double_sided':'false','no_depth_test':'false','cast_shadow':0})
    s.save('scenes/world/captured_rook.tscn')

def author_return_pawns():
    from carving import Cut
    source=(ROOT/'assets/models/carved_hall_1_carving.obj').read_text(encoding='utf-8')
    points=[]
    for line in source.splitlines():
        if line.startswith('v '):
            x,y,z=map(float,line.split()[1:])
            if y<.075 and z>.07 and abs(x)<.035: z-=.035
            line=f'v {x:.5f} {y:.5f} {z:.5f}'
        points.append(line)
    (ROOT/'assets/models/carved_counter_repaired_pawn.obj').write_text('\n'.join(points)+'\n',encoding='utf-8')
    seam=Cut()
    seam.turn([(.075,.162),(.079,.167),(.086,.167),(.091,.160)],48)
    def write(path,data): (ROOT/path).write_text(data,encoding='utf-8')
    seam_path=seam.export(write,'counter_repair_seam')
    for color in ['white','black']:
        s=Scene('ReturnedPawn')
        s.node('Carving','MeshInstance3D','.',{'mesh':s.external('assets/models/carved_counter_repaired_pawn.obj','ArrayMesh'),'material_override':s.external('assets/materials/counter_'+('ivory' if color=='white' else 'ebony')+'.tres','Material')})
        s.node('RepairSeam','MeshInstance3D','.',{'mesh':s.external(seam_path,'ArrayMesh'),'material_override':s.external('assets/materials/counter_cuff.tres','Material')})
        s.save('scenes/pieces/'+color+'_return_1.tscn')

def author_actor():
    from carving import _cloak, Cut
    uniform=Cut()
    _cloak(uniform,Cut(),Cut(),False,crest=False)
    pieces = shop.keeper_head() + shop.keeper_costume()
    pieces.append(('Coat',uniform,'cloth'))
    parts = [(part,mesh.export(write,'counter_'+part.lower()),finish) for part,mesh,finish in pieces]
    text=(ROOT/'scenes/world/listener.tscn').read_text(encoding='utf-8')
    additions=['[ext_resource type="Font" path="res://assets/fonts/Reading.tres" id="counter_font"]']
    for name in ['cloth','cuff','skin','carbon','brass','ivory','hair','paper','trim','leather']:
        additions.append(f'[ext_resource type="Material" path="res://assets/materials/counter_{name}.tres" id="counter_{name}"]')
    for part,path,_ in parts:
        additions.append(f'[ext_resource type="ArrayMesh" path="res://{path}" id="counter_{part.lower()}_mesh"]')
    text=text.replace('\n[sub_resource', '\n'+'\n'.join(additions)+'\n\n[sub_resource',1)
    chunks=re.split(r'(?=\[node )',text)
    for i,chunk in enumerate(chunks):
        if not chunk.startswith('[node'): continue
        name=re.search('name="([^"]+)"',chunk)[1]
        if name in ['MortalReedHat','MortalHatCord','MortalTassel','MortalClasp','MortalSignet','MortalStole','MortalMask','MortalFaceCuts','MortalLacquer','MortalDrape','MortalStitches']:
            chunks[i]=re.sub('visible = true','visible = false',chunk);continue
        if name=='Head':
            chunks[i]=re.sub(r'scale = [^\n]+','scale = '+vec(.8,.8,.8),chunk)
        material_name=None
        if name.startswith('Mortal'):
            material_name='cloth'
            if 'Cuff' in name: material_name='cuff'
            elif 'Forearm' in name: material_name='trim'
            elif 'Finger' in name or 'Palm' in name or name=='MortalVeil': material_name='skin'
            if 'Finger' in name and ('Index' in chunk or 'Thumb' in chunk): material_name='carbon'
        if material_name:
            chunks[i]=re.sub(r'material_override = [^\n]+',f'material_override = ExtResource("counter_{material_name}")',chunk)
        if name=='MortalVeil': chunks[i]=re.sub(r'mesh = [^\n]+','mesh = ExtResource("counter_face_mesh")',chunks[i])
        if name=='MortalMantle': chunks[i]=re.sub(r'mesh = [^\n]+','mesh = ExtResource("counter_coat_mesh")',chunks[i])
    text=''.join(chunks).replace('[node name="Listener"','[node name="Caretaker"',1)
    # Brass and horn buttons deliberately differ in diameter and position.
    resources='''
[sub_resource type="CylinderMesh" id="CounterButtonA"]
top_radius = 0.028
bottom_radius = 0.028
height = 0.012
[sub_resource type="CylinderMesh" id="CounterButtonB"]
top_radius = 0.020
bottom_radius = 0.020
height = 0.013
'''
    text=text.replace('[node name="Caretaker"',resources+'\n[node name="Caretaker"',1)
    text+='''
[node name="Nameplate" type="Label3D" parent="."]
position = Vector3(0,1.075,0.405)
text = "保管员"
font = ExtResource("counter_font")
font_size = 38
pixel_size = 0.0022
modulate = Color(0.89,0.79,0.54,1)
outline_size = 0
cast_shadow = 0
[node name="BrassButton" type="MeshInstance3D" parent="RightArm/Hand"]
position = Vector3(-0.054, 0.173, -0.16)
mesh = SubResource("CounterButtonA")
material_override = ExtResource("counter_brass")
[node name="HornButton" type="MeshInstance3D" parent="RightArm/Hand"]
position = Vector3(0.03, 0.183, -0.17)
mesh = SubResource("CounterButtonB")
material_override = ExtResource("counter_carbon")
'''
    for part,path,finish in parts:
        if part in ('Face','Coat'): continue
        parent='Head' if part in ('Features','Hair','Cap','Band','Rims','Light') else '.'
        text+=f'[node name="{part}" type="MeshInstance3D" parent="{parent}"]\nmesh = ExtResource("counter_{part.lower()}_mesh")\nmaterial_override = ExtResource("counter_{finish}")\n'
    (ROOT/'scenes/world/caretaker.tscn').write_text(text,encoding='utf-8')

def author_ui():
    s=Scene('LostFoundTools','VBoxContainer')
    s.nodes[0]+='\nvisible = false\nanchors_preset = 0\noffset_left = 28.0\noffset_top = 282.0\noffset_right = 324.0\noffset_bottom = 610.0\nmouse_filter = 2\ntheme_override_constants/separation = 8'
    s.node('Actions','VBoxContainer')
    for name,label in [('Return','拿起黑兵 [R]'),('Record','对一对票'),('Fork','把那手换掉看看'),('Demo','炮怎么隔子？'),('Back','上一手 ←'),('Forward','下一手 →'),('Close','收起棋谱 [Esc]')]:
        s.node(name,'Button','Actions',{'text':'"'+label+'"','custom_minimum_size':'Vector2(0,40)'})
    s.node('Promotion','VBoxContainer','.',{'visible':'false','theme_override_constants/separation':7})
    s.node('Reason','Label','Promotion',{'text':'"它可以成为……"','autowrap_mode':3,'custom_minimum_size':'Vector2(280,60)'})
    s.node('Choices','GridContainer','Promotion',{'columns':2})
    for i in range(4): s.node('P'+str(i),'Button','Promotion/Choices',{'text':'"升变"','custom_minimum_size':'Vector2(140,46)'})
    s.node('Cancel','Button','Promotion',{'text':'"放回手里 [Esc]"'})
    s.save('scenes/ui/lost_found_tools.tscn')

def integrate():
    main=ROOT/'scenes/main.tscn'
    text=main.read_text(encoding='utf-8')
    if 'id="keepsake"' not in text:
        text=text.replace('[sub_resource','[ext_resource type="PackedScene" path="res://scenes/world/keepsake.tscn" id="keepsake"]\n\n[sub_resource',1)
        text+='\n[node name="Keepsake" parent="World" instance=ExtResource("keepsake")]\nvisible = false\nposition = Vector3(0,0.104,1.30)\n'
    text=text.replace('path="res://scenes/pieces/white_1.tscn"','path="res://scenes/pieces/white_return_1.tscn"')
    if 'id="captured_rook"' not in text:
        text=text.replace('[sub_resource','[ext_resource type="PackedScene" path="res://scenes/world/captured_rook.tscn" id="captured_rook"]\n\n[sub_resource',1)
        text+='\n[node name="CapturedRook" parent="World" instance=ExtResource("captured_rook")]\nvisible = false\nposition = Vector3(-1.32,0.37,-0.1)\n'
    text=text.replace('Vector3(-1.32,.37,-.1)','Vector3(-1.32,0.37,-0.1)')
    if 'id="counter_room"' not in text:
        refs='''[ext_resource type="PackedScene" path="res://scenes/world/lost_found.tscn" id="counter_room"]
[ext_resource type="PackedScene" path="res://scenes/world/caretaker.tscn" id="caretaker"]
[ext_resource type="PackedScene" path="res://scenes/ui/lost_found_tools.tscn" id="counter_ui"]
'''
        text=text.replace('[sub_resource',refs+'\n[sub_resource',1)
        text+='''
[node name="LostFound" parent="World" instance=ExtResource("counter_room")]
visible = false
[node name="Caretaker" parent="World" instance=ExtResource("caretaker")]
position = Vector3(0,-0.05,-1.65)
visible = false
[node name="LostFoundTools" parent="UI/Root" instance=ExtResource("counter_ui")]
'''
    main.write_text(text,encoding='utf-8')

if __name__=='__main__': build()
