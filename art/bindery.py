"""Run in Blender --background --factory-startup --disable-autoexec --python art/bindery.py.
A separate small still life for the king. Authored flat in X/Y and Z up.
Writes source, surface meshes, and two static Godot scenes. No runtime Blender dependency.
"""
from pathlib import Path
from math import cos,sin,pi,sqrt
from collections import defaultdict
import random, bpy, bmesh
root=Path(__file__).resolve().parents[1]
out=root/'assets/models/king'
out.mkdir(exist_ok=True,parents=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
random.seed(1472)
palette=dict(morocco='421319', burgundy='772225', foiled='CD9949', ink='612518', vellum='dec699', sepia='AD8457',gutter='6a4133',gold='E2B760',celadon='BDD4BD',cream='f6e8bf',cobalt='183847',rouge='AE281B',oak='713915',bread='C37C32',honey='F6AC36',stem='505934',wax='FAD6A1',flame='FFD36C',steel='B0AFA0',silk='143C3C',robe='901A20',wine='620916')
materials={}
def rgb(h):return tuple((int(h[i:i+2],16)/255)**2.2 for i in (0,2,4))
for k,v in palette.items():
 mat=bpy.data.materials.new(k);mat.diffuse_color=(*rgb(v),1);materials[k]=mat
def to3(t):
 x,h,z=t
 return x,-z,h
def mesh(mat,verts,faces):
 v,f=parts[group,mat];base=len(v)
 v.extend(map(to3,verts));f.extend(tuple(i+base for i in face) for face in faces)
def prism(m,outline,y,h):
 n=len(outline)
 mesh(m,[(x,y+t,z) for t in (0,h) for x,z in outline],[tuple(range(n)),tuple(range(n,n*2))]+[(i,(i+1)%n,(i+1)%n+n,i+n) for i in range(n)])
def rect(m,x,y,z,w,d,h,a=0,r=0.004):
 r=min(w/2.1,d/2.1,r); shape=[]
 for j,(u,v) in enumerate([(1,1),(-1,1),(-1,-1),(1,-1)]):
  for k in range(5):
   b=(j+k/4)*pi/2;s=u*(w/2-r)+r*cos(b);t=v*(d/2-r)+r*sin(b)
   shape.append((x+s*cos(a)-t*sin(a),z+s*sin(a)+t*cos(a)))
 prism(m,shape,y,h)
def lathe(m,x,y,z,profile,n=48,aspect=1,wave=0,rot=0):
 pts=[];faces=[]
 for j,(r,h) in enumerate(profile):
  for i in range(n):
   a=i*2*pi/n;rr=max(0.0001,r)*(1+wave*sin(a*12));u=rr*cos(a);v=rr*aspect*sin(a)
   pts.append((x+u*cos(rot)-v*sin(rot),y+h,z+u*sin(rot)+v*cos(rot)))
   if j>0:
    k=(j-1)*n+i;l=(j-1)*n+(i+1)%n
    faces.append((k,l,l+n,k+n))
 if profile[0][0]==0:faces.append(tuple(range(n)))
 if profile[-1][0]==0:faces.append(tuple(range(len(pts)-n,len(pts))))
 mesh(m,pts,faces)
def orb(m,x,y,z,r,h,aspect=1,rot=0,n=28):
 lathe(m,x,y,z,[(r*sin(i*pi/12),-h*cos(i*pi/12)) for i in range(13)],n,aspect,0,rot)
def ring(m,x,y,z,r,w=0.003,aspect=1):
 lathe(m,x,y,z,[(r+w*cos(i*pi/4),w*sin(i*pi/4)) for i in range(9)],56,aspect)
def ribbon(m,x,y,z,w,d,a=0):
 rect(m,x,y,z,w,d,0.004,a,0.01)
 for s in (-1,1):rect('foiled',x+s*w*.38*cos(a),y+.004,z+s*w*.38*sin(a),0.004,d-.01,0.001,a)
def emit(scene,hidden=(),pivot=None):
 coll=bpy.data.collections.new(scene)
 bpy.context.scene.collection.children.link(coll)
 refs=[];sub=[];nodes=['[node name="'+scene+'" type="Node3D"]'];done=set();used=set()
 for (g,m),(v,f) in parts.items():
  dat=bpy.data.meshes.new(g+'_'+m);dat.from_pydata(v,[],f);dat.update()
  bo=bmesh.new();bo.from_mesh(dat);bmesh.ops.recalc_face_normals(bo,faces=list(bo.faces));bo.to_mesh(dat);bo.free()
  obj=bpy.data.objects.new(g+'_'+m,dat);coll.objects.link(obj)
  obj.data.materials.append(materials[m]);obj.location.x=4.0 if scene=='Volume' else 0
  dat.calc_loop_triangles()
  stem=(scene+'_'+g+'_'+m).lower()
  lines=[]
  for p in dat.vertices:
   x,b,y=p.co;lines.append('v %.6f %.6f %.6f'%(x,y,-b))
  lines.append('s off')
  for p in dat.loop_triangles:lines.append('f %d %d %d'%tuple(k+1 for k in p.vertices))
  (out/(stem+'.obj')).write_text('\n'.join(lines)+'\n',encoding='ascii',newline='\n')
  if m not in used:
   used.add(m)
   met=0.65 if m in ['foiled','gold','steel'] else 0
   rough=0.26 if m in ['foiled','gold','celadon','wine','steel'] else 0.76
   sub.append(f'[sub_resource type="StandardMaterial3D" id="{m}"]\nalbedo_color = Color({", ".join(str(round(c,5)) for c in rgb(palette[m]))}, 1)\nmetallic = {met}\nroughness = {rough}\ncull_mode = 2')
   if m=='flame':sub[-1]+='\nemission_enabled = true\nemission = Color(1, 0.57, 0.22, 1)\nemission_energy_multiplier = 4'
  refs.append(f'[ext_resource type="ArrayMesh" path="res://assets/models/king/{stem}.obj" id="{stem}"]')
  if g not in done:
   done.add(g);nodes.append(f'[node name="{g}" type="Node3D" parent="."]')
   if g in hidden:nodes[-1]+='\nvisible = false'
   if pivot and g in pivot:nodes[-1]+='\nposition = Vector3(0, '+str(pivot[g])+', 0)'
  nodes.append(f'[node name="{m}" type="MeshInstance3D" parent="{g}"]\nmesh = ExtResource("{stem}")\nmaterial_override = SubResource("{m}")')
 if scene=='Supper':
  for i,x in enumerate((-.91,0.91)):nodes.append(f'[node name="Light{i}" type="OmniLight3D" parent="."]\nposition = Vector3({x},0.74,-0.44)\nlight_color = Color(1,0.48,0.16,1)\nlight_energy = 0.53\nomni_range = 1.8')
 (root/'scenes/world'/(scene.lower()+'.tscn')).write_text('[gd_scene format=3]\n\n'+'\n'.join(refs)+'\n\n'+'\n\n'.join(sub+nodes)+'\n',encoding='utf8',newline='\n')
def fresh():return defaultdict(lambda:[[],[]])
parts=fresh();group="Binding"
rect("morocco",0,0.1,0,4.07,2.33,0.062,r=0.063)
rect('foiled',0,0.162,0,4.025,2.285,0.005,r=0.05)
rect("burgundy",0,0.167,0,4,2.27,0.012,r=0.049)
for side in (-1,1):
 for i in range(14):
  rect('sepia' if i%4==0 else 'vellum',side*.963,0.179+i*.0045,0,1.902-random.random()*.012,2.137-random.random()*.018,0.00455,random.uniform(-.004,0.004),0.024)
 for s in (-1,1):
  x=side*1.93;z=s*1.066
  prism('foiled',[(x+side*a,z+s*b) for a,b in [(0.089,0.083),(0.089,-.114),(-.116,0.083)]],0.18,0.012)
  orb('gold',x+side*.047,0.196,z+s*.035,0.017,0.009)
def leaf(side,y,flip=False):
 def height(u):return y+.051*sin(pi*(u**.52))-.018*u
 n=48;pts=[]
 for i in range(n+1):
  u=i/n
  for v in [-1,1]:pts.append((side*(0.004+1.88*u),height(u),v*1.051))
 mesh('vellum',pts,[(2*i,2*i+1,2*i+3,2*i+2) for i in range(n)])
 if flip:return
 for v in [-1,1]:
  for ofs in [.925,0.937]:
   mesh('sepia',[(side*(0.004+1.88*i/n),height(i/n)+.002,v*(ofs+k*.003)) for i in range(3,46) for k in range(2)],[(2*i,2*i+1,2*i+3,2*i+2) for i in range(42)])
  rect('sepia',side*1.761,height(0.935)+.0035,0,0.003,1.879,0.001)
  for corner in [.131,1.75]:
   rect('ink',side*corner,height(corner/1.88)+.006,0.932*v,0.034,0.034,0.001,pi/4)
for s in (-1,1):leaf(s,0.272)
ribbon("burgundy",0.084,0.337,0.118,0.091,2.41,-.026)
for z in [-.94,0.93]:rect('foiled',0.08,0.343,z,0.038,0.038,0.001,pi/4)
group='Turn';leaf(1,0,True)
emit("Volume",["Turn"],{"Turn":.355})
parts=fresh();group='Linen'
rect("silk",0,0.099,0,1.52,2.87,0.012,r=0.012)
for s in (-1,1):
 for x in (0.69,0.70,0.73): rect('foiled',x*s,0.112,0,0.004,2.856,0.001)
 for i in range(30):rect('cobalt',s*.661,0.1125,-1.32+i*.091,0.032,0.032,0.001,pi/4)
def dish(z):
 y=0.115
 lathe('celadon',0,y,z,[(0,0),(0.2,0.002),(0.346,0.064),(0.37,0.079),(0.371,0.09),(0.35,0.092),(0.335,0.089),(0.224,0.036),(0.18,0.032),(0,0.032)],96,1,0.006)
 ring('gold',0,y+.092,z,0.362,0.005);ring('cobalt',0,y+.085,z,0.33,0.005)
 ring('cobalt',0,y+.036,z,0.21)
 for i in range(36):
  a=i*2*pi/36
  orb("cobalt",0.348*cos(a),y+.093,z+.348*sin(a),0.006,0.002,0.5,a,8)
def goblet(x,z):
 lathe('foiled',x,0.114,z,[(0,0),(0.099,0),(0.103,0.012),(0.056,0.022),(0.013,0.041),(0.01,0.163),(0.032,0.176),(0.031,0.193),(0.012,0.206),(0.097,0.24),(0.112,0.3),(0.118,0.392),(0.112,0.4),(0.106,0.394),(0.105,0.31),(0.082,0.26),(0,0.24)])
 ring('gold',x,0.499,z,0.113,0.006)
 lathe('wine',x,0.445,z,[(0,0),(0.106,0),(0.104,0.006),(0,0.006)])
 for j in range(16):
  a=j*pi/8;orb('cobalt',x+.112*cos(a),0.442,z+.112*sin(a),0.01,0.018,1,a,10)
def spoon(x,z,side):
 rect('steel',x,0.124,z+.018*side,0.029,0.48,0.01,r=0.014)
 rect('foiled',x,0.132,z+.113*side,0.039,0.24,0.008,r=0.019)
 orb('steel',x,0.135,z-.24*side,0.055,0.014,1.37)
 for i in range(6):rect('gold',x,0.14,z+side*(0.025+.035*i),0.013,0.013,0.001,pi/4)
for s in (-1,1):
 group='Linen';dish(s*.796);spoon(s*.46,0.796*s,s)
 ribbon('robe',s*-.492,0.121,s*.84,0.164,0.457,-.04)
 rect('foiled',s*-.492,0.135,s*.84,0.18,0.048,0.008,-.04)
 x=s*.91
 lathe('foiled',x,0.115,-.45,[(0,0),(0.147,0.002),(0.16,0.024),(0.119,0.048),(0.058,0.058),(0.027,0.14),(0.022,0.252),(0.1,0.292),(0.11,0.32),(0.103,0.33),(0,0.33)])
 for h in [.15,0.181,0.319]:ring('gold',x,h+.115,-.45,0.034 if h<.2 else 0.1,0.009)
 lathe('wax',x,0.44,-.45,[(0,0),(0.055,0),(0.055,0.192),(0.048,0.21),(0,0.191)])
 orb('flame',x,0.71,-.45,0.024,0.072)
 group='Cup' if s==1 else 'Linen';goblet(s*.572,0.339*s)
group="Plate"
lathe('oak',0,0.147,0.796,[(0,0),(0.236,0.003),(0.241,0.015),(0,0.016)])
for j in range(3):
 x=-.116+j*.092;z=0.792-.039*j
 orb('bread',x,0.196+j*.009,z,0.078,0.047,1.9,0.29)
 for i in range(4):rect('honey',x+.023-.016*i,0.24+j*.009,z-.075+.043*i,0.086,0.008,0.004,-.36)
for j in range(8):
 a=0.21+j*.32;x=0.193*cos(a);z=0.796+.193*sin(a)
 orb('rouge' if j%2==0 else 'honey',x,0.182,z,0.036,0.033)
 orb("stem",x,0.217,z,0.037,0.007,0.38,a+.76)
group='Covered'
orb('steel',0,0.183,0.796,0.322,0.244)
for r,h in [(0.319,0.2),(0.302,0.268),(0.116,0.408)]:ring('gold',0,h,0.796,r,0.006)
orb('foiled',0,0.443,0.796,0.043,0.04)
group='Card'
rect('cream',0,0.121,-.122,0.572,0.285,0.011,r=0.004)
for side in (-1,1):
 rect('foiled',0,0.133,-.122+side*.127,0.541,0.003,0.001)
 rect('foiled',side*.269,0.133,-.122,0.003,0.255,0.001)
rect('sepia',-.056,0.133,-.076,0.277,0.003,0.001)
group='Seal'
for i in range(8):
 orb('rouge',0.189+.035*cos(i*pi/4),0.139,-.132+.035*sin(i*pi/4),0.031,0.007,1,0,12)
orb('rouge',0.189,0.142,-.132,0.055,0.008)
ring('gold',0.189,0.151,-.132,0.044,0.0015)
prism("gold",[(0.189+x,-.132+y) for x,y in [(-.027,0.011),(-.026,-.015),(-.012,-.003),(0,-.024),(0.012,-.003),(0.026,-.015),(0.027,0.011)]],0.152,0.002)
rect("gold",0.189,0.152,-.112,0.052,0.006,0.002)
group="Stub"
rect('vellum',-.34,0.12,0.198,0.295,0.155,0.006,-.12)
for j in range(5):rect('sepia',-.439+.041*j,0.126,0.212-.005*j,0.002,0.117,0.001,-.12)
ring('ink',-.239,0.129,0.186,0.033,0.004)
group="Pawn"
lathe('cream',-.33,0.113,0.18,[(0,0),(0.08,0),(0.089,0.017),(0.048,0.065),(0.025,0.117),(0.052,0.132),(0.052,0.144),(0,0.144)])
orb('cream',-.33,0.30,0.18,0.051,0.053)
emit('Supper')
bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=str(root/'art/KingTable.blend'),compress=True)
print('KingTable finished',len(bpy.data.objects))
