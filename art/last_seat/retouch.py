"""Final spindle cuts on evaluated copies of North Pass, in Godot local space.

The authored .blend and all pivots remain intact. The second texture coordinate
is negative in OBJ. Godot flips V on import. Integer bands reserve a workshop
zone, the fractional part follows the cut. UV.x is the handling map.
"""
from math import atan2, cos, hypot, pi, sin


def ease(lo, hi, x):
    p = min(1., max(0., (x-lo)/(hi-lo)))
    return p*p*(3.-2.*p)


def turned(kind, x, y, z):
    if kind == 2:
        # Keep the clipped nose away from the base in an overhead projection.
        x -= .024*ease(.298, .381, y)*ease(-.103, -.19, x)
        x += .012*ease(.419, .549, y)*ease(.011, .119, x)
    elif kind == 3:
        # Lean the mitre up the oblique ridge, keeping its socket plumb.
        x += .072*ease(.443, .719, y)
        x *= 1.-.079*ease(.482, .651, y)
    elif kind == 4 and y > .438:
        # Cut separation into each of the six teeth. The footprint, the
        # level of the fractured rim and the six original pivots stay fixed.
        step = pi/3.
        angle = atan2(x,z)
        centre = round((angle-pi/6)/step)*step+pi/6
        factor = ease(.439,.475,y)
        angle += factor*((centre-angle)*.291+.124)
        radius = hypot(x,z)*(1+.042*factor)
        x, z = radius*sin(angle), radius*cos(angle)
        y += .018*ease(.468,.544,y)
    elif kind == 5:
        spread = 1.+.065*ease(.622,.758,y)
        x, z = x*spread, z*spread
        y -= .015*ease(.651,.743,y)
    elif kind == 6:
        # The projecting key on the bell must survive foreshortening.
        x *= 1.+.116*ease(.687,.751,y)
        z *= 1.+.469*ease(.687,.741,y)
    return x,y,z


def mask(role, x, y, z):
    if role == 'hero':
        # Heavy, slightly crooked jaw. Raised brim on the patched side.
        w = ease(.068, -.214, y)*ease(.427,.328,abs(x))
        x = x*(1.+.146*w)+.013*w
        z += .041*w
        b = ease(.115,.302,y)
        x *= 1.-.102*b
        y += b*(.034-.057*x)
    elif role == 'clerk':
        # Very long cheek plates under the spectacles, cap dragged sideways.
        w = ease(.019,-.312,y)
        x *= 1.-.198*w
        y -= .046*w
        x += .11*ease(.184,.477,y)
        y += x*.168*ease(.27,.451,y)
    else:
        # Elongated receiving mask. Both enamel edges follow the same cut.
        w = ease(.107,-.291,y)
        x *= 1.032-.216*w
        y -= .076*w
        z += .024*w
    return x,y,z


def overhead(kind, local):
    """A short fore-and-aft bar on the key. A diagonal brass strip on the mitre.

    Both details remain within the previous height and footprint. The strip
    slopes around the head, meeting the existing cut at the edge of the dome.
    """
    import bmesh
    bm=bmesh.new()
    bm.from_mesh(local)
    initial=len(bm.faces)
    if kind==3:
        steps=[(-.084,.586,.107),(-.062,.637,.071),(-.022,.686,.035),
               (-.009,.716,.013),(.008,.739,-.014),(.027,.679,-.044),
               (.062,.633,-.074),(.079,.592,-.099)]
        width,across,depth=.017,.014,.011
    else:
        steps=[(.007,.82,.128),(.007,.82,-.128)]
        width,across,depth=.031,0.,.019
    previous=[]
    for x,y,z in steps:
        row=[bm.verts.new((x+sx*width,-z-sx*across,y+sy*depth))
             for sx,sy in [(-1,-1),(1,-1),(1,1),(-1,1)]]
        if previous:
            for i in range(4):
                bm.faces.new([previous[i-1],previous[i],row[i],row[i-1]])
        else:
            bm.faces.new(row[::-1])
        previous=row
    bm.faces.new(previous)
    bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces)[initial:])
    bm.normal_update()
    bm.to_mesh(local)
    bm.free()


def finish(key, local):
    role, _, part = key.partition('_')
    if role in ('hall','ink') and part[:2] in [str(k)+'_' for k in range(1,7)]:
        zone = 2
        if part in ('3_inlay','6_inlay'):
            overhead(int(part[0]),local)
    elif role not in ('hero','clerk','river'):
        return []
    elif part.startswith('head_') and part not in ('head_halo','head_halostud'):
        zone = 3 if role!='river' else 7
    elif part.endswith(('_palm','_finger')):
        zone = 4 if role!='river' else 8
    elif part.endswith(('_movingcuff','_reachupper','_reachforearm')):
        zone = 5
    elif part in ('mantle','collarwrap','foldlines','drape','stole','epaulets','ribs'):
        zone = 6
    else:
        return []
    coords = []
    for v in local.vertices:
        x,y,z = v.co.x,v.co.z,-v.co.y
        if zone == 2:
            x,y,z = turned(int(part[0]),x,y,z)
            mark = max(.394*ease(.082,.03,y),ease(.23,.37,y)*ease(.86,.52,y))
            thread = y
        elif zone in (3,7):
            x,y,z = mask(role,x,y,z)
            mark = ease(.118,.293,z)*ease(.177,-.029,y)*.87
            if y>.12:
                mark = max(mark,.92*ease(.419,.672,hypot(x,z)))
            thread = y+.11*x
        elif zone in (4,8):
            mark = ease(.013,.115,z)*ease(.014,-.011,y)
            if part.endswith('_palm'):
                mark = max(mark,.91*ease(.004,.038,y)*ease(-.071,-.009,z))
            thread = z
        elif zone == 5:
            # Shrink the old broad tubes independently from the wrist pivot.
            amount = .886 if role=='clerk' else (1.086 if role=='hero' else .762)
            if part.endswith('_movingcuff'):
                amount=1.065 if role=='hero' else (.938 if role=='clerk' else .844)
            x,z = amount*x,amount*z
            mark = ease(.39,.551,abs(y)) if not part.endswith('_movingcuff') else ease(.052,-.037,y)
            thread = y
        else:
            w = ease(.688,1.248,y)
            if part!='epaulets':
                x *= 1.+w*({'hero':.104,'clerk':-.141,'river':-.201}[role])
                y += w*x*{'hero':-.098,'clerk':.081,'river':.0}[role]
            z -= .017*w*ease(.43,.191,abs(x)) if role=='hero' else .0
            mark = ease(.269,.658,abs(x))*.7
            thread = y+x*.235
        v.co = x,-z,y
        coords.append((mark,1.-zone-.21-thread*.259))
    local.update()
    return coords
