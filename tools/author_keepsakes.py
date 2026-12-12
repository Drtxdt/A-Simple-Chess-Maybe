"""Small physical props used between two tables and at supper. No runtime UI creation."""
from pathlib import Path
from math import pi, sin, cos
ROOT=Path(__file__).resolve().parents[1]
def triple(a):
    return 'Vector3('+','.join(f'{v:.6f}' for v in a)+')'
def write_scene(title,script):
    global head,parts,meshes
    meshes={}
    head=['[gd_scene format=3]\n']
    ext("Material","surface","assets/seat_art/surface.tres")
    ext("Material","paper","assets/materials/laid_paper.tres")
    ext("Font","display","assets/fonts/Display.tres")
    if script:ext("Script","script","scripts/view/"+script+".gd")
    for n in ("Fatigues","GuardBoot","Stamp","Lid","Wax","Type","FirstPawn","Signer0","Cuff0"):
        ext("ArrayMesh",n,"assets/seat_art/mesh/"+n+".res")
    parts=[f'[node name="{title}" type="Node3D"]\nvisible = false\n'+('script = ExtResource("script")\n' if script else '')]
    for name,color in dict(ink='271612',red='872f21',seal='b0311f',oil='9e561c',gold='c98a38',brass='87642f',wood='64311d',edge='3b2018',walnut='915231',blue='348ab9',sky='96d3ed',black='1d2028',cream='e2c797',white='ffedc4',glass='23405c').items():
        metal=name in ('gold','brass')
        head.append(f'[sub_resource type="StandardMaterial3D" id="{name}"]\nalbedo_color = Color({",".join(f"{int(color[i:i+2],16)/255.:.4f}" for i in (0,2,4))},1)\nmetallic = {0.71 if metal else 0}\nroughness = {0.34 if metal else 0.8}\n')
def ext(kind,name,path):
    head.append(f'[ext_resource type="{kind}" path="res://{path}" id="{name}"]')
def finish(file):
    (ROOT/'scenes/world'/(file+'.tscn')).write_text('\n'.join(head)+'\n'+'\n'.join(parts),encoding='utf8',newline='\n')
def node(path,pos=None,rot=None,scale=None,kind='Node3D',extra=''):
    parent,_,name=path.rpartition('/')
    data=f'[node name="{name}" type="{kind}" parent="{parent or "."}"]\n'
    for k,v in [('position',pos),('rotation',rot),('scale',scale)]:
        if v is not None:data+=f'{k} = {triple(v)}\n'
    parts.append(data+extra)
def asset(path,key,pos=None,rot=None,s=1):
    node(path,pos,rot,(s,)*3,'MeshInstance3D',f'mesh = ExtResource("{key}")\nmaterial_override = ExtResource("surface")\n')
def shape(path,geom,mat,pos,rot=None):
    code=(geom,mat)
    if code not in meshes:
        mid='m'+str(len(meshes))
        meshes[code]=mid
        kind,props=geom.split(' ',1)
        head.append(f'[sub_resource type="{kind}Mesh" id="{mid}"]\nmaterial = {"Ext" if mat=="paper" else "Sub"}Resource("{mat}")\n{props}\n')
    node(path,pos,rot,kind='MeshInstance3D',extra=f'mesh = SubResource("{meshes[code]}")\n')
def box(path,mat,pos,dims,rot=None):
    shape(path,'Box size = '+triple(dims),mat,pos,rot)
def disc(path,mat,pos,r,h,rot=None):
    shape(path,f'Cylinder top_radius = {r}\nbottom_radius = {r}\nheight = {h}\nradial_segments = 40\nrings = 1',mat,pos,rot)
def ring(path,mat,pos,r,width,rot=None):
    shape(path,f'Torus inner_radius = {r-width/2}\nouter_radius = {r+width/2}\nrings = 48\nring_segments = 12',mat,pos,rot)
def text(path,key,pos,size=.072,color="0.125,0.052,0.035",angle=0):
    color = ",".join(str(float(v)) for v in color.split(","))
    node(path,pos,(-pi/2,angle,0),kind='Label3D',extra=f'pixel_size = {size/100:.6f}\nfont = ExtResource("display")\nfont_size = 100\noutline_size = 0\nmodulate = Color({color},1)\ntext = "~staging.{key}"\n')
def case(path):
    node(path)
    box(path+'/Tray','wood',(0,0,0),(.616,.118,.367))
    for i in (-1,1):
        box(path+'/Rim'+str(i),'walnut',(0,.058,.174*i),(.628,.058,.026))
        box(path+'/Rail'+str(i),'walnut',(.299*i,.058,0),(.026,.058,.327))
        box(path+'/Corner'+str(i),'brass',(.271*i,0,.186),(.048,.08,.01))
    for i in range(5):
        box(path+'/Slat'+str(i),'edge',(-.195+i*.084,.065,0),(.013,.032,.333))
        for j in range(3):
            if i<4 or j==0:asset(path+'/Letter%d%d'%(i,j),'Type',(-.243+.084*i,.061,(j-1)*.092),(0,.04*cos(7*i+j),0),.63)
    box(path+'/Catch','gold',(0,0,.191),(.106,.056,.013))
    ring(path+'/Handle','brass',(0,-.032,.206),.036,.009,(pi/2,0,0))
def blue(path):
    node(path)
    ring(path+'/Paper','blue',(0,0,0),.083,.027)
    ring(path+'/Lip','sky',(0,.013,0),.083,.008)
    box(path+'/Join','blue',(.034,0,.081),(.077,.029,.009),(0,.35,0))
def frame(path,w,h):
    box(path+'/Paper','paper',(0,0,0),(w,.012,h))
    for s in (-1,1):
        box(path+'/Side'+str(s),'red',((w*.5-.033)*s,.008,0),(.004,.003,h-.06))
        box(path+'/Bar'+str(s),'red',(0,.008,(h*.5-.03)*s),(w-.06,.003,.005))
write_scene("Mementos","mementos")
node('Meal')
frame('Meal',1.04,.454)
text('Meal/Title','meal',(0,.012,-.139),.071,".47,.079,.036")
box('Meal/Rule','red',(0,.009,-.085),(.956,.003,.005))
box('Meal/Crease','red',(0,.009,.056),(.005,.003,.279))
for i in (-1,1):
    text('Meal/Column'+str(i),'wall' if i==-1 else 'gate',(.238*i,.012,.053),.089)
    path='Meal/Mark'+str(i)
    node(path,(.233*i,.014,.066))
    # An interrupted print, with three ridges thinning at its tips.
    for j in range(3):
        for k in range(11):
            a=(k-5)*.247+.017*j
            r=.118+j*.009
            box(path+'/D%d_%d'%(j,k),'oil',(i*r*cos(a),.0002*j,r*sin(a)),(.008,.0014,.034),(0,-i*a,0))
node('Word')
frame('Word',.873,.397)
text('Word/Title','boots',(0,.011,-.109),.069,".48,.089,.03")
box('Word/Line','red',(0,.009,-.062),(.794,.003,.004))
for choice in ['child','heir']:
    for j in range(2):
        text('Word/'+choice+str(j),choice+str(j),(-.106+j*.215,.013,.051),.16,angle=.046 if j==0 else -.054)
node('Shift')
frame('Shift',1.068,.443)
text('Shift/Lesson','lesson',(0,.012,-.104),.088)
text('Shift/Watch','replacement',(0,.012,.074),.116,".16,.084,.031",.031)
ring('Shift/Ink','seal',(-.089,.013,.076),.077,.006)
asset('Boot','GuardBoot')
node('Nib')
disc('Nib/Stem','wood',(0,.217,0),.016,.395)
disc('Nib/Band','brass',(0,.077,0),.021,.04)
disc('Nib/Lead','ink',(0,.021,0),.009,.044)
case('Typecase')
blue('Loop')
asset('Signet','Stamp')
node("GuestHand")
asset("GuestHand/Arm0","Cuff0")
asset("GuestHand/Tip0","Signer0")
finish('mementos')

write_scene('Supper','')
asset('Lid','Lid')
case('Typecase')
blue('Loop')
node('Leaf')
frame('Leaf',.774,.282)
text('Leaf/Notice','lineage',(0,.012,0),.073)
node('Debt')
frame('Debt',.729,.241)
text('Debt/Owed','uninvited',(0,.012,0),.085,".95,.89,.69")
node('Window')
box('Window/Pane','glass',(0,0,0),(1.451,.94,.037))
for i in range(-2,3):
    box('Window/Post'+str(i),'wood',(.35*i,0,.055),(.044,.913,.077))
for i in [-1,0,1]:
    box('Window/Beam'+str(i),'wood',(0,.45*i,.066),(1.465,.044,.074))
disc('Window/Moon','white',(.205,.239,.036),.128,.009,(pi/2,0,0))
node('Clock')
disc('Clock/Frame','brass',(0,0,0),.249,.052)
disc('Clock/Face','cream',(0,.027,0),.227,.009)
for n in range(12):
    a=n*pi/6
    box('Clock/Tick'+str(n),'walnut',(.191*sin(a),.037,.191*cos(a)),(.01,.007,.044),(0,a,0))
box('Clock/Hour','ink',(.049,.045,-.04),(.016,.009,.137),(0,-.881,0))
box('Clock/Minute','ink',(-.007,.054,-.084),(.012,.01,.184),(0,.083,0))
disc('Clock/Pin','gold',(0,.064,0),.024,.016)
node('Pendulum')
disc('Pendulum/Bar','brass',(0,-.121,0),.008,.247)
disc('Pendulum/Weight','gold',(0,-.25,0),.045,.041,(pi/2,0,0))
node('Tape')
box('Tape/Strip','cream',(0,0,0),(1.25,.014,.1))
for i in range(49):
    box('Tape/Mark'+str(i),'ink' if i%4 else 'red',(i*.025-.6,.009,-.013),(.004,.003,.059 if i%4==0 else .031))
box('Tape/End','brass',(-.622,.006,0),(.034,.024,.106))
disc('Roll','cream',(0,0,0),.138,.103)
for i in range(4):
    ring('Roll/Rim'+str(i),'walnut',(0,.052,0),.055+.024*i,.003)
box('Clock/Base','wood',(0,-.019,.197),(.441,.153,.071))
box('Clock/Foot','brass',(0,-.026,.231),(.477,.213,.029))
box('Clock/Hook','brass',(.269,.007,0),(.192,.029,.026))
box('Window/Ledge','walnut',(0,-.472,.071),(1.596,.08,.244))
node('Knock')
asset('Knock/Arm0','Cuff0')
asset('Knock/Tip0','Signer0')
node("Under")
for j in range(11):
    box(f'Under/Board{j}','walnut' if j%2 else 'wood',((j-5)*.29,-.046,0),(.287,.088,3.5))
for j in (-1,1):
    box('Under/Leg'+str(j),'wood',(.653*j,.493,-.431),(.115,1.027,.136))
    box('Under/Brass'+str(j),'brass',(.653*j,.061,-.431),(.13,.071,.15))
box('Under/Chair','edge',(0,.928,-.563),(1.461,.306,.819))
box('Under/Apron','walnut',(0,.846,-.07),(1.343,.159,.144))
for j in (-1,1):
    asset("Under/Shoe"+str(j),"GuardBoot",(.227*j,.01,-.025),(0,.096*j,0),.72)
    asset("Under/Legging"+str(j),"Fatigues",(.227*j,.0,-.025),s=.72)
    disc("Loop"+str(j),"wood",(0,0,0),.009,.568)
node("Under/Lamp",(.316,1.142,1.084),kind="OmniLight3D",extra="omni_range = 3.1\nlight_color = Color(1, 0.7, 0.41, 1)\nlight_energy = 1.86\nshadow_enabled = true\n")
ring('Ring','gold' ,(0,0,0),.037,.016)
box('Ring/Stone','red',(0,.039,0),(.04,.022,.043))
asset('OldBoot','GuardBoot')
asset('Second','GuardBoot')
node('Board')
box("Board/Frame","wood",(0,0,0),(1.115,.044,1.115))
for i in [-1,1]:
    box('Board/Edge'+str(i),'brass',(i*.536,.023,0),(.005,.002,1.08))
    box('Board/Trim'+str(i),'brass',(0,.023,i*.536),(1.08,.002,.005))
for i in range(8):
    for j in range(8):
        box('Board/Tile%d%d'%(i,j),'cream' if (i+j)%2==0 else 'edge',((i-3.5)*.128,.023,(j-3.5)*.128),(.127,.005,.127))
# An ordinary set, with the moving pawn already provided by the supper scene.
for color in ("black","white"):
    for j in range(1,7):
        head.insert(2,f'[ext_resource type="PackedScene" path="res://scenes/pieces/{color}_{j}.tscn" id="{color}{j}"]')
    for j,k in enumerate([4,2,3,5,6,3,2,4,1,1,1,1,1,1,1,1]):
        if color=="white" and j==12: continue
        z=(j//8-3.5)*.128*(1 if color=="black" else -1)
        parts.append(f'[node name="{color}{j}" parent="Board" instance=ExtResource("{color}{k}")]\nposition = {triple(((j%8-3.5)*.128,.026,z))}\nscale = Vector3(0.183,0.183,0.183)\n')
finish("supper_details")
