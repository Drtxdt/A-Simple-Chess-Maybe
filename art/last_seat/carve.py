"""Blender 5.3 authoring library for the cabinet theatre.
Run tools/seat_art.py. Local axes for all carvings match the final camera:
X right, Y up, +Z toward the seated player. Blender source is Z up.
"""
import bpy
from math import sin, cos, sqrt, pi, atan2, tau, radians, exp
from mathutils import Vector as V, Matrix
from pathlib import Path
import random, json, struct, sys
from collections import defaultdict

SOURCES = {
    'kitchen':'Guesthouse.blend', 'ferry':'Ferry.blend',
    'estuary':'Estuary.blend', 'printing':'Imposition.blend',
    'portico':'SchoolAndSupper.blend', 'banquet':'Threshold.blend',
    'workshop':'Wardrobe.blend', 'company':'Company.blend'
}
here = Path(__file__).resolve().parent
root = here.parents[1]
sys.path.insert(0, str(here))
work = root / 'builds/_studio/work'
work.mkdir(parents=True, exist_ok=True)
rng = random.Random(5605)
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version = 0
parts = {}
objects = {}
groups = {}
pivots = {}
pal = {}
surfaces = {}
I = Matrix.Identity(3)
def turn(x=0, y=0, z=0):
    return Matrix.Rotation(z,3,'Z') @ Matrix.Rotation(y,3,'Y') @ Matrix.Rotation(x,3,'X')
def blender(p):
    x,y,z = p
    return (x,-z,y)
def linear(c):
    return tuple((int(c[i:i+2],16)/255.)**2.2 for i in (0,2,4))
def palette(items, rough, metal=0., style=0):
    for k,c in items.items():
        m = bpy.data.materials.new(k)
        m.diffuse_color = (*linear(c),1.)
        m.metallic, m.roughness = metal,rough
        m['finish'] = style
        pal[k] = m
        surfaces[k] = (*(int(c[i:i+2],16) for i in (0,2,4)),int(255*rough),metal,float(style))
palette(dict(oak='743522',ebony='251723',tea='65382d',burnt='3c2430',pear='c78442',pine='cf9b61',
             bamboo='E8AC63',joint='905238',mahogany='963C29',char='191823',ink='131724',
             walnut='492128',skin='c78057',shade='9c5537',rose='C36650',nose='df9667',
             cheek='DF8B62',brick='853228',lacquer='b43525',lip='a93129',red='DC4532',
             bun='f4ce8d',crumb='ffe5b3',wheat='DA994D',eye='F8D4A4',white='fff3cf',
             dark='222436',ash='82787a',bone='f9e8c9',blueblack='151b29'),.52,0,1)
palette(dict(tarnish='6f4326',brass='c28238',gold='e6b15c',bright='ffdb89',silver='D8CED0',
             slate='42495c',copper='c46937',iron='303245',darkgold='76462c',chrome='83a9ad'),.28,.82,2)
palette(dict(delft='203d56',jade='438e83',teafoam='aad1b9',glaze='e2e9cf',
             night='142032',tile='24445D',tile2='1A3045',tile3='315C73',turquoise='457B81',
             lake='346475',teal='193840',mint='679f8d',iris='343a3a',blackeye='161319'),.21,.09,3)
palette(dict(denim='24476a',cobalt='213b5a',storm='293746',chive='56816f',saffron='e59430',
             salt='ebd9b1',oxblood='662731',oil='a44238',midnight='15212f',rope='ad683b',
             cloth='b89469',curry='b56936',ginger='db8d43',milk='fff5d2',grass='366260',
             rust='974429',paper='ecd69f',smalt='384363',violet='4d3057',smoke='8797a3',
             wine='642833',peacock='276479',champagne='eac683',sable='242535'),.82,0,4)
palette(dict(lamp='ff9835',hot='fff49c',fire='ff5d21',dawn='ffb36c',day='7bc4da',moon='a6dfef'),.36,0,5)
palette(dict(husk='cca062',dough='FFDF9C',flour='fff2c8',bread='dc9346',cereal='895229'),.76,0,6)
palette(dict(obsidian='151427',smoky='323044',sea='173147',slip='bce6e1',sand='ebd5ab'),.25,.12,7)
def part(name, origin=(0,0,0), section=None):
    global current
    if name not in parts:
        parts[name] = ([],[],[])
        pivots[name] = (section or 'Atelier',V(origin))
    current = parts[name]
def mesh(mat,points,faces,smooth=True):
    verts,polys,settings = current
    base = len(verts)
    verts.extend(blender(v) for v in points)
    for face in faces:
        polys.append(tuple(base+k for k in face))
        settings.append((mat,smooth))
def grid(mat,rows,closed=True,smooth=True,flip=False,caps=False):
    n = len(rows[0])
    pts = [p for row in rows for p in row]
    faces = []
    for i in range(len(rows)-1):
        for j in range(n-int(not closed)):
            a,b = i*n+j,i*n+(j+1)%n
            faces.append((a,a+n,b+n,b))
    if caps:
        faces.extend((tuple(range(n)),tuple(range(len(pts)-1,len(pts)-n-1,-1))))
    if flip:
        faces=[f[::-1] for f in faces]
    mesh(mat,pts,faces,smooth)
def profile(m,p,curve,n=32,rot=I,whirl=0,phase=0,smooth=True,drift=None,caps=True):
    """Radius, height, optional depth radius and lateral bias."""
    rows=[]
    for j,c in enumerate(curve):
        r,h,*d = c
        rz = d[0] if d else r
        x = d[1] if len(d)>1 else 0.
        z = d[2] if len(d)>2 else 0.
        row=[]
        for i in range(n):
            a = i*tau/n+phase
            w = 1.+whirl*sin(12*a+.5*h)
            q = V((max(r,.00001)*cos(a)*w+x,h,max(rz,.00001)*sin(a)*w+z))
            if drift: q=drift(q,a,j)
            row.append(V(p)+rot @ q)
        rows.append(row)
    grid(m,rows,smooth=smooth,caps=caps)
def orb(m,p,r,d=None,z=None,rot=I,n=22,l=12,whirl=0):
    d = r if d is None else d
    z = r if z is None else z
    phi = [pi*(i/l-.5) for i in range(l+1)]
    profile(m,p,[(r*cos(t),d*sin(t),z*cos(t)) for t in phi],n,rot,whirl)
def cylinder(m,p,r,h,rz=None,rot=I,n=32,b=.008,taper=1.,smooth=True):
    rz = r if rz is None else rz
    b = min(b,h*.32,r*.5,rz*.5)
    profile(m,p,[(.001,-h/2), (r-b,-h/2,rz-b),(r,-h/2+b,rz),
                 (r,h/2-b,rz) if taper==1 else (r*taper,h/2-b,rz*taper),
                 (r*taper-b,h/2,rz*taper-b),(.001,h/2)],n,rot,smooth=smooth)
def block(m,p,size,b=.006,rot=I,smooth=False):
    x,y,z=[c*.5 for c in size]
    b=min(x*.84,y*.84,z*.84,b)
    rows=[]
    for h,q in ((-y,b*.7),(-y+b,0),(y-b,0),(y,b*.7)):
        row=[]
        for i,(a,c) in enumerate(((1,1),(-1,1),(-1,-1),(1,-1))):
            for j in range(3):
                t=(i+.5*j)*pi/2
                row.append(V(p)+rot@V((a*(x-b)+(b-q)*cos(t),h,c*(z-b)+(b-q)*sin(t))))
        rows.append(row)
    grid(m,rows,caps=True,smooth=smooth)
def ring(m,p,r,b=.008,rot=I,aspect=1.,n=42,k=7,arc=tau,start=0):
    rows=[]
    for i in range(n+1):
        t=start+arc*i/n
        row=[]
        for j in range(k):
            a=j*tau/k
            row.append(V(p)+rot@V((cos(t)*(r+b*cos(a)),sin(a)*b,sin(t)*(aspect*r+b*cos(a)))))
        rows.append(row)
    grid(m,rows,flip=False,caps=False)
def rod(m,a,b,r,r2=None,n=12):
    a,b=V(a),V(b)
    axis=b-a
    if axis.length<.0001: return
    cylinder(m,(a+b)*.5,r,axis.length,rot=V((0,1,0)).rotation_difference(axis).to_matrix(),
             n=n,taper=r2/r if r2 else 1.)
def wire(m,path,r,n=7,close=False):
    path=[V(p) for p in path]
    rows=[]
    guide=V((0,0,1))
    for i,p in enumerate(path):
        t=(path[min(i+1,len(path)-1)]-path[max(0,i-1)]).normalized()
        if abs(guide.dot(t))>.99: guide=V((1,0,0)) if abs(t.x)<.96 else V((0,1,0))
        u=guide.cross(t).normalized()
        v=t.cross(u).normalized()
        guide=v
        rr=r if isinstance(r,(int,float)) else r[i]
        rows.append([p+rr*(u*cos(j*tau/n)+v*sin(j*tau/n)) for j in range(n)])
    if close: rows.append(rows[0])
    grid(m,rows,flip=True,caps=not close)
def arc(m,p,rx,ry,a,b,r,count=16):
    path=[(p[0]+rx*cos(t),p[1]+ry*sin(t),p[2]) for t in [a+(b-a)*i/count for i in range(count+1)]]
    wire(m,path,r)
def disc(m,p,r,h=.015,**kwargs):
    cylinder(m,p,r,h,rot=turn(pi/2),**kwargs)
def star(m,center,r=1,petals=6):
    x,y,z=center
    for j in range(petals):
        a=j*tau/petals
        orb(m,(x+r*.6*cos(a),y+r*.6*sin(a),z),r*.36,r*.18,r*.09,turn(z=a),10,6)
    orb('bright',(x,y,z+r*.14),r*.19,n=10,l=6)
def snapshot(source):
    """Transfer Blender split normals and actual PBR surface data to packed Godot vertex streams."""
    scene=bpy.context.scene
    scene.unit_settings.system='METRIC'
    bpy.context.scene.render.engine='BLENDER_EEVEE'
    for name,(verts,faces,settings) in parts.items():
        section,pos=pivots[name]
        if section not in groups:
            group=bpy.data.collections.new(section)
            scene.collection.children.link(group)
            groups[section]=group
        dst=bpy.data.meshes.new(name)
        dst.from_pydata(verts,[],faces)
        mats=list(dict.fromkeys(key for key,s in settings))
        slots={k:i for i,k in enumerate(mats)}
        for key in mats: dst.materials.append(pal[key])
        for f,(key,s) in zip(dst.polygons,settings):
            f.material_index=slots[key]
            f.use_smooth=s
        dst.update()
        if 'workshop' in jobs or 'company' in jobs or ('ferry' in jobs and name.startswith(('FerryBone','FerryOnyx'))):
            from wear import paint
            paint(name,dst)
        obj=bpy.data.objects.new(name,dst)
        groups[section].objects.link(obj)
        obj.location=blender(pos)
        objects[name]=obj
    for group in groups.values(): group.hide_render=False
    bpy.context.view_layer.update()
    bpy.ops.wm.save_as_mainfile(filepath=str((work if '--study' in jobs else here)/source),compress=True)
    pack_meshes(objects)
def from_blend(source):
    """Respect edits in mesh space. The scene generator owns the transforms."""
    bpy.ops.wm.open_mainfile(filepath=str(here/source),load_ui=False,use_scripts=False)
    authored={}
    for obj in bpy.context.scene.objects:
        if obj.type!='MESH': continue
        if not obj.name.isascii() or not obj.name.isidentifier():
            raise ValueError('Mesh names are stable identifiers: '+obj.name)
        obj.data.update()
        for m in obj.data.materials:
            if m is None:
                raise ValueError('Unassigned material slot: '+obj.name)
            col=[round(max(0.,min(v,1.))**(1./2.2)*255.) for v in m.diffuse_color[:3]]
            surfaces[m.name]=(*col,int(255.*m.roughness+.0001),m.metallic,float(m.get('finish',1)))
        if not obj.data.materials or not obj.data.polygons:
            raise ValueError('Missing material or geometry: '+obj.name)
        authored[obj.name]=obj
    if not authored:
        raise ValueError('No mesh objects in '+source)
    pack_meshes(authored)
def pack_meshes(objs):
    info={}
    for name,obj in objs.items():
        dst=obj.data
        dst.calc_loop_triangles()
        cn = [v.vector.copy() for v in dst.corner_normals]
        co = [v.co.copy() for v in dst.vertices]
        mats = [surfaces[m.name] for m in dst.materials]
        linen=dst.uv_layers.get("Cut")
        dirt=dst.color_attributes.get("Contact")
        if bool(linen)!=bool(dirt): raise ValueError("Both Cut and Contact are required on "+name)
        vert,idx=[],[]
        used={}
        for f in dst.loop_triangles:
            # Godot front-face uses clockwise winding.
            for l in reversed(f.loops):
                i=dst.loops[l].vertex_index
                norm=cn[l]
                k=(i,*(round(x,4) for x in norm),f.material_index)
                surface=()
                if linen:
                    cut=linen.uv[l].vector
                    channels=dirt.data[l].color
                    surface=(*cut,*(round(255*max(0,min(1,x))) for x in channels))
                    k+=surface
                if k not in used:
                    used[k]=len(used)
                    p=co[i]
                    vert.append((p.x,p.z,-p.y,norm.x,norm.z,-norm.y,*mats[f.material_index],*surface))
                idx.append(used[k])
        info[name]=[len(vert),len(idx)//3]
        if linen: info[name].append(2)
        raw=struct.Struct('<6f4B4f4B' if linen else '<6f4B2f')
        with (work/(name+'.raw')).open('wb') as io:
            io.write(struct.pack('<II',len(vert),len(idx)))
            io.write(b''.join(raw.pack(*params) for params in vert))
            io.write(struct.pack('<%dI'%len(idx),*idx))
    (work/'meshes.json').write_text(json.dumps(info,indent=2))
    print('Baked',len(info),'mesh streams',sum(n[1] for n in info.values()),'triangles')
if __name__ == '__main__':
    import sys
    sys.modules['carve']=sys.modules[__name__]
    if "--" in sys.argv:
        jobs=sys.argv[sys.argv.index("--")+1:]
    else:
        jobs=['kitchen']
    if '--from-blend' in jobs:
        from_blend(SOURCES[jobs[0]])
    elif 'company' in jobs:
        import company
        company.build()
    elif 'workshop' in jobs:
        import tableau
        tableau.build(jobs[jobs.index('--study')+1] if '--study' in jobs else '')
    elif 'kitchen' in jobs:
        import kitchen
        kitchen.build()
    elif 'ferry' in jobs:
        import ferry
        ferry.build()
    elif 'estuary' in jobs:
        import estuary
        estuary.build()
    elif 'printing' in jobs:
        import printing
        printing.build()
    elif 'portico' in jobs:
        import portico
        portico.build()
    elif 'banquet' in jobs:
        import banquet
        banquet.build()
    if '--from-blend' not in jobs:
        snapshot(SOURCES[jobs[0]])
