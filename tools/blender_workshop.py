"""北关 / North Pass. Rebuild the sculpted chess set and cast in Blender.

D:/Blender/blender.exe -b --factory-startup --disable-autoexec --python-exit-code 1 --python tools/blender_workshop.py
Then python tools/v05_art.py
All dimensions in Godot axes (+Y up, +Z faces the viewer). Only B() converts coordinates.
"""
import sys
import json
from math import sin, cos, pi, tau, atan2
from pathlib import Path
from random import Random
import bpy
import bmesh
from mathutils import Vector, Matrix

sys.path.insert(0, str(Path(__file__).resolve().parent))
from blender_export import ROOT, export

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version = 0
scene = bpy.context.scene
scene.name = '北关 · North Pass'
collections = {}
catalog = {'actors': {}, 'splits': {}, 'props': {}, 'palette': {}}
palette = catalog['palette']


def color(key, warm, wash, kind=0, metal=.02, rough=.73, grain=.64):
    palette[key] = [warm, wash, kind, metal, rough, grain]


color('limewood','c88b58','dfd1b6')
color('oldwood','95623e','b3a587')
color('cut','ebba77','ddd1b4')
color('socket','482c29','3b3530')
color('tar','241818','211f1b')
color('coal','221d1b','161511')
color('stubble','654638','4b4640')
color('silver','b5a895','968d79')
color('cork','aa692b','b08551')
color('seal','b02e17','b5361e')
color('thread','d4ab71','d3be93',3)
color('fur','87654f','675e51',3)
color('oxblood','742923','353433',3)
color('cloth','b54b32','645d51',3)
color('night','253239','282d2d',3)
color('navy','33535a','384243',3)
color('parchment','f3dcaf','ecdbc3',1)
color('braid','704022','35271e')
color('bronze','91603c','705135',4,.39,.51)
color('brass','dca557','cb9c58',4,.42,.53)
color('iron','4e514f','403e3a',4,.56,.47)
color('plate','353433','202020',4,.51,.52)
color('nick','c2a27c','b3a384',4,.35,.47)
color('celadon','7d9f98','5f7e79',4,.21,.54)
color('slate','1a2e40','1a2e40',3)
color('shroud','243c4d','243c4d',3)
color('hollow','07141b','07141b')
color('river','42839a','42839a',4,.22,.46)
color('bone','92bfca','92bfca',2)
color('light','bef0ee','bef0ee',5)
color('spark','ffdd90','dbc58f',5)
color('ivory','d6c297','dacbb1')
color('jet','29211f','272624')


def B(p):
    return Vector((p[0], -p[2], p[1]))


def linear(hexcode):
    return tuple((int(hexcode[i:i+2],16) / 255)**2.2 for i in (0,2,4))+(1.,)


def pigment(key):
    if key in bpy.data.materials:
        return bpy.data.materials[key]
    warm, _, kind, metal, rough, grain = palette[key]
    m = bpy.data.materials.new(key)
    m.use_nodes = True
    m.diffuse_color = linear(warm)
    m.metallic = metal
    m.roughness = rough
    nodes = m.node_tree.nodes
    link = m.node_tree.links.new
    bsdf = nodes.get('Principled BSDF')
    bsdf.inputs['Metallic'].default_value = metal
    bsdf.inputs['Roughness'].default_value = rough
    if kind == 5:
        bsdf.inputs['Emission Color'].default_value = linear(warm)
        bsdf.inputs['Emission Strength'].default_value = .64
    tex = nodes.new('ShaderNodeTexCoord')
    tex.location = (-1070, 260)
    bands = nodes.new('ShaderNodeTexWave')
    bands.location = (-830, 250)
    bands.wave_type = 'RINGS' if kind == 0 else 'BANDS'
    bands.rings_direction = 'Z'
    bands.inputs['Scale'].default_value = [4,7,12,16,11,9][kind]
    bands.inputs['Distortion'].default_value = [5,3,14,.72,23,6][kind]
    ramp = nodes.new('ShaderNodeValToRGB')
    ramp.location = (-530, 240)
    ramp.color_ramp.elements[0].color = tuple(c*(1-grain*.27) for c in linear(warm)[:3])+(1.,)
    ramp.color_ramp.elements[1].color = linear(warm)
    bump = nodes.new('ShaderNodeBump')
    bump.location = (-300,-110)
    bump.inputs['Strength'].default_value = .13
    bump.inputs['Distance'].default_value = .0016
    link(tex.outputs['Generated'], bands.inputs['Vector'])
    link(bands.outputs['Fac'], ramp.inputs['Fac'])
    link(ramp.outputs['Color'], bsdf.inputs['Base Color'])
    link(bands.outputs['Fac'], bump.inputs['Height'])
    link(bump.outputs['Normal'], bsdf.inputs['Normal'])
    return m


def collection(name):
    if name not in collections:
        group = bpy.data.collections.new(name)
        scene.collection.children.link(group)
        collections[name] = group
    return collections[name]


def publish(group, name, material, bm, at=(0,0,0), bevel=0):
    if not bm.faces:
        raise ValueError(name)
    bm.normal_update()
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    mesh.update()
    mesh.materials.append(pigment(material))
    obj = bpy.data.objects.new(name, mesh)
    collection(group).objects.link(obj)
    obj.location = B(at)
    obj['game_slot'] = name
    if bevel:
        mod = obj.modifiers.new('削棱 / bevel by hand','BEVEL')
        mod.width = bevel
        mod.segments = 1
        mod.limit_method = 'ANGLE'
        mod.angle_limit = .71
    return obj


class Part:
    """Blender poly lofts. Every stroke is a solid, never a camera-facing line."""
    def __init__(self):
        self.vertices = []
        self.faces = []

    def solid(self, rings):
        n = len(rings[0])
        start = len(self.vertices)
        for ring in rings:
            assert len(ring) == n
            self.vertices.extend(B(p) for p in ring)
        for r in range(len(rings)-1):
            j = start+r*n
            for k in range(n):
                a,b = j+k, j+(k+1)%n
                self.faces.append((a,b,b+n,a+n))
        self.faces.append(tuple(reversed(range(start,start+n))))
        self.faces.append(tuple(range(len(self.vertices)-n,len(self.vertices))))
        return self

    def loft(self, rows, n=20, warp=None, phase=0.0):
        rings = []
        for row in rows:
            y, rx = row[:2]
            rz, x, z = (tuple(row[2:])+(0.,0.))[:3] if len(row)>2 else (rx,0.,0.)
            ring = []
            for k in range(n):
                a = tau*k/n+phase
                p = (x+rx*sin(a), y, z+rz*cos(a))
                ring.append(warp(a,*p) if warp else p)
            rings.append(ring)
        return self.solid(rings)

    def oval(self, c, radius, n=12, m=7, twist=0.):
        if isinstance(radius,(float,int)):
            radius = (radius,)*3
        rows = []
        for i in range(m+1):
            a = (i/m-.5)*(pi-.084)
            rows.append((radius[1]*sin(a),radius[0]*cos(a),radius[2]*cos(a)))
        return self.loft(rows,n,lambda a,x,y,z:(c[0]+x*cos(twist)-y*sin(twist),
                                                 c[1]+x*sin(twist)+y*cos(twist),c[2]+z))

    def box(self, c, size, angle=0., axis='Y', tilt=0.):
        M = Matrix.Rotation(angle,3,axis) @ Matrix.Rotation(tilt,3,'X')
        return self.solid([[Vector(c)+M @ Vector((dx*size[0]/2, dy*size[1]/2,dz*size[2]/2))
                            for dx,dz in ((1,1),(1,-1),(-1,-1),(-1,1))] for dy in (-1,1)])

    def panel(self, points, depth):
        return self.solid([[(x,y,z+d) for x,y,z in points] for d in (0,-depth)])

    def stroke(self, pts, widths, n=7):
        if isinstance(widths,(int,float)):
            widths = [widths]*len(pts)
        vectors = [Vector(p) for p in pts]
        rings = []
        last = None
        for i,v in enumerate(vectors):
            d = (vectors[min(i+1,len(pts)-1)]-vectors[max(i-1,0)]).normalized()
            a = d.orthogonal().normalized() if last is None else (last-d*d.dot(last)).normalized()
            b = d.cross(a)
            if a.length_squared < .01:
                a = d.orthogonal().normalized()
                b = d.cross(a)
            last = a
            rings.append([v+widths[i]*(a*cos(t*tau/n)+b*sin(t*tau/n)) for t in range(n)])
        return self.solid(rings)

    def ring(self, c, r, thick, n=24, axis='Y', tube=6, start=0., end=tau):
        def p(t):
            x = sin(t)*r
            y = cos(t)*r
            offset = (x,0,y) if axis=='Y' else ((x,y,0) if axis=='Z' else (0,x,y))
            return Vector(c)+Vector(offset)
        return self.stroke([p(start+(end-start)*i/n) for i in range(n+1)], thick, tube)

    def merge(self, other):
        n = len(self.vertices)
        self.vertices.extend(other.vertices)
        self.faces.extend(tuple(i+n for i in face) for face in other.faces)
        return self

    def bmesh(self):
        data = bpy.data.meshes.new('temporary')
        data.from_pydata(self.vertices, [], self.faces)
        bm = bmesh.new()
        bm.from_mesh(data)
        bpy.data.meshes.remove(data)
        return bm

    def put(self, group, name, mat, at=(0,0,0), bevel=0):
        return publish(group, name, mat, self.bmesh(), at, bevel)


def fracture(kind, body, trim):
    """Bisect the actual rook and bishop in Blender. Eight radiating cleaves,
    side faces in cut maple, preserve the turned shell and metal rings."""
    original = body.bmesh()
    inset = trim.bmesh()
    for face in inset.faces:
        face.material_index = 1
    # Ring teeth and wood are split together but retain their material ids.
    tmp = bpy.data.meshes.new('temporary')
    inset.to_mesh(tmp)
    inset.free()
    original.from_mesh(tmp)
    bpy.data.meshes.remove(tmp)
    bmesh.ops.recalc_face_normals(original,faces=list(original.faces))
    catalog['splits'][str(kind)] = []
    group = '04 · 顺纹裂开 / rook' if kind==4 else '05 · 顺纹裂开 / bishop'
    for k,(a,b) in enumerate(zip([.08,.88,1.4,2.35,3.0,3.62,4.58,5.33],
                                 [.88,1.4,2.35,3.0,3.62,4.58,5.33,.08+tau])):
        bm = original.copy()
        for angle, sign in ((a,1),(b,-1)):
            # The axis leans slightly along the grain. All cuts share its
            # line, so the eight wedges reproduce the same outer volume.
            normal = B((cos(angle),.031*sin(angle)-.024*cos(angle),-sin(angle)))*sign
            result = bmesh.ops.bisect_plane(bm, geom=list(bm.verts)+list(bm.edges)+list(bm.faces),
                dist=1.e-6,plane_co=B((-.012,0.,.01)),plane_no=normal,clear_inner=True)
            edges = [e for e in result['geom_cut'] if isinstance(e,bmesh.types.BMEdge) and e.is_boundary]
            for face in bmesh.ops.holes_fill(bm, edges=edges, sides=0)['faces']:
                face.material_index = 2
        v = [vert.co for vert in bm.verts]
        center = sum(v,Vector((0,0,0)))/len(v)
        direction = (a+b)*.5
        record = {'center': [center.x,center.z,-center.y], 'angle': direction, 'layers': {}}
        for index, mat in enumerate(['ivory','brass','cut']):
            layer = bm.copy()
            bmesh.ops.delete(layer,geom=[f for f in layer.faces if f.material_index != index],context='FACES')
            if not layer.faces:
                layer.free()
                continue
            for f in layer.faces:
                f.material_index = 0
            bmesh.ops.translate(layer, vec=-center, verts=list(layer.verts))
            name = f'split_{kind}_{k}_{mat}'
            at = (2.7+center.x+.115*sin(direction),center.z,kind-3-center.y+.115*cos(direction))
            publish(group, name, mat, layer, at)
            record['layers'][mat] = name
        catalog['splits'][str(kind)].append(record)
        bm.free()
    original.free()


def turn_pieces():
    for family,group,N,row in (('hall','01 · 厅堂 / maple',28,0),('ink','02 · 墨境 / scholar stones',20,1),
                               ('death','03 · 山河 / bone',12,2)):
        ink = family=='ink'
        dark = family=='death'
        for kind in range(1,9):
            at = ((kind-4.5)*.72,0,row*.79)
            body,trim = Part(),Part()
            # Taper and fluting change with the workshop that made the piece.
            def warp(a,x,y,z):
                radius = (1 + .046*sin(6*a+y*9)*sin(y*6)) if ink else (1+.078*cos(6*a) if dark else 1.)
                return (x*radius+(y*y*.057 if ink and kind!=7 else 0.),y,z*radius)
            f = .181 if kind==1 else .217 if kind<5 else .242
            if kind in (7,8):
                # Low, round, dipped seal, with the same vermilion cartouche
                # across the sets. Reading.tres supplies the recessed letter.
                body.loft([(0,.226),(.006,.247),(.022,.263),(.046,.269),
                           (.114,.269),(.135,.265),(.158,.256),(.169,.239),(.174,.212),
                           (.17,.202),(.17,.188),(.174,.181)],32)
                trim.ring((0,.164,0),.236,.0085,32).ring((0,.173,0),.197,.008,32)
                trim.ring((0,.043,0),.266,.0065,32)
                for i in range(4 if kind==7 else 8):
                    a = (i+.5)*tau/(4 if kind==7 else 8)
                    trim.box((.266*sin(a),.078,.266*cos(a)),(.029,.017,.011),a)
                if dark:
                    for i in range(12):
                        a=i*tau/12
                        trim.box((.26*sin(a),.127,.26*cos(a)),(.036,.02,.017),a)
                elif ink:
                    trim.ring((0,.115,0),.268,.004,32,start=.5,end=4.68)
            else:
                body.loft([(0,f*.83),(.006,f*.95),(.021,f),(.043,f),
                           (.052,f*.96),(.064,f*.86),(.084,f*.86),(.097,f*.92),
                           (.114,f*.88),(.124,f*.76)],N,warp)
                trim.ring((0,.054,0),f*.929,.009,N)
                if dark:
                    for i in range(6):
                        a=i*tau/6
                        trim.box((sin(a)*f*.893,.068,cos(a)*f*.893),(.055,.046,.014),a)
                else:
                    trim.ring((0,.097,0),f*.91,.006,N)
            if kind==1:
                body.loft([(.116,.139),(.15,.104),(.19,.078),(.239,.069),(.25,.096),(.261,.096),
                           (.27,.075),(.286,.061)],N,warp)
                body.oval((.009 if ink else 0,.371,.0),(.111,.107,.111),N,11)
                trim.loft([(.278,.083),(.298,.119),(.313,.123),(.326,.109),(.329,.08)],N,warp)
                trim.ring((0,.247,0),.099,.006,N)
            elif kind==2:
                # A dipped muzzle, not a flat horse silhouette. Separate
                # cheeks and ears keep the knight legible from overhead.
                body.loft([(.114,.18,.181),(.147,.167,.16),(.188,.138,.125,.028,-.002),
                           (.266,.109,.105,.054,-.011),(.372,.087,.078,.083,-.014),
                           (.451,.09,.067,.059,-.012),(.49,.074,.057,.024,-.002),
                           (.51,.032,.032,.002,.01)],N,warp)
                body.loft([(.317,.046,.041,-.156,.057),(.336,.066,.064,-.156,.054),
                           (.38,.089,.074,-.137,.049),(.402,.103,.073,-.102,.036),
                           (.421,.121,.081,-.063,.023),(.483,.124,.079,-.017,0),
                           (.535,.08,.052,-.004,-.017),(.55,.036,.036,.004,-.015)],N,warp)
                for s in (-1,1):
                    body.oval((.003,.43,.068*s),(.067,.071,.037),10,6,-.46)
                    body.stroke([(-.023,.515,s*.046),(-.051,.568,s*.053),(-.091,.605,s*.058)],
                                [.036,.024,.004])
                    trim.oval((-.068,.463,s*.079+.015),(.014,.015,.013),8,5)
                    trim.stroke([(-.063,.576,s*.053),(-.097,.617,s*.059)],[.018,.002])
                trim.stroke([(-.048,.533,.0),(.034,.572,-.014),(.138,.532,-.013),
                             (.187,.415,-.013),(.188,.292,-.01),(.169,.238,0)],
                            [.018,.044,.053,.041,.035,.011],8)
                for j in range(5):
                    p = .122+.058*sin(j*.69)
                    q = .531-.055*j
                    trim.stroke([(p-.03,q,0),(p+.048,q+.038,0),(p+.077,q+.022,0)],
                                [.032,.018,.003])
                trim.stroke([(-.208,.384,.099),(-.14,.408,.115),(-.102,.365,.092)],.009)
                trim.ring((0,.133,0),.173,.012,N)
            elif kind==3:
                body.loft([(.116,.175),(.154,.134),(.183,.112),(.228,.083),(.324,.079),
                           (.385,.089),(.406,.142),(.432,.137),(.449,.085)],N,warp)
                body.loft([(.434,.078),(.466,.122),(.516,.143),(.564,.136),(.615,.11),
                           (.655,.063),(.702,.024)],N,warp)
                body.oval((.023 if ink else 0.,.708,0),.038,12,7)
                trim.ring((.014 if ink else 0,.421,0),.144,.013,N)
                # Diagonal mitre cut straddles both front and back.
                for s in (-1,1):
                    trim.stroke([(-.079,.457,s*.082),(-.051,.503,s*.135),(.008,.555,s*.141),
                                 (.066,.599,s*.106),(.101,.62,s*.042)], [.009,.015,.017,.016,.008])
                trim.stroke([(.0,.548,-.141),(.072,.6,-.098),(.11,.612,0),
                             (.072,.6,.098),(.0,.548,.141)],.012)
            elif kind==4:
                body.loft([(.117,.176),(.169,.15),(.256,.132),(.342,.129),(.368,.142),
                           (.408,.19),(.452,.193),(.462,.163)],N,warp)
                trim.ring((.008 if ink else 0,.377,0),.159,.012,N).ring((0,.423,0),.191,.007,N)
                for i in range(6):
                    a = i*tau/6+pi/6
                    (trim if i%2==0 else body).box((.157*sin(a),.497,.157*cos(a)),
                                                   (.122,.107,.083),a)
                    trim.box((.157*sin(a),.547,.157*cos(a)),(.121,.014,.085),a)
                    if dark:
                        trim.stroke([(.161*sin(a),.431,.161*cos(a)),(.129*sin(a),.256,.129*cos(a))],
                                    [.027,.003])
            elif kind in (5,6):
                h = .47 if kind==5 else .51
                body.loft([(.114,.19),(.16,.156),(.229,.114),(.311,.088),(h-.057,.083),
                           (h-.035,.095),(h-.011,.146),(h+.009,.16),(h+.031,.121),(h+.051,.104)],
                          N,warp)
                trim.ring((.013 if ink else 0,h+.014,0),.161,.011,N).ring((0,h-.048,0),.095,.009,N)
                if kind==5:
                    body.loft([(.515,.099),(.553,.123),(.617,.155),(.647,.16)],N,warp)
                    trim.ring((.017 if ink else 0,.616,0),.163,.012,N)
                    body.oval((.015 if ink else 0,.692,0),.066,14,8)
                    for i in range(8):
                        a=i*tau/8
                        r = .215 if not dark else .223
                        tip = Vector((r*sin(a),.761-(i%2)*.051,r*cos(a)))
                        trim.stroke([(.134*sin(a),.572,.134*cos(a)),
                                     (.164*sin(a),.655,.164*cos(a)),tip],[.026,.042,.013])
                        trim.oval(tip,.028 if i%2==0 else .021,8,5)
                else:
                    body.loft([(.553,.093),(.595,.159),(.641,.18),(.663,.171),
                               (.691,.109),(.708,.053)],N,warp)
                    trim.ring((.015 if ink else 0,.646,0),.183,.015,N)
                    trim.box((.007,.801,.0),(.078,.242,.064)).box((.007,.82,.0),(.302,.076,.064))
                    trim.oval((.007,.819,0),(.067,.067,.062),8,5)
                    if dark:
                        for s in (-1,1):
                            trim.stroke([(.131*s,.65,0),(.161*s,.716,0),(.14*s,.784,0)],
                                        [.025,.017,.007])
            base = f'{family}_{kind}'
            body.put(group,base+'_body','ivory' if not dark else 'bone',at,.0025)
            trim.put(group,base+'_inlay','seal' if kind>6 else ('river' if dark else 'brass'),at,.002)
            if family=='hall' and kind in (3,4):
                fracture(kind,body,trim)
            if family=='hall' and kind==1:
                scar = Part()
                for s in (-1,1):
                    scar.stroke([(.043,.464,s*.036),(.019,.441,s*.083),(.047,.398,s*.099),
                                 (.015,.355,s*.111),(.025,.324,s*.102)],
                                [.006,.012,.009,.013,.007],6)
                    scar.stroke([(.047,.396,s*.099),(.077,.381,s*.083),(.1,.392,s*.049)],
                                [.008,.007,.001],6)
                    scar.stroke([(-.022,.27,s*.086),(-.041,.211,s*.066),(-.022,.174,s*.089),
                                 (-.062,.136,s*.1)], [.005,.008,.009,.004])
                scar.stroke([(.042,.463,-.033),(.023,.478,.0),(.042,.463,.033)],.009)
                scar.put(group,'mended','brass',at)
    chip = Part().solid([[(.0,0.,.005),(.0,.005,-.002),(.0,-.006,-.004)],
                        [(.036,.003,.002),(.036,.004,.0),(.036,.001,-.001)]])
    chip.put('04 · 顺纹裂开 / rook','splinter','cut',(2.7,0,1.5))


def relics():
    group = '06 · 腰间棋盒 / register'
    base = (0,0,2.57)
    def item(name, mat, part, target='FieldBox', parent='.', offset=(0,0,0), bevel=.002):
        key = target.lower()+'_'+name.lower()
        part.put(group,key,mat,Vector(base)+Vector(offset),bevel)
        catalog['props'].setdefault(target,[]).append([parent,name,key,mat])
    item('Bottom','braid',Part().box((0,.016,0),(.46,.032,.24)),bevel=.005)
    item('Lining','oxblood',Part().box((0,.034,0),(.437,.011,.216)))
    walls,brass,lining = Part(),Part(),Part()
    for s in (-1,1):
        walls.box((s*.223,.055,0),(.014,.052,.24)).box((0,.055,s*.113),(.446,.052,.014))
        brass.box((s*.175,.039,.121),(.026,.076,.006))
        for t in (-1,1):
            brass.box((s*.211,.073,t*.114),(.042,.017,.018))
            brass.box((s*.225,.073,t*.092),(.015,.017,.036))
        for y in (.021,.061):
            brass.oval((s*.175,y,.126),.006,8,4)
        lining.ring((s*.105,.041,0),.098,.008)
    walls.box((0,.056,0),(.007,.034,.212))
    brass.box((0,.059,.123),(.054,.043,.008))
    item('Joint','oldwood',walls)
    item('Sockets','cloth',lining)
    item('CornerGuards','brass',brass)
    lid_pivot = (0,.08,-.119)
    item('Veneer','oldwood',Part().box((0,.015,.119),(.46,.03,.24)),parent='Lid',offset=lid_pivot)
    item('Velvet','cloth',Part().box((0,-.001,.119),(.423,.005,.207)),parent='Lid',offset=lid_pivot)
    bands = Part().box((0,.021,.239),(.056,.026,.011))
    for s in (-1,1):
        bands.box((s*.174,.031,.119),(.028,.005,.236))
        bands.box((s*.174,.015,.014),(.044,.034,.027))
        bands.box((s*.215,.032,.119),(.006,.004,.228))
    item('Hinges','brass',bands,parent='Lid',offset=lid_pivot)
    item('Emblem','brass',Part().stroke([(-.033,.034,.116),(0,.034,.076),(.033,.034,.116),
                                       (0,.034,.157),(-.033,.034,.116)],.006),parent='Lid',offset=lid_pivot)
    base = (.54,0,2.57)
    seal = Part().box((0,.019,0),(.196,.038,.304)).box((0,.021,-.151),(.139,.034,.04))
    item('Tablet','braid',seal,'NorthPass',bevel=.009)
    face = Part().box((0,.04,.011),(.157,.011,.232))
    item('Paper','parchment',face,'NorthPass')
    frame = Part()
    for s in (-1,1):
        frame.box((s*.083,.045,.012),(.007,.007,.251))
        frame.box((0,.045,s*.121+.012),(.165,.007,.006))
        for d in (-1,1):
            frame.oval((s*.084,.046,.01+d*.122),.007,7,5)
    frame.ring((0,.042,-.14),.017,.005,14)
    item('ThumbTacks','brass',frame,'NorthPass')
    cord = Part().stroke([(.0,.044,-.14),(.036,.066,-.186),(.041,.038,-.226),
                          (.025,.013,-.265),(-.033,.012,-.271),(-.038,.037,-.189),
                          (-.009,.048,-.14)],.009,7)
    cord.oval((.026,.015,-.265),.015,8,6)
    for j in range(5):
        cord.stroke([(.021,.015,-.267),(.074+j*.004,.013,-.276+j*.009),
                     (.125+j*.006,.009,-.262+j*.013)],[.007,.006,.002])
    item('Carmine','seal',cord,'NorthPass')


class Figure:
    def __init__(self, role):
        self.role = role
        self.prefix = 'Ferryman' if role=='river' else 'Mortal'
        self.scene = 'caretaker' if role=='clerk' else 'listener'
        self.x,self.group = {'hero':(-2.5,'07 · 守关人 / veteran'),
                             'clerk':(0,'08 · 保管员 / clerk'),
                             'river':(2.5,'09 · 摆渡人 / ferryman')}[role]
        self.target = catalog['actors'].setdefault(self.scene,[])

    def piece(self, label, mat, part, parent='.', bevel=0., exact=False, at=None):
        name = label if exact else self.prefix+label
        key = '_'.join([self.role,parent.replace('/','_'),label]).replace('._','').lower()
        if at is None:
            at = (self.x,1.82 if parent=='Head' else 0.,4.44)
        ob = part.put(self.group,key,mat,at,bevel)
        if parent=='Head':
            scale = .8 if self.role=='clerk' else .65
            ob.scale = (scale,)*3
        self.target.append([parent,name,key,mat])
        return ob

    def head(self, label, mat, part, bevel=.0, exact=False):
        return self.piece(label,mat,part,'Head',bevel,exact)

    def face(self):
        elder = self.role=='clerk'
        width = .245 if elder else .286
        # Planes in the cheek and jaw. The eye cavity is cut into the
        # profile; the socket has a lower lid and an off-centre pupil.
        face = Part().loft([(-.35,.082,.08,.006,.112),(-.315,.137,.139,0,.079),
                           (-.254,.179,.176,0,.044),(-.181,width*.88,.204,.002,.028),
                           (-.103,width*.98,.235,0,.011),(-.055,width,.22,0,.005),
                           (.013,width,.213,0,-.001),(.079,width,.251,0,.004),
                           (.167,width*.974,.24,0,0),(.237,width*.91,.214,0,0),
                           (.326,width*.62,.147,0,.0),(.365,width*.29,.089,.0,.0)],
                           22,lambda a,x,y,z: (x,y,z+.009*sin(5*a+y*7)))
        for s in (-1,1):
            face.oval((s*width,-.063,-.008),(.052,.097,.063),11,7,.08*s)
        face.loft([(-.166,.034,.034,.006,.277),(-.144,.059,.052,0,.264),
                   (-.111,.05,.057,0,.252),(.051,.029,.02,0,.226)],9)
        self.head('Mask','limewood',face,.002)
        detail, shadow, creases, hair, grey, dots, eyes = [Part() for _ in range(7)]
        for s in (-1,1):
            ex,ey = s*(.107 if elder else .12),(.003 if elder else -.013)+(s*.009)
            shadow.oval((ex,ey,.203),(.076 if elder else .09,.054,.046),14,8,s*.15)
            if elder:
                eyes.oval((.106*s,ey+.002,.241),(.053,.047,.019),12,6)
                detail.oval((.097*s,ey-.002,.257),(.027,.037,.017),11,7)
                dots.oval((.097*s-.009,ey+.014,.274),.009,8,5)
                grey.stroke([(s*.041,.083,.242),(s*.095,.114,.24),(s*.172,.091,.186),
                             (s*.196,.059,.142)],[.013,.024,.018,.003])
            else:
                # A narrow slit with the lid drooping at the temple.
                eyes.stroke([(.05*s,ey,.236),(.102*s,ey+.007,.248),
                             (.153*s,ey+.005,.236),(.192*s,ey+.002,.214)],
                            [.006,.022,.017,.004])
                detail.oval((.112*s,ey+.003,.264),(.018,.024,.009),10,6)
                detail.stroke([(.046*s,ey+.009,.246),(.108*s,ey+.029,.259),
                               (.172*s,ey+.025,.238),(.202*s,ey+.008,.208)],
                              [.005,.01,.009,.003])
                dots.oval((.111*s-.006,ey+.01,.273),.0055,7,4)
                hair.stroke([(.016*s,.072+.014*s,.26),(.078*s,.083,.256),
                             (.154*s,.101,.208),(.231*s,.089,.143)],
                            [.009,.031,.027,.005],8)
                grey.stroke([(.094*s,.095,.258),(.17*s,.11,.202),
                             (.22*s,.098,.162)],[.004,.009,.001])
                creases.stroke([(.067*s,ey-.046,.236),(.132*s,ey-.066,.22),
                                (.206*s,ey-.049,.165)],[.003,.011,.001])
            creases.stroke([(.053*s,ey-.031,.249),(.126*s,ey-.047,.235),
                            (.187*s,ey-.034,.193)],[.004,.009,.002])
            detail.stroke([(.018*s,-.155,.286),(.047*s,-.142,.29)], [.002,.009])
            creases.stroke([(.059*s,-.134,.245),(.094*s,-.161,.228),
                            (.126*s,-.223,.185)],[.002,.006,.002])
            creases.stroke([(.161*s,-.098,.206),(.213*s,-.117,.151)],
                           [.005,.001])
            # The temples and apron string have exposed rotary pegs.
            hair.oval((s*(width-.017),.089,-.016),(.069,.146,.108),11,7)
            grey.stroke([(s*(width-.023),.123,.096),(s*(width-.013),.02,.084),
                         (s*(width-.031),-.121,.093)],[.02,.035,.004])
            detail.oval((s*(width+.023),-.055,.044),(.024,.034,.014),8,6)
        creases.stroke([(-.082,.133,.241),(-.014,.13,.259),(.08,.135,.24)],
                       [.003,.005,.002])
        creases.stroke([(-.068,.161,.243),(.04,.166,.248),(.11,.167,.226)],
                       [.001,.004,.001])
        detail.stroke([(-.076,-.22,.215),(-.026,-.231,.225),(.016,-.229,.23),
                       (.051,-.228,.224),(.095,-.219 if elder else -.244,.197)],
                      [.003,.01,.011,.01,.002])
        if elder:
            for s in (-1,1):
                grey.stroke([(.011*s,-.172,.248),(.06*s,-.184,.252),(.121*s,-.179,.206),
                             (.161*s,-.153,.169)],[.016,.033,.024,.005])
        else:
            # Split, salt-streaked beard, with the carved mouth left visible.
            hair.loft([(-.398,.041,.058,.015,.151),(-.348,.122,.089,.0,.134),
                       (-.292,.166,.131,.0,.092),(-.257,.172,.107,0,.083)],16)
            for s in (-1,1):
                hair.stroke([(.007*s,-.175,.247),(.046*s,-.19,.246),(.109*s,-.19,.208),
                             (.14*s,-.255,.163)],[.01,.025,.027,.009])
                hair.stroke([(.238*s,-.105,.099),(.19*s,-.207,.142),(.134*s,-.28,.17)],
                            [.024,.036,.033])
                for j in range(4):
                    grey.stroke([((.029+.029*j)*s,-.272+.003*j,.224-.008*j),
                                 ((.027+.027*j)*s,-.326+.013*j,.223-.006*j),
                                 ((.021+.015*j)*s,-.371+.011*j,.203-.005*j)],
                                [.004,.008,.002])
                grey.stroke([(.042*s,-.177,.259),(.1*s,-.195,.225),(.137*s,-.222,.182)],
                            [.004,.009,.003])
            creases.stroke([(.16,.168,.207),(.128,.092,.227),(.16,-.073,.207),
                            (.124,-.116,.226)],[.002,.006,.005,.001])
        self.head('FaceCuts','tar',detail)
        self.head('EyeSocket','socket',shadow)
        self.head('OldPine','oldwood',creases)
        self.head('Lacquer','parchment',eyes)
        self.head('Glint','spark',dots)
        self.head('Veil','stubble',hair)
        self.head('Silver','silver',grey)

    def road_hat(self):
        # The dip in the outer edge throws an oblique shadow but never
        # covers both eyes. Uneven plaiting and a patched segment at left.
        def tilt(a,x,y,z):
            return (x,y-.124*x+.065*z+.011*sin(5*a),z)
        hat = Part().loft([(.183,.728),(.191,.793),(.207,.837),(.235,.832),(.26,.785),
                           (.322,.602),(.389,.427),(.484,.245),(.524,.216),(.539,.136)],40,tilt)
        reeds = Part()
        for i in range(40):
            a=tau*i/40
            if 29 <= i <= 31:
                continue
            chain = [tilt(a,r*sin(a),y,r*cos(a)) for y,r in ((.224,.828),(.261,.784),(.328,.608),
                                                              (.401,.418),(.495,.244))]
            reeds.stroke(chain,[.008,.009,.006,.011 if i%4==0 else .006,.005],5)
        for y,r in ((.232,.824),(.29,.72),(.451,.313),(.525,.208)):
            reeds.stroke([tilt(a,r*sin(a),y,r*cos(a)) for a in [tau*i/40 for i in range(41)]],.009)
        self.head('ReedHat','braid',hat,.005)
        self.head('HatCord','cork',reeds)
        bind = Part()
        for r,y in ((.823,.212),(.791,.263),(.274,.472)):
            bind.stroke([tilt(a,r*sin(a),y,r*cos(a)) for a in [tau*i/40 for i in range(41)]],.014)
        patch = Part()
        for j in range(3):
            a = (28.4+j*1.43)*tau/40
            patch.stroke([tilt(a,.82*sin(a),.233,.82*cos(a)),tilt(a,.697*sin(a),.311,.697*cos(a)),
                          tilt(a,.52*sin(a),.37,.52*cos(a))],[.022,.026,.012])
        for s in (-1,1):
            bind.stroke([(.304*s,.182,.056),(.279*s,-.088,.08),(.151*s,-.365,.125)],
                        [.012,.014,.008])
        bind.oval((0,.545,0),(.094,.024,.094))
        self.head('MendedReed','thread',patch)
        self.head('BraidedEdge','bronze',bind)
        tassel = Part().stroke([(.53,.147,.406),(.536,-.027,.419),(.506,-.164,.422)],.011)
        tassel.oval((.502,-.188,.425),(.023,.039,.023),9,6)
        for j in range(4):
            tassel.stroke([(.504,-.219,.427),(.487+j*.012,-.3,.429),
                           (.476+j*.016,-.34-j*.011,.427)],[.006,.009,.003])
        self.head('Tassel','seal',tassel)

    def glasses(self):
        frames, lens, chain, visor = Part(),Part(),Part(),Part()
        for s in (-1,1):
            c=(s*.126,-.007,.286)
            frames.ring(c,.113,.013,26,'Z',7)
            frames.stroke([(.235*s,-.002,.281),(.266*s,.017,.144),(.261*s,.028,-.034)],.012)
            frames.oval((.246*s,.003,.282),.018,8,5)
            lens.ring(c,.099,.006,8,'Z',5,start=-.96,end=.32)
            lens.stroke([(.126*s-.077,.02,.288),(.126*s-.051,.046,.289)],[.006,.002])
        frames.stroke([(-.018,.012,.29),(.0,.027,.294),(.018,.012,.29)],.009)
        for j in range(10):
            t = j/9
            chain.ring((.25+.021*sin(t*pi),-.018-t*.314,.279-.17*t),.02,.0045,8,
                       'X' if j%2 else 'Z',5)
        chain.oval((.25,-.345,.116),(.018,.024,.018),8,5)
        hat = Part().loft([(.204,.247),(.219,.296),(.295,.306),(.371,.361),
                           (.406,.349),(.433,.308),(.451,.224)],26,
                          lambda a,x,y,z:(x,y+.07*x+.014*sin(5*a),z+.041))
        band = Part().loft([(.222,.299),(.259,.31),(.278,.304)],26,
                           lambda a,x,y,z:(x,y+.07*x,z+.041))
        visor.loft([(.198,.241,.116,0,.274),(.219,.265,.13,0,.258),
                    (.226,.25,.115,0,.241)],24,lambda a,x,y,z:(x,y+.07*x,z))
        frames.oval((.0,.269,.357),(.055,.047,.018),12,6)
        visor.oval((.0,.269,.371),(.023,.028,.014),8,5)
        self.head('Rims','brass',frames,.001,True)
        self.head('Light','cut',lens,0,True)
        self.head('Chain','brass',chain)
        self.head('Cap','night',hat,.003,True)
        self.head('Band','braid',band,.002,True)
        self.head('Features','tar',visor,.002,True)

    def haunts(self):
        # Sockets are real negative spaces. Split visor with two long
        # cheek flukes, tall folded headdress and a suspended river drop.
        void = Part().oval((0,.007,.01),(.292,.426,.234),17,11)
        hood,mask,trim,blades = Part(),Part(),Part(),Part()
        for s in (-1,1):
            hood.panel([(.005*s,.408,.239),(.221*s,.204,.248),(.299*s,-.063,.255),
                        (.33*s,-.406,.239),(.423*s,-.481,.117),(.384*s,.077,.127),
                        (.294*s,.367,.082),(.016*s,.689,.003)],.213)
            mask.panel([(.004*s,.033,.317),(.068*s,.124,.291),(.276*s,.213,.17),
                        (.232*s,.068,.236),(.11*s,.036,.288),(.044*s,-.101,.317),
                        (.029*s,-.27,.322)],.068)
            mask.panel([(.235*s,.09,.228),(.254*s,-.092,.233),(.215*s,-.152,.269),
                        (.146*s,-.17,.277),(.046*s,-.348,.303),(.086*s,-.124,.308),
                        (.177*s,-.088,.294)],.042)
            trim.stroke([(.0,.414,.219),(.176*s,.231,.275),(.284*s,-.036,.28),
                         (.354*s,-.421,.26),(.182*s,-.346,.292),(.003*s,-.478,.357)],
                        [.015,.019,.016,.014,.02,.009])
            trim.stroke([(.048*s,.038,.317),(.11*s,.129,.28),(.275*s,.215,.177)],
                        [.006,.009,.004])
            blades.stroke([(.075*s,-.033,.271),(.121*s,-.018,.27),(.176*s,-.042,.252)],
                          [.004,.013,.001])
            blades.stroke([(.0,.303,.247),(.068*s,.186,.255),(.04*s,.127,.281)],[.005,.01,.002])
        trim.stroke([(0,.228,.274),(0,.105,.308),(0,-.217,.341)],[.006,.023,.005])
        self.head('Veil','hollow',void)
        self.head('Hood','slate',hood,.006)
        self.head('Mask','bone',mask,.005)
        self.head('Edge','river',trim)
        self.head('Lantern','light',blades)
        halo,teeth = Part(),Part()
        for i in range(4):
            a=pi*i/2
            halo.ring((0,.131,-.201),.673,.024,18,'Z',7,a+.054,a+1.51)
            teeth.ring((0,.131,-.215),.612,.011,18,'Z',7,a+.13,a+1.46)
            for j in range(7):
                t = a+j*.209+.148
                teeth.stroke([(.654*sin(t),.131+.654*cos(t),-.201),
                              ((.698+.042*(j%2))*sin(t),.131+(.698+.042*(j%2))*cos(t),-.201)],
                             [.013,.003])
        self.head('Halo','river',halo)
        self.head('HaloStud','bone',teeth)

    def body(self):
        death = self.role=='river'
        clerk = self.role=='clerk'
        chest = Part().loft([(-.38,.673,.384),(-.167,.65,.347),(.255,.571,.31),
                             (.45,.531,.304),(.683,.52,.31),(.876,.541,.32),
                             (1.207,.599,.356),(1.342,.597,.327),(1.413,.462,.266),
                             (1.463,.244,.217)],32,
                            lambda a,x,y,z:(x*(1+.036*sin(7*a+y)),y+.027*sin(4*a+y),z+.024*sin(8*a-y)))
        chest.loft([(1.363,.202),(1.486,.167),(1.633,.156)],18)
        self.piece('Mantle','slate' if death else ('navy' if clerk else 'night'),chest)
        if clerk:
            self.apron()
            return
        def wrap(a,x,y,z):
            forward = max(0,cos(a))
            return (x,y-.10*forward+.12*x+.043*sin(3*a+1.21),z+.024*sin(5*a+y*3))
        drape = Part().loft([(.937,.676,.421),(1.039,.71,.427),(1.108,.764,.455),
                            (1.28,.797,.469),(1.376,.713,.43),(1.411,.571,.378),
                            (1.45,.33,.326)],36,wrap)
        scarf = Part().loft([(1.218,.377,.383),(1.301,.49,.41),(1.372,.633,.401),
                             (1.428,.576,.392),(1.455,.48,.363),(1.505,.303,.291),
                             (1.552,.228,.221)],36,
                            lambda a,x,y,z:(x,y-.189*max(0.,cos(a))-.087*x+.04*sin(4*a+2),z))
        self.piece('Stole','shroud' if death else 'oxblood',drape)
        # A second, high wrap covers the base of the turned neck. The
        # fold widens over the breast, then tucks under the heavy cloak.
        collar = Part().loft([(1.183,.514,.418),(1.289,.584,.453),
                              (1.367,.571,.431),(1.472,.435,.369),
                              (1.525,.329,.321),(1.586,.239,.233)],36,
                             lambda a,x,y,z:(x,y+.057*x+.028*sin(3*a-.7),z+.018*sin(5*a+y)))
        crease = Part()
        for y,r,q in ((1.292,.592,.47),(1.381,.547,.432),(1.478,.431,.377)):
            crease.stroke([(r*sin(a),y+.047*sin(3*a-.7)+.076*sin(a)-.033*cos(a),q*cos(a))
                            for a in [-1.35+2.7*j/24 for j in range(25)]],
                           [.011+.017*sin(j*pi/24) for j in range(25)],6)
        self.piece('CollarWrap','slate' if death else 'oxblood',collar)
        self.piece('FoldLines','shroud' if death else 'cloth',crease)
        hem = Part()
        for h,r in ((.952,.43),(.993,.439)):
            pts = []
            for j in range(37):
                a=tau*j/36
                pts.append(wrap(a,.705*sin(a),h,r*cos(a)))
            hem.stroke(pts,.009 if h>.98 else .015)
        for s in (-1,1):
            hem.stroke([(.009*s,1.063,.485),(.196*s,1.114,.471),(.373*s,1.196,.401),
                        (.539*s,1.247,.344),(.64*s,1.31,.243)],[.014,.014,.011,.013,.005])
        if death:
            for i in range(3):
                for s in (-1,1):
                    hem.stroke([(.044*s,.842+i*.096,.451),(.283*s,.935+i*.101,.435),
                                (.499*s,1.04+i*.094,.348),(.577*s,1.08+i*.101,.289)],
                               [.007,.025,.015,.005])
            self.piece('Ribs','river',hem)
            shade = Part()
            for s in (-1,1):
                for j in range(7):
                    x=(.556+.046*j)*s
                    shade.stroke([(x*.92,1.312,.192),(x,1.17,.272-j*.025),
                                  (x*(1.12+.033*cos(j)),.534-j*.038,.193-j*.028),
                                  (x*1.089,.025+j*.061,.195-j*.034)],[.027,.049,.029,.003])
            self.piece('Lappets','shroud',shade)
            self.piece('Fold','slate',scarf)
            drop = Part().stroke([(0,1.13,.48),(0,1.032,.49),(0,.958,.48)],[.008,.038,.004])
            self.piece('Clasp','light',drop)
            return
        self.piece('Drape','cloth',scarf)
        # Four buckled rows of lamellar armour. Nicks are actual raised
        # polished corners on a few plates, not a repeating colour map.
        armour, edge, strap, skin = Part(),Part(),Part(),Part()
        for j in range(5):
            for i in range(7):
                a=(i-3)*.243+(.036 if j%2 else 0)
                x=.55*sin(a)
                z=.355*cos(a)
                y=.307+j*.118+.019*cos(a*3)
                armour.box((x,y,z),(.122,.126,.035),a,tilt=-.087)
                for s in (-1,1):
                    pt=(x+.035*s*cos(a),y+.033,z+.02-.035*s*sin(a))
                    hem.oval(pt,.009,7,4)
                if (j*7+i)%5==3:
                    edge.stroke([(x+.021*cos(a),y-.048,z+.025-.021*sin(a)),
                                 (x-.052*cos(a),y-.044,z+.024+.052*sin(a))],[.008,.001])
        for s in (-1,1):
            for j in range(3):
                x=(.565+j*.068)*s
                y=1.343-.089*j
                z=.278-.018*j
                armour.box((x,y,z),(.248,.126,.103),-s*.291,'Z',-.094)
                edge.stroke([(x-.089,y-.058+.026*s,z+.057),(x+.076,y-.058-.021*s,z+.057)],
                            [.005,.009])
                for k in (-1,1):
                    hem.oval((x+.073*k,y-.016*k*s,z+.054),.015,7,5)
        # A worn baldric with the outline of an old, unpicked insignia.
        strap.stroke([(-.48,1.371,.277),(-.441,1.247,.411),(-.318,1.093,.463),
                      (-.193,.922,.466),(-.116,.804,.405),(.082,.615,.381),
                      (.316,.33,.312)], [.057,.061,.063,.063,.053,.049,.04],8)
        for j in range(7):
            t=j/6
            a=Vector((-.442,1.245,.471)).lerp(Vector((-.211,.926,.533)),t)
            for s in (-1,1):
                p=a+Vector((s*.025,.019*s,.0))
                skin.stroke([p,p+Vector((.01,-.012,0))],.0045)
        for j in range(8):
            a=(j-2)*.104
            p=Vector(wrap(a,.685*sin(a),.974,.457*cos(a)))
            skin.stroke([p,p+Vector((.017,.036,.0))],.005)
        clasp = Part()
        for s in (-1,1):
            clasp.stroke([(-.091,1.138,.499),(-.091+.081*s,1.039,.504),(-.091,.934,.503)],.019)
        clasp.oval((-.09,1.04,.51),(.034,.043,.022),10,6)
        self.piece('Stitches','bronze',hem)
        self.piece('Lamellae','iron',armour,bevel=.007)
        self.piece('Chips','nick',edge)
        self.piece('Baldric','braid',strap)
        self.piece('Sutures','thread',skin)
        self.piece('Clasp','brass',clasp)

    def apron(self):
        neck = Part().loft([(1.354,.203),(1.459,.175),(1.54,.158),(1.613,.147)],18)
        self.piece('Neck','oldwood',neck,exact=True)
        apron = Part().loft([(-.141,.573,.219,.0,.135),(.486,.442,.155,.0,.205),
                             (.859,.359,.103,.0,.265),(1.032,.337,.081,0,.304),
                             (1.192,.301,.046,0,.324)],24,
                            lambda a,x,y,z:(x,y,z+.011*sin(8*a+y)))
        strap, ivory, gilt, ribbon, pockets, fold = [Part() for _ in range(6)]
        for s in (-1,1):
            strap.stroke([(.202*s,1.122,.367),(.307*s,1.306,.309),
                          (.39*s,1.392,.217),(.427*s,1.409,-.036)],
                         [.035,.048,.053,.031],8)
            ivory.panel([(.0,1.281,.412),(.188*s,1.473,.319),(.307*s,1.363,.358),
                         (.171*s,1.194,.387)],.063)
            ribbon.panel([(.0,1.314,.459),(.162*s,1.37,.459),(.183*s,1.231,.459),
                          (.021*s,1.245,.459)],.061)
            for j in range(9):
                t=j/8
                a=Vector((.256*s,1.145,.359)).lerp(Vector((.44*s,.078,.26)),t)
                gilt.stroke([a,a+Vector((.004*s,-.051,0))],.0032)
            fold.oval((.531*s,1.257,.235),(.159,.137,.139),13,7)
            gilt.oval((.517*s,1.219,.364),.025,9,6)
            gilt.oval((.209*s,1.128,.39),.017,8,5)
        pockets.box((0,1.077,.387),(.326,.099,.027)).box((-.113,.84,.369),(.216,.17,.029))
        ivory.box((-.118,.93,.369),(.153,.034,.019))
        for y in (1.027,1.126):
            gilt.box((.0,y,.4),(.339,.009,.008))
        for i in range(5):
            gilt.box((-.211+i*.041,.892,.385),(.021,.005,.005))
        gilt.oval((0,1.3,.461),(.036,.048,.026),9,6)
        gilt.ring((.176,.981,.393),.045,.008,14,axis='Z')
        gilt.stroke([(.176,.936,.392),(.168,.827,.39),(.19,.826,.389)],.009)
        self.piece('Apron','braid',apron,exact=True)
        self.piece('Binding','oldwood',strap,exact=True)
        ivory.loft([(1.384,.211,.24),(1.437,.214,.229),(1.508,.168,.172)],24)
        self.piece('Collar','parchment',ivory,exact=True)
        self.piece('Pins','brass',gilt,exact=True)
        self.piece('Tie','night',ribbon,'.',.004,True)
        self.piece('Pockets','coal',pockets,bevel=.003)
        self.piece('Epaulets','night',fold,exact=True)


    def hands(self):
        death = self.role=='river'
        clerk = self.role=='clerk'
        skin_mat = 'bone' if death else ('limewood' if clerk else 'oldwood')
        sleeve_mat = 'slate' if death else ('navy' if clerk else 'night')
        band_mat = 'river' if death else ('braid' if clerk else 'oxblood')
        metal_mat = 'river' if death else 'brass'
        for s in (-1,1):
            side = 'LeftArm' if s==-1 else 'RightArm'
            palm = side+'/Hand'
            base = Vector((self.x+.63*s,.404,5.022))
            def socket(label, mat, shape, offset=(0,0,0), parent=palm, bevel=0):
                return self.piece(label,mat,shape,parent,bevel=bevel,at=base+Vector(offset))
            # Folded cloth lofts are scaled along the shoulder-elbow and
            # elbow-wrist axes, leaving fixed-width turned wrist pieces.
            for upper in (True,False):
                if upper:
                    profile = [(-.595,.094),(-.557,.16),(-.49,.196),(-.377,.183),(-.32,.21),
                               (-.28,.206),(-.209,.193),(-.031,.21),(.217,.223),(.395,.247),
                               (.486,.23),(.569,.172),(.617,.079)]
                else:
                    profile = [(-.542,.123),(-.483,.144),(-.352,.158),(-.211,.15),(-.155,.179),
                               (-.119,.184),(.095,.173),(.23,.193),(.285,.187),(.331,.206),
                               (.416,.157),(.448,.112),(.493,.083)]
                def fold(a,x,y,z):
                    m = 1+.076*sin(7*a+y*2.2)+.038*sin(13*a-y*2)
                    return x*m,y+.026*sin(2*a+13*y),z*m
                cloth = Part().loft(profile,20,fold)
                ob=socket('ReachUpper' if upper else 'ReachForearm',sleeve_mat,cloth,
                          (0,.662 if upper else .22,-.53 if upper else -.28),side)
                ob.scale=(.86,.86,.65 if upper else .75)
                ob.rotation_euler.x=.27 if upper else -1.06
            # Fixed sleeve used only in the legacy title offer pose.
            fixed = Part().stroke([(0,0,0),(.062*s,-.248,.254),(.006*s,-.371,.456),
                                   (-.083*s,-.45,.635)],[.161,.15,.117,.093],13)
            cuff = Part().stroke([(-.077*s,-.449,.603),(-.098*s,-.471,.683)],[.123,.111],13)
            socket('Sleeve',sleeve_mat,fixed,(0,.869,-.788),side).hide_viewport=True
            socket('Cuff',band_mat,cuff,(0,.869,-.788),side).hide_viewport=True
            # Cuff pivot (0,.07,-.163) rotates local Y along the wrist.
            moving = Part().loft([(-.077,.124),(-.058,.142),(-.031,.135),(.025,.117),
                                  (.057,.118),(.068,.104)],16,
                                 lambda a,x,y,z:(x,y+.007*sin(3*a),z+.016))
            ob=socket('MovingCuff',band_mat,moving,(0,.07,-.163))
            ob.rotation_euler.x=-pi/2
            # Carved palm and metacarpals. Joint axes now originate exactly
            # at the wood turning pins, so closing a finger leaves no gap.
            hand, pins, marks = Part(),Part(),Part()
            if not death:
                hand.solid([[(x*sin(a),y+h*cos(a),z) for a in [tau*k/16 for k in range(16)]]
                           for z,x,h,y in [(-.156,.073,.049,.035),(-.089,.086,.05,.017),
                                           (-.047,.099,.053,.005),(.013,.107,.053,.0),
                                           (.059,.102,.042,.0),(.083,.081,.027,-.007)]])
                hand.oval((-.078*s,-.013,-.007),(.046,.041,.067),10,6)
                for j in range(4):
                    x=s*(1.5-j)*.051
                    hand.oval((x,.013,.051),(.027,.029,.046),8,5)
                    marks.stroke([(x*.6,.05,-.077),(x,.048,.018),(x,.042,.051)],
                                [.002,.004,.001])
            else:
                hand.stroke([(.0,.024,-.148),(.0,.019,-.098),(.0,.003,-.056)],[.072,.064,.051])
                for j in range(4):
                    x=s*(1.5-j)*.051
                    hand.stroke([(x*.491,.006,-.088),(x*.798,.012,.008),(x,.004,.059)],
                                [.023,.013,.019])
                    hand.oval((x,.004,.062),.025,8,5)
                    marks.stroke([(x*.5,.032,-.089),(x,.021,.035)], [.005,.002])
                hand.stroke([(-.041*s,0,-.063),(-.107*s,.003,-.014)],[.028,.021])
            for j in range(4):
                x=s*(1.5-j)*.051
                pins.oval((x,.042 if not death else .021,.062),(.01,.006,.009),8,4)
            pins.ring((.0,.054,-.111),.115,.006,18,'Z')
            # Two repairs on the veteran's cuff, a single worn wrist key on
            # the clerk's. They move with the limb, never the view.
            if not death:
                for j in range(7):
                    a=(j-3)*.283
                    p=Vector((.137*sin(a),.052+.133*cos(a),-.197))
                    pins.stroke([p,p+Vector((.012,-.012,.018))],.004)
                if not clerk:
                    patch=Part().stroke([(-.051*s,.163,-.213),(.0,.187,-.192),(.041*s,.174,-.172)],
                                        [.013,.014,.009])
                    socket('Patch','thread',patch)
                elif s<0:
                    pins.box((0,.179,-.174),(.059,.011,.04),.54)
                    pins.oval((.0,.187,-.174),.014,8,4)
            socket('Palm',skin_mat,hand)
            socket('Signet',metal_mat,pins)
            socket('Joints','river' if death else 'socket',marks)
            for j,label in enumerate(('Little','Ring','Middle','Index','Thumb')):
                thumb = label=='Thumb'
                length = [.114,.153,.173,.158,.121][j]
                thick = [.019,.022,.023,.023,.027][j]
                dx=(1.5-j)*.011*s
                pos = Vector((-.104*s,.006,-.019)) if thumb else Vector(((1.5-j)*s*.051,-.008,.069))
                if thumb:
                    path = [(0,0,0),(-.025*s,-.014,.023),(-.044*s,-.034,.065),
                            (-.043*s,-.052,.092),(-.027*s,-.068,.119)]
                else:
                    path = [(0,0,0),(dx*.161,.003,.033),(dx*.45,.006,.486*length),
                            (dx*.87,-.009,.776*length),(dx,-.034,length)]
                finger = Part().oval(path[0],thick*1.091,9,5)
                if death:
                    for k in range(4):
                        a,b = Vector(path[k]),Vector(path[k+1])
                        finger.stroke([a,a.lerp(b,.55),b],[thick*.76,thick*.43,thick*.72],7)
                        finger.oval(b,thick*.795,7,4)
                else:
                    p = [Vector(v) for v in path]
                    finger.stroke([p[0],p[1],p[2],p[2].lerp(p[3],.16),p[3],p[3].lerp(p[4],.12),p[4]],
                                  [thick,thick*.89,thick,thick*.79,thick*.91,thick*.739,thick*.791],9)
                    finger.oval(p[4],thick*.78,9,5)
                socket('Finger',skin_mat,finger,pos,palm+'/'+label)
                cap=Part()
                for k in (2,3):
                    v=Vector(path[k])
                    cap.stroke([v+Vector((-thick*.72,.013,0)),v+Vector((0,thick+.001,0)),
                                v+Vector((thick*.72,.013,0))],[.002,.003,.002],5)
                v=Vector(path[-1])
                cap.oval(v+Vector((-.006*s if thumb else 0,.012,.009)),(.012,.005,.013),7,4)
                socket('Nail','river' if death else 'bronze',cap,pos,palm+'/'+label)


def king():
    group = '10 · 王 / hands'
    for s in (-1,1):
        palm, trim, cuff, bands = [Part() for _ in range(4)]
        for part, profile in [
            (palm,[(-.206,.146,.045),(-.143,.195,.067),(-.019,.21,.079),(.076,.184,.066),
                   (.182,.165,.053),(.233,.156,.043)]),
            (cuff,[(.185,.24,.096),(.295,.273,.11),(.343,.253,.091),(.458,.278,.112),
                   (.637,.29,.115),(.691,.269,.113),(.832,.29,.109),(1.28,.351,.163)]),
            (bands,[(.059,.199,.068),(.129,.206,.092),(.187,.222,.105),(.237,.24,.101)]),
            (trim,[(.083,.201,.086),(.098,.203,.09)]),
            (trim,[(.211,.24,.106),(.229,.243,.113)])]:
            part.solid([[(r*sin(a)*(1+.043*sin(8*a+z)),h*cos(a)+.015-min(.12,max(0.,z-.65)*.25),z)
                         for a in [tau*k/20 for k in range(20)]] for z,r,h in profile])
        for i,length in enumerate([.478,.513,.472,.391]):
            x=(i-1.5)*.093*s
            mid = Vector((x*1.12,.074-.007*i,-length*.66))
            p = [Vector((x,.018,-.132)),Vector((x,.066,-.208)),mid,
                 Vector((x*1.19,.046,-length*.88)),Vector((x*1.17,.003,-length))]
            palm.stroke(p,[.048,.044,.041,.038,.032],10)
            palm.oval(p[-1],.032,9,5)
            trim.oval(p[1]+Vector((0,.041,0)),(.027,.011,.031),9,5)
            trim.ring(mid,.041,.006,10,'Z')
            trim.stroke([(x*.49,.091,.069),(x,.085,-.096),(x,.109,-.205)],[.004,.009,.003])
            if i==2 and s==1:
                trim.ring((x*1.065,.071,-.257),.048,.013,12,'Z')
                trim.box((x*1.065,.123,-.257),(.062,.025,.048),.55)
        palm.stroke([(-.135*s,-.011,.017),(-.213*s,.021,-.08),(-.259*s,.027,-.142),
                     (-.279*s,.012,-.218),(-.251*s,-.006,-.261)],[.062,.064,.055,.047,.036],10)
        trim.oval((-.276*s,.055,-.206),(.034,.012,.035),9,6)
        for j in (-1,1):
            trim.stroke([(0,.115,.076),(j*.09,.109,.157),(0,.132,.233)],.009)
        trim.oval((0,.132,.155),(.031,.017,.034),8,5)
        for name,material,part in [('palm','braid',palm),('trim','brass',trim),
                                   ('cuff','night',cuff),('bands','oxblood',bands)]:
            part.put(group,'gauntlet_'+('left' if s<0 else 'right')+'_'+name,material,(s*.611,.156,6.57),.002)


print('North Pass · turning',flush=True)
turn_pieces()
relics()
print('North Pass · carving',flush=True)
for role in ('hero','clerk','river'):
    actor = Figure(role)
    if role=='river':
        actor.haunts()
    else:
        actor.face()
        actor.road_hat() if role=='hero' else actor.glasses()
    actor.body()
    actor.hands()
king()
bpy.data.texts.new('Godot slots.json').write(json.dumps(catalog,ensure_ascii=False,indent=1))
bpy.data.texts.new('阅读 / Read me').write(
    "Objects are in Godot local space. Their placement in the Blender gallery is for review only.\n"
    "Modify in Edit mode. Preserve game_slot properties and material keys in Godot slots.json.\n"
    "Run tools/blender_export.py from Blender and tools/v05_art.py from Python to update the game.\n"
)
scene.world=bpy.data.worlds.new('Cabinet')
scene.world.color=(.026,.017,.014)
for screen in bpy.data.screens:
    for area in screen.areas:
        if area.type=='VIEW_3D':
            space = area.spaces.active
            space.shading.type='SOLID'
            space.shading.color_type='MATERIAL'
            space.shading.show_cavity=True
            space.overlay.show_floor=False
            space.overlay.show_axis_x=False
            space.overlay.show_axis_y=False
            space.region_3d.view_location=B((0,1,3.75))
            space.region_3d.view_distance=9.5
            space.region_3d.view_rotation=Vector((0,1,-.36)).to_track_quat('-Z','Y')
bpy.context.view_layer.update()
bpy.ops.wm.save_as_mainfile(filepath=str(ROOT/'art'/'NorthPass.blend'),compress=True,check_existing=False)
export(scene)
