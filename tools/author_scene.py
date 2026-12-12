"""Author real editable .tscn/.tres assets, never a runtime room builder.
After the composition pass run tools/author_lost_found.py to integrate chapter II.
"""
from pathlib import Path
import json, math, random, sys, re

ROOT=Path(__file__).resolve().parents[1]
random.seed(1472)

def write(path,text):
    if '--only-listener' in sys.argv and path != 'scenes/world/listener.tscn' and not path.startswith(('assets/models/carved_mortal_', 'assets/models/carved_ferryman_', 'assets/models/carved_listener_')):
        return
    if '--only-composition' in sys.argv and path not in ('scenes/main.tscn','scenes/world/listener.tscn') and not path.startswith(('assets/models/carved_mortal_', 'assets/models/carved_ferryman_', 'assets/models/carved_listener_')):
        return
    dest=ROOT/path; dest.parent.mkdir(parents=True,exist_ok=True); dest.write_text(text,encoding='utf-8')
def v(x,y,z): return f'Vector3({x:.5f}, {y:.5f}, {z:.5f})'
def c(r,g,b,a=1): return f'Color({r}, {g}, {b}, {a})'

class Scene:
    def __init__(self,root,typ='Node3D',script=None):
        self.ext=[];self.res=[];self.nodes=[];self.n=0
        self.node(root,typ,None,{'script':self.external(script,'Script')} if script else {})
    def external(self,path,typ='PackedScene'):
        for idx,(p,t) in enumerate(self.ext):
            if p==path:return f'ExtResource("{idx+1}")'
        self.ext.append((path,typ));return f'ExtResource("{len(self.ext)}")'
    def resource(self,typ,props):
        self.n+=1;rid=f'R{self.n}';self.res.append((rid,typ,props));return f'SubResource("{rid}")'
    def node(self,name,typ,parent='.',props=None,instance=None):
        self.nodes.append((name,typ,parent,props or {},instance));return name if parent=='.' else f'{parent}/{name}'
    def mesh(self,name,parent,kind,params,pos=(0,0,0),material=None,scale=None,rotation=None):
        mesh=self.resource(kind,params)
        props={'mesh':mesh,'position':v(*pos)}
        if material:props['material_override']=material
        if scale:props['scale']=v(*scale)
        if rotation:props['rotation']=v(*rotation)
        self.node(name,'MeshInstance3D',parent,props)
    def save(self,path):
        lines=['[gd_scene format=3]','']
        for i,(p,t) in enumerate(self.ext):lines += [f'[ext_resource type="{t}" path="res://{p}" id="{i+1}"]']
        for rid,typ,props in self.res:
            lines += ['',f'[sub_resource type="{typ}" id="{rid}"]']+[f'{k} = {val}' for k,val in props.items()]
        for name,typ,parent,props,instance in self.nodes:
            head=f'[node name="{name}"'
            if not instance:head+=f' type="{typ}"'
            if parent is not None:head+=f' parent="{parent}"'
            if instance:head+=f' instance={instance}'
            lines+=['',head+']']+[f'{k} = {val}' for k,val in props.items()]
        write(path,'\n'.join(lines)+'\n')

def material(name,base,ink,grain=1,metal=0):
    death = {'light':(.42,.54,.57),'dark':(.102,.184,.211),'gold':(.54,.81,.84),
             'wood':(.045,.088,.113)}.get(name,base)
    relief = 1 if name.split('_')[-1] in ['white','black','gold'] else 0
    kind = 2 if name.startswith('death_') or name=='stone' else (1 if name.startswith('ink_') or name=='page' else (3 if name in ('robe','hair','sash','reed','glove','velvet','brocade') else (4 if name=='gold' else 0)))
    if name in ['amber','blueglass','skylight']: kind = 5
    write(f'assets/materials/{name}.tres',f'''[gd_resource type="ShaderMaterial" load_steps=2 format=3]
[ext_resource type="Shader" path="res://assets/shaders/surface.gdshader" id="1"]
[resource]
shader = ExtResource("1")
shader_parameter/base_color = {c(*base)}
shader_parameter/ink_color = {c(*ink)}
shader_parameter/grain = {grain}
shader_parameter/ferryman_color = {c(*death)}
shader_parameter/carved = {relief}.0
shader_parameter/material_kind = {kind}
shader_parameter/metallic_amount = {metal}
shader_parameter/roughness_amount = {0.51 if metal > 0.1 else 0.83}
''')

for args in [
 ('wood',(.239,.134,.091),(.60,.60,.54),1,0),
 ('dark',(.159,.099,.075),(.394,.452,.424),1,0),
 ('light',(.65,.516,.36),(.861,.826,.717),1,0),
 ('black',(.109,.139,.165),(.052,.057,.049),.73,.019),
 ('white',(.844,.753,.556),(.87,.85,.72),.47,.005),
 ('gold',(.72,.528,.262),(.24,.27,.22),.15,.57),
 ('robe',(.109,.154,.176),(.28,.30,.28),.3,0),
 ('velvet',(.248,.086,.132),(.307,.279,.285),.4,0),
 ('brocade',(.55,.377,.176),(.507,.479,.385),.4,.15),
 ('amber',(.737,.501,.232),(.612,.568,.492),.08,0),
 ('blueglass',(.118,.248,.281),(.302,.394,.404),.03,0),
 ('skylight',(.841,.785,.583),(.601,.619,.549),.05,0),
 ('parquet',(.464,.394,.248),(.657,.612,.493),.79,0),
 ('skin',(0.44,0.31,0.21),(0.57,0.56,0.48),0.1,0),
 ('stone',(0.095,0.10,0.11),(0.68,0.69,0.64),0.8,0),
 ('page',(0.73,0.65,0.47),(0.85,0.84,0.77),0.2,0),
 ('hair',(0.055,0.038,0.027),(0.10,0.12,0.12),0.5,0),
 ('sash',(.379,.122,.089),(.195,.239,.202),.26,0),
 ('reed',(.47,.308,.137),(.63,.627,.472),.23,0),
 ('glove',(.205,.151,.105),(.34,.32,.25),.16,0),
 ('ink_black',(.064,.116,.105),(.064,.112,.115),.14,0),
 ('ink_white',(.981,.932,.79),(.961,.899,.752),.16,0),
 ('ink_gold',(.265,.283,.237),(.226,.255,.21),.11,0),
 ('death_black',(.118,.156,.173),(.092,.132,.148),.24,.015),
 ('death_white',(.77,.796,.727),(.77,.79,.71),.16,.005),
 ('death_gold',(.365,.497,.505),(.32,.43,.44),.13,.04),
]:material(*args)

def mat(s,name):return s.external('assets/materials/'+name+'.tres','Material')

write('assets/fonts/Reading.tres', '''[gd_resource type="FontVariation" load_steps=2 format=3]
[ext_resource type="FontFile" path="res://assets/fonts/NotoSansSC.ttf" id="1"]
[resource]
base_font = ExtResource("1")
variation_opentype = {2003265652: 500.0}
''')
def cyl(s,name,parent,r,h,y,material,r_top=None,x=0,z=0,segments=24):
    s.mesh(name,parent,'CylinderMesh',{'top_radius':r if r_top is None else r_top,'bottom_radius':r,'height':h,'radial_segments':segments},(x,y,z),material)
def ball(s,name,parent,r,pos,material,scale=None):
    s.mesh(name,parent,'SphereMesh',{'radius':r,'height':r*2,'radial_segments':16,'rings':8},pos,material,scale)
def box(s,name,parent,size,pos,material,rot=None):
    s.mesh(name,parent,'BoxMesh',{'size':v(*size)},pos,material,rotation=rot)

from carving import build_pieces, build_listener
import stage_workshop as shop
build_pieces(Scene,mat,v,c,cyl,ball,box,write)

marker=Scene('Marker');m=marker.resource('ShaderMaterial',{'shader':marker.external('assets/shaders/marker.gdshader','Shader'),'shader_parameter/color':c(.76,.61,.28,.85)})
marker.mesh('Disc','.','PlaneMesh',{'size':'Vector2(0.46, 0.46)'},(0,0,0),m)
marker.save('scenes/effects/marker.tscn')
brush=Scene('Brush')
m=brush.resource('ShaderMaterial',{'shader':brush.external('assets/shaders/brush.gdshader','Shader')})
brush.mesh('Stroke','.','PlaneMesh',{'size':'Vector2(0.53, 1.0)'},(0,0,0),m)
brush.save('scenes/effects/brush.tscn')
beam=Scene('Line');m=beam.resource('StandardMaterial3D',{'shading_mode':0,'albedo_color':c(.78,.22,.12),'emission_enabled':'true','emission':c(.45,.06,.015)})
beam.mesh('Mesh','.','CylinderMesh',{'top_radius':.012,'bottom_radius':.012,'height':1.0,'radial_segments':6},(0,0,0),m,rotation=(math.pi/2,0,0))
beam.save('scenes/effects/line.tscn')
burst=Scene('Burst');m=mat(burst,'black')
cube=burst.resource('BoxMesh',{'size':v(.035,.055,.025),'material':m})
burst.node('Particles','CPUParticles3D','.',{'emitting':'false','amount':28,'lifetime':.9,'one_shot':'true','explosiveness':1.0,'mesh':cube,'direction':v(0,1,0),'spread':65.0,'gravity':v(0,-2.0,0),'initial_velocity_min':.5,'initial_velocity_max':1.8,'angular_velocity_min':-180.,'angular_velocity_max':180.})
burst.save('scenes/effects/burst.tscn')

s=Scene('Listener','Node3D','scripts/view/opponent_actor.gd')
build_listener(s,mat,v,c,cyl,ball,box,write)
for node_name,_,_,properties,_ in s.nodes:
    if node_name == 'Head': properties['scale']=v(.65,.65,.65)
for death in (False,True):
    prefix='Ferryman' if death else 'Mortal'
    for name,mesh,finish,parent in shop.masks(death):
        path=mesh.export(write,(prefix+'_'+name).lower())
        s.node(prefix+name,'MeshInstance3D',parent,{
            'mesh':s.external(path,'ArrayMesh'),'material_override':mat(s,finish),
            'visible':'false' if death else 'true'})
# Cloth folds have authored volume; posing stretches their length, not a plain cylinder.
from carving import Cut
for part,profile in [
    ('ReachUpper',[(-.51,0),(-.49,.17),(-.37,.205),(-.20,.194),(-.06,.183),(.10,.19),(.24,.175),(.40,.158),(.50,.14),(.51,0)]),
    ('ReachForearm',[(-.51,0),(-.49,.155),(-.36,.17),(-.20,.156),(-.04,.134),(.13,.13),(.28,.115),(.42,.101),(.50,.09),(.51,0)])]:
    cloth=Cut()
    rings=[]
    for y,radius in profile:
        ring=[]
        for i in range(24):
            a=math.tau*i/24
            r=radius*(1+.09*math.cos(a*6+y*7)+.055*math.sin(a*3-y*12))
            ring.append((r*math.cos(a),y,r*math.sin(a)))
        rings.append(ring)
    cloth.loft(rings)
    mesh=s.external(cloth.export(write,'listener_'+part.lower()),'ArrayMesh')
    for node_name,_,_,properties,_ in s.nodes:
        if node_name.endswith(part): properties['mesh']=mesh
# Hand performance is an authored animation, separate from rule commits.
anim=s.resource('Animation',{'resource_name':'"offer"','length':1.8,
 'tracks/0/type':'"value"','tracks/0/path':'NodePath("RightArm:rotation")','tracks/0/interp':1,'tracks/0/keys':'{"times": PackedFloat32Array(0, 0.6, 1.1, 1.8), "transitions": PackedFloat32Array(1, 1, 1, 1), "update": 0, "values": [Vector3(0,0,0), Vector3(-0.7,-0.3,-0.2), Vector3(-0.5,-0.3,-0.2), Vector3(0,0,0)]}',
 'tracks/1/type':'"value"','tracks/1/path':'NodePath("Head:rotation")','tracks/1/interp':1,'tracks/1/keys':'{"times": PackedFloat32Array(0, 0.6, 1.8), "transitions": PackedFloat32Array(1, 1, 1), "update": 0, "values": [Vector3(0,0,0), Vector3(0.15,-0.12,0), Vector3(0,0,0)]}'})
clips={'offer':anim}
for name,values in {
    'conceal':[(0,0,0),(.12,-.21,-.025),(.07,-.13,0),(0,0,0)],
    'hesitate':[(0,0,0),(.12,.14,.025),(.07,-.16,0),(0,0,0)],
    'continue':[(0,0,0),(.16,-.18,0),(.19,-.24,.015),(0,0,0)],
    'move':[(0,0,0),(.13,.09,0),(.13,-.08,0),(0,0,0)]
}.items():
    clips[name]=s.resource('Animation',{'resource_name':json.dumps(name),'length':1.,
        'tracks/0/type':'"value"','tracks/0/path':'NodePath("Head:rotation")','tracks/0/interp':2,
        'tracks/0/keys':'{"times": PackedFloat32Array(0, 0.26, 0.72, 1), "transitions": PackedFloat32Array(1, 1, 1, 1), "update": 0, "values": ['+', '.join(v(*q) for q in values)+']}'})
library=s.resource('AnimationLibrary',{'_data':'{'+', '.join('&"'+name+'": '+clip for name,clip in clips.items())+'}'})
s.node('AnimationPlayer','AnimationPlayer','.',{'libraries':'{&"": '+library+'}'})
# A folded score slip with lines of play and a red wax impression.
# Its near edge stays beyond the playable squares, including in overhead view.
s.node('ContinueProp','Node3D','.',{'position':v(.80,.171,.25),'rotation':v(0,math.pi-.105,0),'visible':'false'})
box(s,'BottomLeaf','ContinueProp',(.62,.009,.30),(0,0,0),mat(s,'page'),rot=(0,.048,0))
box(s,'Page','ContinueProp',(.62,.01,.30),(0,.009,0),mat(s,'page'))
for i in range(4):
    for j,n in enumerate([.138, .11]):
        length=n*(1-.17*((i+j*2)%3))
        box(s,f'Move{i}_{j}','ContinueProp',(length,.0018,.008),(-.255+.166*j+length*.5,.0155,-.09+.054*i),mat(s,'hair'))
wax=s.resource('StandardMaterial3D',{'albedo_color':c(.52,.047,.019),'roughness':.73})
cyl(s,'Seal','ContinueProp',.075,.011,.022,wax,.069,x=.192,z=.012,segments=13)
cyl(s,'Stamp','ContinueProp',.057,.004,.028,wax,.062,x=.192,z=.012,segments=16)
box(s,'Cut','ContinueProp',(.061,.001,.011),(.192,.031,.012),mat(s,'gold'),rot=(0,.55,0))
s.node('PressPoint','Marker3D','ContinueProp',{'position':v(.192,.032,.012)})
s.node('HiddenSeal',None,'RightArm/Hand',{'position':v(0,.035,-.09),'scale':v(.43,.43,.43),'visible':'false'},
       instance=s.external('scenes/pieces/white_7.tscn'))
s.save('scenes/world/listener.tscn')
if '--only-listener' in sys.argv:
    print('Authored listener rig and its meshes only.')
    sys.exit(0)

# Board's 64 squares and frame are authored in the scene; only pieces are dynamic.
s=Scene('Board','Node3D','scripts/view/board_view.gd');wood=mat(s,'wood');gold=mat(s,'gold')
box(s,'Frame','.',(4.67,.18,4.67),(0,.12,0),wood)
box(s,'Inlay','.',(4.377,.025,4.377),(0,.218,0),gold)
# Each world has a distinct table silhouette. The 64 original cell IDs are stable.
s.node('Scroll','Node3D','.',{'visible':'false'})
box(s,'Paper','Scroll',(4.78,.051,4.7),(0,.189,0),mat(s,'page'))
box(s,'Rule','Scroll',(4.37,.014,4.37),(0,.218,0),mat(s,'ink_black'))
for i,side in enumerate([-1,1]):
    s.mesh('Spindle'+str(i),'Scroll','CylinderMesh',{'top_radius':.092,'bottom_radius':.092,'height':4.94,'radial_segments':24},(side*2.456,.166,0),mat(s,'ink_black'),rotation=(math.pi/2,0,0))
    for j,k in enumerate([-1,1]):
        s.mesh(f'Finial{i}_{j}','Scroll','CylinderMesh',{'top_radius':.104,'bottom_radius':.104,'height':.11,'radial_segments':24},(side*2.456,.166,k*2.39),mat(s,'ink_gold'),rotation=(math.pi/2,0,0))
    box(s,'Margin'+str(i),'Scroll',(4.74,.005,.012),(0,.216,side*2.318),mat(s,'ink_gold'))
s.node('Ossuary','Node3D','.',{'visible':'false'})
box(s,'Slate','Ossuary',(4.66,.12,4.66),(0,.143,0),mat(s,'death_black'))
for j in range(4):
    # Quarters of a reliquary, engraved with short counting marks.
    a=j*math.pi/2
    tag='Rail'+str(j)
    s.node(tag,'Node3D','Ossuary',{'rotation':v(0,a,0)})
    box(s,'Lip','Ossuary/'+tag,(4.55,.058,.025),(0,.2,2.31),mat(s,'death_gold'))
    for k in range(8):
        x=.54*(k-3.5)
        box(s,'Tick'+str(k),'Ossuary/'+tag,(.011,.012,.121),(x-.27,.214,2.245),mat(s,'death_gold'))
    box(s,'Corner','Ossuary/'+tag,(.164,.096,.164),(2.265,.205,2.265),mat(s,'death_gold'),rot=(0,math.pi/4,0))
for rank in range(8):
 for file in range(8):
    box(s,f'Square_{file}_{rank}','.',(.533,.035,.533),((3.5-file)*.54,.25,(rank-3.5)*.54),mat(s,'light' if (file+rank)%2 else 'dark'))
font=s.external('assets/fonts/Reading.tres','FontVariation')
for file in range(8):
    s.node('File'+str(file),'Label3D','.',{'text':json.dumps('abcdefgh'[file]),'font':font,'font_size':58,'pixel_size':.0029,'position':v((3.5-file)*.54,.239,2.259),'rotation':v(-math.pi/2,0,0),'modulate':c(.85,.71,.46),'outline_size':1,'cast_shadow':0})
for rank in range(8):
    s.node('Rank'+str(rank),'Label3D','.',{'text':json.dumps(str(rank+1)),'font':font,'font_size':58,'pixel_size':.0029,'position':v(2.259,.239,(rank-3.5)*.54),'rotation':v(-math.pi/2,0,0),'modulate':c(.85,.71,.46),'outline_size':1,'cast_shadow':0})
for name in ['Pieces','Markers','Paths','Effects','Preview']:s.node(name,'Node3D')
s.node('RookChoice',None,'.',instance=s.external('scenes/effects/rook_choice.tscn','PackedScene'))
s.save('scenes/world/board.tscn')
from author_art_gallery import save_static_board, save_world_stage
save_static_board(s)

# Main set.
s=Scene('Main','Node3D','scripts/main.gd');s.nodes[0][3]['process_mode']=3
s.node('World','Node3D','.',{'process_mode':1})
env=s.resource('Environment',{'background_mode':1,'background_color':c(.018,.023,.029),'ambient_light_source':3,'ambient_light_color':c(.36,.39,.43),'ambient_light_energy':.48,'reflected_light_source':2,'tonemap_mode':2,'glow_enabled':'true','glow_intensity':.38,'fog_enabled':'true','fog_light_color':c(.07,.08,.095),'fog_density':.018})
s.node('Environment','WorldEnvironment','World',{'environment':env})
s.node('Camera','Camera3D','World',{'position':v(0,3.2,3.85),'rotation':v(-.55,0,0),'current':'true','fov':44.0,'near':.08,'far':80.})
s.node('Key','OmniLight3D','World',{'position':v(-2.3,3.5,1.3),'light_color':c(1,.69,.37),'light_energy':3.4,'omni_range':10.,'shadow_enabled':'true'})
s.node('Fill','OmniLight3D','World',{'position':v(2.7,3.0,-.5),'light_color':c(.51,.65,.83),'light_energy':1.5,'omni_range':9.})
s.node('Rim','SpotLight3D','World',{'position':v(-.6,3.45,-3.18),'rotation':v(-.795,3.34,0),'light_color':c(.95,.68,.36),'light_energy':5.6,'spot_range':7.0,'spot_angle':38.})
s.node('Hall','Node3D','World');stone=mat(s,'stone');wood=mat(s,'wood');gold=mat(s,'gold')
for name,model,finish in shop.proscenium():
    path=model.export(write,'theatre_'+name.lower())
    s.node(name,'MeshInstance3D','World/Hall',{'mesh':s.external(path,'ArrayMesh'),'material_override':mat(s,finish),'cast_shadow':0})
for side in [-1,1]:
    s.node('StageLight'+str(side),'OmniLight3D','World/Hall',{'position':v(side*2.35,1.37,-2.52),'light_color':c(1,.628,.347),'light_energy':.94,'omni_range':2.43})
box(s,'Floor','World/Hall',(24,.2,22),(0,-2,0),stone)
box(s,'BackWall','World/Hall',(18,10,.4),(0,2,-8),stone)
for x in [-7,-4,4,7]:
    box(s,'Pillar'+str(x),'World/Hall',(.55,8,.65),(x,2,-5.7),stone)
    box(s,'Capital'+str(x),'World/Hall',(.9,.2,1.0),(x,5.1,-5.7),gold)
for z in [-6,-3,0]:
    for side in [-1,1]:
        # Segmented gothic vaults, deliberate angular silhouette.
        for i in range(5):
            angle=(i+.5)*math.pi/10
            x=side*(4.6-math.sin(angle)*2.3); y=3.9+math.cos(angle)*2.4
            box(s,f'Vault{z}_{side}_{i}','World/Hall',(.18,.70,.22),(x,y,z),stone,rot=(0,0,side*angle))
# The memory is an ordinary sunlit room, with a window and old family frame.
s.node('MemoryRoom','Node3D','World',{'visible':'false'})
plaster=s.resource('StandardMaterial3D',{'albedo_color':c(.47,.37,.24),'roughness':.95})
window=s.resource('StandardMaterial3D',{'shading_mode':0,'albedo_color':c(.91,.77,.48)})
box(s,'Wall','World/MemoryRoom',(18,9,.25),(0,2,-6.5),plaster)
box(s,'Floor','World/MemoryRoom',(18,.2,18),(0,-1.8,-1),wood)
box(s,'Window','World/MemoryRoom',(2.7,3.5,.08),(-3.8,2.5,-6.31),window)
for x in [-5.2,-3.8,-2.4]: box(s,'Mullion'+str(x),'World/MemoryRoom',(.09,3.7,.10),(x,2.5,-6.2),wood)
for y in [.7,2.5,4.3]: box(s,'Transom'+str(y),'World/MemoryRoom',(2.9,.09,.10),(-3.8,y,-6.2),wood)
for x in [-7,0,7]: box(s,'Timber'+str(x),'World/MemoryRoom',(.17,9,.20),(x,2,-6.25),wood)
box(s,'PictureFrame','World/MemoryRoom',(1.5,1.9,.12),(2.2,2.5,-6.2),gold)
box(s,'Picture','World/MemoryRoom',(1.3,1.7,.13),(2.2,2.5,-6.1),mat(s,'page'))
ball(s,'PortraitHead','World/MemoryRoom',.22,(2.2,2.82,-6.01),mat(s,'robe'),(1,1.2,.09))
ball(s,'PortraitBody','World/MemoryRoom',.48,(2.2,2.16,-6.01),mat(s,'robe'),(.85,1.0,.04))
box(s,'Shelf','World/MemoryRoom',(2.5,.10,.55),(4.6,1.0,-5.9),wood)
for i in range(7): box(s,'OldBook'+str(i),'World/MemoryRoom',(.19,.65+i%3*.12,.30),(3.8+i*.22,1.35,-5.95),mat(s,'robe' if i%2 else 'dark'))
for name,model,finish in shop.study():
    path=model.export(write,'study_'+name.lower())
    s.node('Study'+name,'MeshInstance3D','World/MemoryRoom',{'mesh':s.external(path,'ArrayMesh'),'material_override':mat(s,finish)})
s.node('Sun','OmniLight3D','World/MemoryRoom',{'position':v(-1.34,.916,-3.013),'light_color':c(1,.815,.526),'light_energy':1.2,'omni_range':4.16})
box(s,'Table','World',(6.8,.24,6.5),(0,-.04,.2),wood)
for x in [-2.65,2.65]:
    for z in [-2.25,2.6]:cyl(s,f'TableLeg{x}_{z}','World',.12,1.8,-1.04,gold,x=x,z=z,segments=12)
for x in [-3.0,3.0]:
    box(s,'TableEdge'+str(x),'World',(.018,.014,5.8),(x,.09,.2),gold)
s.node('Board',None,'World',{'scale':v(.48,.48,.48)},instance=s.external('scenes/world/board.tscn'))
s.node('Opponent',None,'World',{'position':v(0,-.05,-1.65)},instance=s.external('scenes/world/listener.tscn'))
box(s,'ChairBack','World',(1.45,2.85,.22),(0,1.1,-3.9),wood)
for name,model,finish in shop.chair():
    path=model.export(write,'chair_'+name.lower())
    s.node(name,'MeshInstance3D','World/ChairBack',{'position':v(0,-1.1,0),'mesh':s.external(path,'ArrayMesh'),'material_override':mat(s,finish)})
box(s,'ChairCrest','World',(1.7,.17,.27),(0,2.6,-3.9),gold)
for x in [-.63,.63]:
    box(s,'ChairPost'+str(x),'World',(.12,3.6,.12),(x,1.0,-3.9),gold)
for x,z in [(-2.75,-1.4),(2.75,-1.4),(-2.70,1.8)]:
    cyl(s,f'Holder{x}{z}','World',.18,.06,.12,gold,x=x,z=z)
    cyl(s,f'Stem{x}{z}','World',.04,.36,.32,gold,x=x,z=z)
    cyl(s,f'Wax{x}{z}','World',.075,.55,.77,mat(s,'page'),x=x,z=z)
    flame=s.resource('StandardMaterial3D',{'shading_mode':0,'albedo_color':c(1,.48,.10),'emission_enabled':'true','emission':c(1,.5,.08),'emission_energy_multiplier':2.})
    ball(s,f'Flame{x}{z}','World',.052,(x,1.10,z),flame,(.8,2.3,.8))
    s.node(f'CandleLight{x}{z}','OmniLight3D','World',{'position':v(x,1.2,z),'light_color':c(1,.52,.18),'light_energy':.7,'omni_range':3.})
# Contract, seal, captured pawn and relic are actual table props.
box(s,'ContractCover','World',(1.0,.09,1.3),(2.55,.16,.65),mat(s,'dark'),rot=(0,-.15,0))
box(s,'ContractPages','World',(.88,.045,1.17),(2.55,.23,.65),mat(s,'page'),rot=(0,-.15,0))
for i in range(6):box(s,'ScriptLine'+str(i),'World',(.5-random.random()*.12,.005,.008),(2.55,.255,.28+i*.10),wood,rot=(0,-.15,0))
cyl(s,'Seal','World',.11,.018,.267,gold,x=2.6,z=1.04)
s.node('CapturedPawn',None,'World',{'position':v(-2.65,.12,.2),'rotation':v(0,0,1.3)},instance=s.external('scenes/pieces/white_1.tscn'))
s.node('Relic',None,'World',{'position':v(2.6,.13,1.9),'visible':'false'},instance=s.external('scenes/pieces/white_7.tscn'))
# Foreground gloves leave the whole board unobstructed.
s.node('PlayerHands','Node3D','World')
for side,x in [('Left',-2.55),('Right',2.55)]:
    s.node(side,'Node3D','World/PlayerHands',{'position':v(x,.21,2.6),'rotation':v(0,.22 if x<0 else -.22,0)})
    parent='World/PlayerHands/'+side
    for name,model,finish in shop.raised_hands(-1 if x<0 else 1):
        path=model.export(write,'gauntlet_'+side.lower()+'_'+name.lower())
        s.node(name,'MeshInstance3D',parent,{'mesh':s.external(path,'ArrayMesh'),'material_override':mat(s,finish)})
# World-space ridge meshes: no image plane, camera parenting or UV landscape.
s.node('InkWorld','Node3D','World',{'visible':'false'})
wash=s.external('assets/shaders/mountains.gdshader','Shader')
def mist(depth):
    return s.resource('ShaderMaterial',{'shader':wash,'shader_parameter/layer':float(depth)})
s.mesh('Lake','World/InkWorld','PlaneMesh',{'size':'Vector2(95,95)'},(0,-1.32,0),mist(4))
def ridge(name,layer,x,z,yaw,span,height):
    # Keep the seven carved mountain profiles independent of added props.
    rng=random.Random(3256+len(s.nodes)-11)
    verts=[];faces=[]
    n=101
    peaks=[(rng.random(),.045+rng.random()*.13,.4+rng.random()*.54) for _ in range(9)]
    for i in range(n):
        t=i/(n-1)
        profile=max(h*math.exp(-((t-u)/w)**2) for u,w,h in peaks)
        edge=.4+.6*math.sin(t*math.pi)
        h=height*(.13+profile+.018*math.sin(71*t)+.012*rng.uniform(-1.,1.))*edge
        for j in range(7):
            a=j/6
            verts.append(((t-.5)*span,-1.68+h*a, .76*math.sin(14*t)+.27*math.sin(54*t)+.14*rng.uniform(-1.,1.)+1.02*(1-a)))
            idx=len(verts)
            if i and j: faces.extend([(idx-8,idx-1,idx),(idx-8,idx,idx-7)])
    path='assets/models/scroll_'+name+'.obj'
    write(path,'\n'.join(['v %.4f %.4f %.4f'%point for point in verts]+['f %d %d %d'%face for face in faces])+'\n')
    s.node(name,'MeshInstance3D','World/InkWorld',{'mesh':s.external(path,'ArrayMesh'),'position':v(x,0,z),'rotation':v(0,yaw,0),'material_override':mist(layer),'cast_shadow':0})
ridge('Distant',3,0,-15,0,41,9.5)
ridge('Middle',2,0,-10,0,32,6.4)
ridge('Foothills',1,0,-6.45,0,28,4.6)
for i,side in enumerate([-1,1]):
    ridge('Shore'+str(i),.63,side*6.1,-1,side*1.493,13.6,3.38)
    ridge('Bank'+str(i),0,side*4.48,.65,side*1.48,8.2,1.9)
for name,model,layer in shop.shore():
    path=model.export(write,'scroll_'+name.lower())
    s.node(name,'MeshInstance3D','World/InkWorld',{'mesh':s.external(path,'ArrayMesh'),'material_override':mist(layer),'cast_shadow':0})
water=s.resource('ShaderMaterial',{'shader':s.external('assets/shaders/water.gdshader','Shader')})
s.mesh('Water','World','PlaneMesh',{'size':'Vector2(70,70)'},(0,-.7,0),water)
s.nodes[-1][3]['visible']='false'
for node_name,_,parent,properties,_ in s.nodes:
    if parent == 'World' and (node_name.startswith(('Table','Chair','Contract','ScriptLine','Candle','Holder','Wax','Flame','Stem')) or node_name in ('Seal','PlayerHands','CapturedPawn')):
        for key,default in [('position',v(0,0,0)),('scale',v(1,1,1))]:
            xyz=[float(value) for value in re.findall(r'-?\d+(?:\.\d+)?',properties.get(key,default).split('(',1)[1])]
            properties[key]=v(xyz[0]*.52,xyz[1],xyz[2]*.52)
save_world_stage(s,v,c)
# The HUD exists in the editor, with a shared theme.
font=s.external('assets/fonts/Reading.tres','FontVariation')
display=s.external('assets/fonts/Display.tres','FontVariation')
clear=s.resource('StyleBoxEmpty',{})
normal=s.resource('StyleBoxFlat',{'bg_color':c(0,0,0,0),'content_margin_left':18.,'content_margin_right':16.,'content_margin_top':6.,'content_margin_bottom':6.})
hover=s.resource('StyleBoxFlat',{'bg_color':c(.86,.68,.36,.09),'border_width_left':3,'border_color':c(.83,.66,.35),'content_margin_left':18.,'content_margin_right':16.,'content_margin_top':6.,'content_margin_bottom':6.})
panel=s.resource('StyleBoxFlat',{'bg_color':c(.037,.060,.073,.975),'border_width_top':2,'border_color':c(.55,.4,.21),'content_margin_left':35.,'content_margin_right':35.,'content_margin_top':28.,'content_margin_bottom':26.})
theme=s.resource('Theme',{'default_font':font,'default_font_size':21,'Label/colors/font_color':c(.85,.82,.73),'Label/colors/font_outline_color':c(.017,.023,.028,.68),'Button/colors/font_color':c(.85,.82,.73),'Button/colors/font_hover_color':c(1,.86,.59),'Button/styles/normal':normal,'Button/styles/hover':hover,'Button/styles/pressed':hover,'Button/styles/focus':hover,'Button/styles/disabled':normal,'Button/colors/font_disabled_color':c(.38,.38,.36),'PanelContainer/styles/panel':panel,'VBoxContainer/constants/separation':12,'HBoxContainer/constants/separation':12})
s.node('UI','CanvasLayer','.',{'process_mode':3})
s.node('Root','Control','UI',{'layout_mode':3,'anchors_preset':15,'anchor_right':1.,'anchor_bottom':1.,'grow_horizontal':2,'grow_vertical':2,'mouse_filter':2,'theme':theme})
root='UI/Root'
edge=s.resource('ShaderMaterial',{'shader':s.external('assets/shaders/edge.gdshader','Shader')})
s.node('Edge','ColorRect',root,{'anchors_preset':15,'anchor_right':1.,'anchor_bottom':1.,'mouse_filter':2,'material':edge})
def label(name,parent,text,size=21,props=None):
    p={'text':json.dumps(text,ensure_ascii=False),'theme_override_font_sizes/font_size':size,'mouse_filter':2};p.update(props or {})
    if name in ('Name','Doubt','Original','Line','Status','Title','Piece'):
        p['theme_override_fonts/font']=display
    s.node(name,'Label',parent,p)
def button(name,parent,text,props=None):
    p={'text':json.dumps(text,ensure_ascii=False),'custom_minimum_size':'Vector2(0, 48)','focus_mode':2};p.update(props or {});s.node(name,'Button',parent,p)

s.node('Header','VBoxContainer',root,{'offset_left':44.,'offset_top':28.,'offset_right':415.,'offset_bottom':112.})
label('Chapter',root+'/Header','第 1472 场觐见',18,{'theme_override_colors/font_color':c(.69,.54,.32)})
label('Status',root+'/Header','请入席',30)
s.node('TopActions','HBoxContainer',root,{'anchor_left':1.,'anchor_right':1.,'offset_left':-320.,'offset_top':30.,'offset_right':-40.,'offset_bottom':78.})
button('View',root+'/TopActions','俯视 [Tab]');button('Pause',root+'/TopActions','暂停 [Esc]')
s.node('Side','PanelContainer',root,{'anchor_left':1.,'anchor_right':1.,'offset_left':-277.,'offset_top':205.,'offset_right':-35.,'offset_bottom':506.,'theme_override_styles/panel':clear})
s.node('Stack','VBoxContainer',root+'/Side')
label('Eyebrow',root+'/Side/Stack','黑方执子',18,{'theme_override_colors/font_color':c(.67,.53,.31)})
s.node('FileRule','ColorRect',root+'/Side/Stack',{'custom_minimum_size':'Vector2(85, 2)','size_flags_horizontal':0,'color':c(.70,.51,.26,.69),'mouse_filter':2})
label('Piece',root+'/Side/Stack','轮到你了',27)
label('Rule',root+'/Side/Stack','拿起一枚黑棋。',21,{'autowrap_mode':3,'custom_minimum_size':'Vector2(220, 56)'})
label('Threat',root+'/Side/Stack','',18,{'autowrap_mode':3,'theme_override_colors/font_color':c(.95,.54,.34)})
button('Rules',root+'/Side/Stack','查看棋规')
button('Relic',root+'/Side/Stack','故乡之炮')
s.node('Dialogue','PanelContainer',root,{'anchor_top':1.,'anchor_bottom':1.,'offset_left':55.,'offset_top':-119.,'offset_right':1166.,'offset_bottom':-25.,'theme_override_styles/panel':clear,'mouse_filter':2})
s.node('Stack','VBoxContainer',root+'/Dialogue',{'mouse_filter':2})
label('Speaker',root+'/Dialogue/Stack','司律者',19,{'theme_override_colors/font_color':c(.72,.55,.29)})
label('Line',root+'/Dialogue/Stack','陛下，请入席。',23,{'autowrap_mode':3,'theme_override_constants/outline_size':3})
s.node('BottomActions','VBoxContainer',root,{'anchor_left':1.,'anchor_right':1.,'anchor_top':1.,'anchor_bottom':1.,'offset_left':-310.,'offset_right':-40.,'offset_top':-155.,'offset_bottom':-32.})
button('Hint',root+'/BottomActions','提示    H');button('Next',root+'/BottomActions','继续 [Space]')
label('Toast',root,'',23,{'anchor_left':.5,'anchor_right':.5,'offset_left':-320.,'offset_right':320.,'offset_top':32.,'offset_bottom':94.,'theme_override_constants/outline_size':8,'horizontal_alignment':1,'theme_override_colors/font_color':c(.90,.72,.39)})
# Full-screen scrim and left-aligned title / modal.
s.node('Scrim','ColorRect',root,{'anchors_preset':15,'anchor_right':1.,'anchor_bottom':1.,'color':c(.009,.013,.018,.60),'mouse_filter':0})
s.node('TitleMark','PanelContainer',root,{'theme_override_styles/panel':clear,'offset_left':108.,'offset_top':139.,'offset_right':808.,'offset_bottom':408.,'mouse_filter':2})
s.node('Lines','VBoxContainer',root+'/TitleMark',{'theme_override_constants/separation':2,'mouse_filter':2})
label('Name',root+'/TitleMark/Lines','一个简单的国际象棋',55,{'theme_override_colors/font_color':c(.956,.893,.764)})
# A thin double rule in the stock of an old numbered cloakroom slip.
s.node('TitleRule','ColorRect',root+'/TitleMark/Lines',{'custom_minimum_size':'Vector2(415, 2)','size_flags_horizontal':0,'color':c(.76,.56,.29,.76),'mouse_filter':2})
label('Doubt',root+'/TitleMark/Lines','……也许',68,{'theme_override_colors/font_color':c(.875,.618,.315)})
label('Original',root+'/TitleMark/Lines','A Simple Chess …Maybe',25,{'theme_override_colors/font_color':c(.813,.746,.629)})
s.node('Modal','PanelContainer',root,{'anchor_left':.5,'anchor_right':.5,'anchor_top':.5,'anchor_bottom':.5,'offset_left':-280.,'offset_right':280.,'offset_top':-255.,'offset_bottom':265.})
s.node('Stack','VBoxContainer',root+'/Modal')
label('Kicker',root+'/Modal/Stack','序 章',18,{'theme_override_colors/font_color':c(.73,.56,.30)})
label('Title',root+'/Modal/Stack','一个简单的国际象棋……也许',37)
label('Body',root+'/Modal/Stack','烛火还亮着。',21,{'autowrap_mode':3,'custom_minimum_size':'Vector2(470, 48)'})
for i in range(6):button(f'Choice{i}',root+'/Modal/Stack','继续',{'alignment':0,'theme_override_font_sizes/font_size':23})
from author_coach_ui import attach
attach(s, root)
s.save('scenes/main.tscn')
from author_art_gallery import build_gallery
build_gallery(Scene, mat, v, c, box)
if '--only-listener' not in sys.argv:
    from author_lost_found import build as build_counter
    build_counter()
print('Authored composition and listener only.' if '--only-composition' in sys.argv else 'Authored 42 piece scenes, two opponents, scroll, reliquary and hall.')
