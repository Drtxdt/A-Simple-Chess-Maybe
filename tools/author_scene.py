"""Author real editable .tscn/.tres assets, never a runtime room builder."""
from pathlib import Path
import json, math, random

ROOT=Path(__file__).resolve().parents[1]
random.seed(1472)

def write(path,text):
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
    write(f'assets/materials/{name}.tres',f'''[gd_resource type="ShaderMaterial" load_steps=2 format=3]
[ext_resource type="Shader" path="res://assets/shaders/surface.gdshader" id="1"]
[resource]
shader = ExtResource("1")
shader_parameter/base_color = {c(*base)}
shader_parameter/ink_color = {c(*ink)}
shader_parameter/grain = {grain}
shader_parameter/metallic_amount = {metal}
shader_parameter/roughness_amount = {0.35 if metal > 0.1 else 0.88}
''')

for args in [
 ('wood',(0.17,0.072,0.037),(0.60,0.60,0.54),1,0),
 ('dark',(0.075,0.050,0.036),(0.26,0.29,0.28),1,0),
 ('light',(0.65,0.47,0.26),(0.88,0.87,0.78),1,0),
 ('black',(0.065,0.070,0.076),(0.035,0.048,0.050),0.2,0.3),
 ('white',(0.81,0.75,0.60),(0.87,0.85,0.72),0.2,0.12),
 ('gold',(0.44,0.28,0.10),(0.37,0.36,0.28),0.1,0.8),
 ('robe',(0.09,0.12,0.10),(0.28,0.30,0.28),0.3,0),
 ('skin',(0.44,0.31,0.21),(0.57,0.56,0.48),0.1,0),
 ('stone',(0.095,0.10,0.11),(0.68,0.69,0.64),0.8,0),
 ('page',(0.73,0.65,0.47),(0.85,0.84,0.77),0.2,0),
 ('hair',(0.055,0.038,0.027),(0.10,0.12,0.12),0.5,0),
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

# Pieces have intentionally distinct silhouettes and authored meshes.
for side in ['black','white']:
 for kind in range(1,8):
    s=Scene('Piece');m=mat(s,side);gold=mat(s,'gold');dark=mat(s,'hair')
    cyl(s,'Foot','.',.205,.055,.027,m)
    cyl(s,'FootBead','.',.184,.045,.072,gold)
    cyl(s,'Plinth','.',.178,.07,.12,m,.14)
    if kind==7:
        cyl(s,'Disk','.',.182,.10,.20,m)
        cyl(s,'Rim','.',.19,.025,.26,gold)
        label=s.external('assets/fonts/Reading.tres','FontVariation')
        s.node('Glyph','Label3D','.',{'text':'"炮"','font':label,'font_size':96,'pixel_size':.0030,'position':v(0,.277,0),'rotation':v(-math.pi/2,0,0),'modulate':c(.43,.055,.025),'outline_size':0,'no_depth_test':'false','double_sided':'true'})
    else:
        heights={1:.38,2:.55,3:.61,4:.48,5:.71,6:.77};h=heights[kind]
        cyl(s,'Stem','.',.13,h-.21,(h+.13)/2,m,.065)
        cyl(s,'Collar','.',.12,.035,h-.035,gold)
        if kind==1:ball(s,'Head','.',.115,(0,h+.06,0),m)
        elif kind==2:
            # A horse profile made as an offline mesh, with muzzle and ears.
            profile=[(-.13,.20),(.10,.18),(.07,.39),(.20,.53),(.19,.64),(.08,.72),(-.05,.69),(-.14,.49)]
            verts=[(x,y,z) for z in [-.075,.075] for x,y in profile]
            faces=[];n=len(profile)
            for i in range(1,n-1):faces += [(0,i+1,i),(n,n+i,n+i+1)]
            for i in range(n):j=(i+1)%n;faces += [(i,j,j+n),(i,j+n,i+n)]
            path=f'assets/models/horse.obj'
            write(path,'\n'.join([f'v {x} {y} {z}' for x,y,z in verts]+['f '+' '.join(str(k+1) for k in f) for f in faces]))
            s.node('Horse','MeshInstance3D','.',{'mesh':s.external(path,'ArrayMesh'),'material_override':m,'rotation':v(0,math.pi/2 if side=='black' else -math.pi/2,0)})
            ball(s,'Eye','.',.022,(.082,.62,.106 if side=='black' else -.106),gold)
            box(s,'Ear','.',(.07,.13,.055),(0,.75,0),m,rot=(0,0,-.2))
        elif kind==3:
            ball(s,'Mitre','.',.12,(0,h+.07,0),m,(.78,1.5,.78))
            box(s,'MitreCut','.',(.024,.16,.12),(.04,h+.10,0),dark,rot=(0,0,-.43))
            ball(s,'Finial','.',.038,(0,h+.25,0),gold)
        elif kind==4:
            cyl(s,'Tower','.',.145,.16,h+.045,m,.145)
            for a in range(6):
                angle=a*math.tau/6
                box(s,f'Merlon{a}','.',(.08,.08,.075),(.125*math.cos(angle),h+.15,.125*math.sin(angle)),m,rot=(0,-angle,0))
        elif kind==5:
            cyl(s,'Crown','.',.10,.12,h+.04,m,.17)
            for a in range(8):
                angle=a*math.tau/8
                ball(s,f'Pearl{a}','.',.032,(.145*math.cos(angle),h+.12,.145*math.sin(angle)),gold)
            ball(s,'CrownCore','.',.065,(0,h+.12,0),m)
        elif kind==6:
            cyl(s,'Crown','.',.12,.09,h+.02,m,.14)
            box(s,'CrossUpright','.',(.048,.21,.045),(0,h+.16,0),gold)
            box(s,'CrossArm','.',(.16,.045,.045),(0,h+.185,0),gold)
    s.save(f'scenes/pieces/{side}_{kind}.tscn')

marker=Scene('Marker');m=marker.resource('ShaderMaterial',{'shader':marker.external('assets/shaders/marker.gdshader','Shader'),'shader_parameter/color':c(.76,.61,.28,.85)})
marker.mesh('Disc','.','PlaneMesh',{'size':'Vector2(0.46, 0.46)'},(0,0,0),m)
marker.save('scenes/effects/marker.tscn')
beam=Scene('Line');m=beam.resource('StandardMaterial3D',{'shading_mode':0,'albedo_color':c(.78,.22,.12),'emission_enabled':'true','emission':c(.45,.06,.015)})
beam.mesh('Mesh','.','CylinderMesh',{'top_radius':.012,'bottom_radius':.012,'height':1.0,'radial_segments':6},(0,0,0),m,rotation=(math.pi/2,0,0))
beam.save('scenes/effects/line.tscn')
burst=Scene('Burst');m=mat(burst,'black')
cube=burst.resource('BoxMesh',{'size':v(.035,.055,.025),'material':m})
burst.node('Particles','CPUParticles3D','.',{'emitting':'false','amount':28,'lifetime':.9,'one_shot':'true','explosiveness':1.0,'mesh':cube,'direction':v(0,1,0),'spread':65.0,'gravity':v(0,-2.0,0),'initial_velocity_min':.5,'initial_velocity_max':1.8,'angular_velocity_min':-180.,'angular_velocity_max':180.})
burst.save('scenes/effects/burst.tscn')

# Listener: hood, face, hands and independent arm pivots are editable nodes.
s=Scene('Listener');robe=mat(s,'robe');skin=mat(s,'skin');hair=mat(s,'hair');gold=mat(s,'gold')
cyl(s,'Cloak','.',.61,1.45,.72,robe,.32,segments=12)
ball(s,'Shoulders','.',.44,(0,1.42,0),robe,(1.45,.7,.8))
s.node('Head','Node3D','.',{'position':v(0,1.85,0)})
ball(s,'Hood','Head',.38,(0,.04,-.03),robe,(1,1.18,.92))
ball(s,'Face','Head',.255,(0,.02,.17),skin,(.9,1.23,.66))
ball(s,'Hair','Head',.27,(0,.22,.16),hair,(1,.37,.7))
for x in [-.09,.09]:
    ball(s,'EyeSocket'+str(x).replace('.',''),'Head',.057,(x,.07,.324),hair,(1,.55,.30))
    ball(s,'Pupil'+str(x).replace('.',''),'Head',.018,(x,.074,.343),gold)
box(s,'Nose','Head',(.052,.10,.080),(0,.015,.338),skin,rot=(-.16,0,0))
box(s,'Mouth','Head',(.11,.014,.016),(0,-.10,.327),hair)
cyl(s,'Clasp','.',.055,.03,1.43,gold,x=0,z=.34)
for side,x in [('Left',-.55),('Right',.55)]:
    s.node(side+'Arm','Node3D','.',{'position':v(x,1.30,.12)})
    parent=side+'Arm'
    box(s,'Sleeve',parent,(.27,.30,.67),(0,-.12,.30),robe,rot=(.18,0,.12 if x<0 else -.12))
    s.node('Hand','Node3D',parent,{'position':v(0,-.20,.67)})
    box(s,'Palm',parent+'/Hand',(.16,.07,.20),(0,0,0),skin)
    for i in range(4):box(s,f'Finger{i}',parent+'/Hand',(.029,.05,.17),((i-1.5)*.039,-.012,.14-abs(i-1.5)*.012),skin)
    box(s,'Thumb',parent+'/Hand',(.055,.06,.12),(.10 if x<0 else -.10,0,.04),skin,rot=(0,.45 if x<0 else -.45,0))
# Hand performance is an authored animation, separate from rule commits.
anim=s.resource('Animation',{'resource_name':'"offer"','length':1.8,
 'tracks/0/type':'"value"','tracks/0/path':'NodePath("RightArm:rotation")','tracks/0/interp':1,'tracks/0/keys':'{"times": PackedFloat32Array(0, 0.6, 1.1, 1.8), "transitions": PackedFloat32Array(1, 1, 1, 1), "update": 0, "values": [Vector3(0,0,0), Vector3(-0.7,-0.3,-0.2), Vector3(-0.5,-0.3,-0.2), Vector3(0,0,0)]}',
 'tracks/1/type':'"value"','tracks/1/path':'NodePath("Head:rotation")','tracks/1/interp':1,'tracks/1/keys':'{"times": PackedFloat32Array(0, 0.6, 1.8), "transitions": PackedFloat32Array(1, 1, 1), "update": 0, "values": [Vector3(0,0,0), Vector3(0.15,-0.12,0), Vector3(0,0,0)]}'})
library=s.resource('AnimationLibrary',{'_data':'{&"offer": '+anim+'}'})
s.node('AnimationPlayer','AnimationPlayer','.',{'libraries':'{&"": '+library+'}'})
s.save('scenes/world/listener.tscn')

# Board's 64 squares and frame are authored in the scene; only pieces are dynamic.
s=Scene('Board','Node3D','scripts/view/board_view.gd');wood=mat(s,'wood');gold=mat(s,'gold')
box(s,'Frame','.',(4.67,.18,4.67),(0,.12,0),wood)
box(s,'Inlay','.',(4.47,.025,4.47),(0,.218,0),gold)
for rank in range(8):
 for file in range(8):
    box(s,f'Square_{file}_{rank}','.',(.537,.035,.537),((3.5-file)*.54,.25,(rank-3.5)*.54),mat(s,'light' if (file+rank)%2 else 'dark'))
font=s.external('assets/fonts/Reading.tres','FontVariation')
for file in range(8):
    s.node('File'+str(file),'Label3D','.',{'text':json.dumps('abcdefgh'[file]),'font':font,'font_size':40,'pixel_size':.003,'position':v((3.5-file)*.54,.226,2.27),'rotation':v(-math.pi/2,0,0),'modulate':c(.82,.68,.41),'outline_size':0})
for rank in range(8):
    s.node('Rank'+str(rank),'Label3D','.',{'text':json.dumps(str(rank+1)),'font':font,'font_size':40,'pixel_size':.003,'position':v(2.27,.226,(rank-3.5)*.54),'rotation':v(-math.pi/2,0,0),'modulate':c(.82,.68,.41),'outline_size':0})
for name in ['Pieces','Markers','Paths','Effects']:s.node(name,'Node3D')
s.save('scenes/world/board.tscn')

# Main set.
s=Scene('Main','Node3D','scripts/main.gd');s.nodes[0][3]['process_mode']=3
s.node('World','Node3D','.',{'process_mode':1})
env=s.resource('Environment',{'background_mode':1,'background_color':c(.018,.023,.029),'ambient_light_source':3,'ambient_light_color':c(.36,.39,.43),'ambient_light_energy':.48,'reflected_light_source':2,'tonemap_mode':2,'glow_enabled':'true','glow_intensity':.38,'fog_enabled':'true','fog_light_color':c(.07,.08,.095),'fog_density':.018})
s.node('Environment','WorldEnvironment','World',{'environment':env})
s.node('Camera','Camera3D','World',{'position':v(0,5.65,7.25),'rotation':v(-.62,0,0),'current':'true','fov':44.0,'near':.08,'far':80.})
s.node('Key','OmniLight3D','World',{'position':v(-2.3,3.5,1.3),'light_color':c(1,.69,.37),'light_energy':3.4,'omni_range':10.,'shadow_enabled':'true'})
s.node('Fill','OmniLight3D','World',{'position':v(2.7,3.0,-.5),'light_color':c(.51,.65,.83),'light_energy':1.5,'omni_range':9.})
s.node('Rim','SpotLight3D','World',{'position':v(0,5,-4),'rotation':v(-.6,math.pi,0),'light_color':c(.73,.49,.24),'light_energy':4.,'spot_range':12.,'spot_angle':46.})
s.node('Hall','Node3D','World');stone=mat(s,'stone');wood=mat(s,'wood');gold=mat(s,'gold')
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
box(s,'Table','World',(6.8,.24,6.5),(0,-.04,.2),wood)
for x in [-2.65,2.65]:
    for z in [-2.25,2.6]:cyl(s,f'TableLeg{x}_{z}','World',.12,1.8,-1.04,gold,x=x,z=z,segments=12)
for x in [-3.0,3.0]:
    box(s,'TableEdge'+str(x),'World',(.018,.014,5.8),(x,.09,.2),gold)
s.node('Board',None,'World',instance=s.external('scenes/world/board.tscn'))
s.node('Opponent',None,'World',{'position':v(0,-.05,-3.3)},instance=s.external('scenes/world/listener.tscn'))
box(s,'ChairBack','World',(1.45,2.85,.22),(0,1.1,-3.9),wood)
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
    box(s,'Cuff',parent,(.48,.16,.45),(0,0,.35),wood)
    box(s,'Trim',parent,(.49,.045,.08),(0,.08,.14),gold)
    box(s,'Palm',parent,(.38,.13,.43),(0,0,-.02),mat(s,'black'))
    for i in range(4): box(s,'Finger'+str(i),parent,(.065,.105,.31),((i-1.5)*.086,0,-.33+abs(i-1.5)*.027),mat(s,'black'),rot=(.07,0,0))
    box(s,'Thumb',parent,(.12,.12,.27),(.24 if x<0 else -.24,0,-.02),mat(s,'black'),rot=(0,.38 if x<0 else -.38,0))
# Original ink painting replaces the hall beyond the physical tabletop.
s.node('InkWorld','Node3D','World',{'visible':'false'})
painting=s.resource('StandardMaterial3D',{'shading_mode':0,'cull_mode':2,'albedo_texture':s.external('assets/textures/ink_landscape.png','Texture2D'),'disable_fog':'true'})
s.mesh('Landscape','World/InkWorld','QuadMesh',{'size':'Vector2(32, 21.333)'},(0,-5.97,-9.02),painting,rotation=(-.62,0,0))
water=s.resource('ShaderMaterial',{'shader':s.external('assets/shaders/water.gdshader','Shader')})
s.mesh('Water','World','PlaneMesh',{'size':'Vector2(70,70)'},(0,-.7,0),water)
s.nodes[-1][3]['visible']='false'
# The HUD exists in the editor, with a shared theme.
font=s.external('assets/fonts/Reading.tres','FontVariation')
normal=s.resource('StyleBoxFlat',{'bg_color':c(.055,.065,.073,.94),'border_width_left':1,'border_width_right':1,'border_width_top':1,'border_width_bottom':1,'border_color':c(.29,.25,.17),'content_margin_left':18.0,'content_margin_right':18.0,'content_margin_top':10.0,'content_margin_bottom':10.0,'corner_radius_top_left':3,'corner_radius_top_right':3,'corner_radius_bottom_left':3,'corner_radius_bottom_right':3})
hover=s.resource('StyleBoxFlat',{'bg_color':c(.18,.16,.105,.98),'border_width_bottom':2,'border_color':c(.78,.59,.28),'content_margin_left':18.,'content_margin_right':18.,'content_margin_top':10.,'content_margin_bottom':10.})
panel=s.resource('StyleBoxFlat',{'bg_color':c(.024,.031,.038,.94),'border_width_left':1,'border_color':c(.53,.39,.18),'content_margin_left':24.,'content_margin_right':24.,'content_margin_top':22.,'content_margin_bottom':22.})
theme=s.resource('Theme',{'default_font':font,'default_font_size':21,'Label/colors/font_color':c(.85,.82,.73),'Button/colors/font_color':c(.85,.82,.73),'Button/colors/font_hover_color':c(1,.86,.59),'Button/styles/normal':normal,'Button/styles/hover':hover,'Button/styles/pressed':hover,'Button/styles/focus':hover,'Button/styles/disabled':normal,'Button/colors/font_disabled_color':c(.38,.38,.36),'PanelContainer/styles/panel':panel,'VBoxContainer/constants/separation':12,'HBoxContainer/constants/separation':12})
s.node('UI','CanvasLayer','.',{'process_mode':3})
s.node('Root','Control','UI',{'layout_mode':3,'anchors_preset':15,'anchor_right':1.,'anchor_bottom':1.,'grow_horizontal':2,'grow_vertical':2,'mouse_filter':2,'theme':theme})
root='UI/Root'
def label(name,parent,text,size=21,props=None):
    p={'text':json.dumps(text,ensure_ascii=False),'theme_override_font_sizes/font_size':size,'mouse_filter':2};p.update(props or {});s.node(name,'Label',parent,p)
def button(name,parent,text,props=None):
    p={'text':json.dumps(text,ensure_ascii=False),'custom_minimum_size':'Vector2(0, 48)','focus_mode':2};p.update(props or {});s.node(name,'Button',parent,p)
s.node('HeaderBacking','PanelContainer',root,{'offset_left':28.,'offset_top':16.,'offset_right':475.,'offset_bottom':126.,'mouse_filter':2})
s.node('Header','VBoxContainer',root,{'offset_left':44.,'offset_top':28.,'offset_right':700.,'offset_bottom':112.})
label('Chapter',root+'/Header','第 1472 场觐见',17,{'theme_override_colors/font_color':c(.69,.54,.32)})
label('Status',root+'/Header','请入席',30)
s.node('TopActions','HBoxContainer',root,{'anchor_left':1.,'anchor_right':1.,'offset_left':-320.,'offset_top':30.,'offset_right':-40.,'offset_bottom':78.})
button('View',root+'/TopActions','俯视 [Tab]');button('Pause',root+'/TopActions','暂停 [Esc]')
s.node('Side','PanelContainer',root,{'anchor_left':1.,'anchor_right':1.,'offset_left':-310.,'offset_top':180.,'offset_right':-40.,'offset_bottom':480.})
s.node('Stack','VBoxContainer',root+'/Side')
label('Eyebrow',root+'/Side/Stack','契约 · 当前棋规',15,{'theme_override_colors/font_color':c(.67,.53,.31)})
label('Piece',root+'/Side/Stack','轮到你了',28)
label('Rule',root+'/Side/Stack','拿起一枚黑棋。',19,{'autowrap_mode':2,'custom_minimum_size':'Vector2(220, 56)'})
label('Threat',root+'/Side/Stack','',18,{'autowrap_mode':2,'theme_override_colors/font_color':c(.95,.54,.34)})
button('Rules',root+'/Side/Stack','查看棋规')
button('Relic',root+'/Side/Stack','故乡之炮')
s.node('Dialogue','PanelContainer',root,{'anchor_top':1.,'anchor_bottom':1.,'offset_left':44.,'offset_top':-152.,'offset_right':1030.,'offset_bottom':-32.})
s.node('Stack','VBoxContainer',root+'/Dialogue')
label('Speaker',root+'/Dialogue/Stack','司律者',15,{'theme_override_colors/font_color':c(.72,.55,.29)})
label('Line',root+'/Dialogue/Stack','陛下，请入席。',23,{'autowrap_mode':2})
s.node('BottomActions','VBoxContainer',root,{'anchor_left':1.,'anchor_right':1.,'anchor_top':1.,'anchor_bottom':1.,'offset_left':-310.,'offset_right':-40.,'offset_top':-155.,'offset_bottom':-32.})
button('Hint',root+'/BottomActions','给我一点提示 [H]');button('Next',root+'/BottomActions','继续 [Space]')
label('Toast',root,'',18,{'anchor_left':.5,'anchor_right':.5,'offset_left':-320.,'offset_right':320.,'offset_top':116.,'offset_bottom':155.,'horizontal_alignment':1,'theme_override_colors/font_color':c(.90,.72,.39)})
# Full-screen scrim and left-aligned title / modal.
s.node('Scrim','ColorRect',root,{'anchors_preset':15,'anchor_right':1.,'anchor_bottom':1.,'color':c(.009,.013,.018,.60),'mouse_filter':0})
s.node('Modal','PanelContainer',root,{'anchor_left':.5,'anchor_right':.5,'anchor_top':.5,'anchor_bottom':.5,'offset_left':-280.,'offset_right':280.,'offset_top':-255.,'offset_bottom':265.})
s.node('Stack','VBoxContainer',root+'/Modal')
label('Kicker',root+'/Modal/Stack','THE LAST COURTESY',16,{'theme_override_colors/font_color':c(.73,.56,.30)})
label('Title',root+'/Modal/Stack','最后的礼节',43)
label('Body',root+'/Modal/Stack','烛火还亮着。',21,{'autowrap_mode':2,'custom_minimum_size':'Vector2(470, 48)'})
for i in range(6):button(f'Choice{i}',root+'/Modal/Stack','继续')
s.node('Reveal','ColorRect',root,{'anchors_preset':15,'anchor_right':1.,'anchor_bottom':1.,'color':c(.88,.86,.77,0),'mouse_filter':2})
label('RevealTitle',root,'',60,{'anchors_preset':15,'anchor_right':1.,'anchor_bottom':1.,'horizontal_alignment':1,'vertical_alignment':1,'theme_override_colors/font_color':c(.09,.11,.11),'visible':'false'})
s.save('scenes/main.tscn')
print('Authored 14 piece scenes, listener, board, effects and main set.')

