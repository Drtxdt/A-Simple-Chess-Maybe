"""Offline sculpture workshop. No engine plugin, Blender or third-party art required.

Model space is Y up, the seated player is on +Z. Meshes are batched by finish.
All dimensions refer to the unscaled pieces; BoardView supplies the table scale.
"""
from math import cos, sin, pi, tau


def _angles(n):
    return [tau * i / n for i in range(n)]


class Cut:
    """One solid finish, assembled from swept profiles. OBJ is shared by both sides."""

    def __init__(self):
        self.verts = {}
        self.faces = []

    def _index(self, point):
        p = tuple(round(x, 5) for x in point)
        return self.verts.setdefault(p, len(self.verts) + 1)

    def loft(self, rings):
        prev = None
        for ring in rings:
            curr = [self._index(p) for p in ring]
            if prev:
                assert len(curr) == len(prev)
                for j in range(len(curr)):
                    a, b, c, d = prev[j-1], prev[j], curr[j], curr[j-1]
                    if a != b and b != c and a != c:
                        self.faces.append((a, b, c))
                    if a != c and c != d and a != d:
                        self.faces.append((a, c, d))
            prev = curr

    def turn(self, profile, n=32, x=0, z=0, facets=0, f=0, scale_z=1):
        self.loft([[(x+r*sin(a)*(1+f*cos(facets*a)), y,
                     z+r*cos(a)*(1+f*cos(facets*a))*scale_z)
                    for a in _angles(n)] for y, r in profile])

    def bud(self, x, y, z, r, h, n=12):
        self.turn([(y-h,0), (y-h*.7,r*.72), (y,r),
                   (y+h*.7,r*.72), (y+h,0)], n, x, z)

    def sweep(self, rows, n=12):
        # rows: centre x,y,z, horizontal radii x,z
        self.loft([[(x+rx*sin(a), y, z+rz*cos(a)) for a in _angles(n)]
                   for x, y, z, rx, rz in rows])

    def plate(self, points, y, z, tilt, rings):
        # Local XY profile, clockwise as viewed from +Z. Extrusion along tilted +Z.
        self.loft([[(x*s, y+t*s*cos(tilt)+d*sin(tilt),
                     z-t*s*sin(tilt)+d*cos(tilt)) for x,t in reversed(points)] for d,s in rings])

    def cap(self, points):
        """Close a convex face explicitly; an open loft only gives its side walls."""
        indices = [self._index(p) for p in points]
        self.faces += [(indices[0],indices[i],indices[i+1]) for i in range(1,len(indices)-1)]

    def export(self, write, tag):
        path = f'assets/models/carved_{tag}.obj'
        data = ['# A Simple Chess ...Maybe | ' + tag]
        data += ['v %.5f %.5f %.5f' % p for p in self.verts]
        data += ['s off'] + ['f %d %d %d' % f for f in self.faces]
        write(path, '\n'.join(data) + '\n')
        return path

    def translated(self, offset):
        result = Cut()
        result.verts = {tuple(p[i]+offset[i] for i in range(3)): index
                        for p,index in self.verts.items()}
        result.faces = list(self.faces)
        return result


def _foot(wood, foil, r, death):
    # Undercut plinth, two different levels of relief catch the light from above.
    n = 12 if death else 36
    wood.turn([(0,0),(0,r*.9),(.012,r),(.037,r),(.051,r*.95),
               (.058,r*.87),(.073,r*.87),(.08,r*.94),(.097,r*.91),
               (.122,r*.74),(.133,r*.67),(.148,r*.66),(.155,0)], n)
    foil.turn([(.046,r*.91),(.054,r*.966),(.065,r*.947),(.072,r*.875),
               (.072,r*.83)], n)
    if death:
        foil.turn([(.08,r*.925),(.084,r*.956),(.09,r*.95),(.093,r*.915)], n)


def _steed(wood, foil, death):
    # An arched neck, projecting cheeks and tapered muzzle, seen three-quarters.
    wood.sweep([(0,.126,0,.15,.14),(-.02,.20,0,.14,.112),
                (-.046,.30,0,.118,.09),(-.043,.40,0,.094,.084),
                (-.021,.50,0,.103,.082),(.017,.56,0,.104,.08),
                (.021,.614,0,.077,.065),(.022,.63,0,0,0)], 16)
    wood.sweep([(.17,.362,0,0,0),(.164,.38,0,.049,.047),
                (.163,.431,0,.073,.066),(.122,.476,0,.088,.061),
                (.081,.534,0,.115,.077),(.041,.59,0,.102,.075),
                (.027,.619,0,.06,.06),(.02,.63,0,0,0)])
    for k in (-1,1):
        wood.sweep([(.003,.582,k*.046,.046,.029),(-.012,.647,k*.055,.03,.022),
                    (-.038,.708,k*.061,0,0)], 7)
        foil.bud(.104,.541,k*.066,.018,.014,8)
        foil.bud(.203,.421,k*.052,.014,.009,7)
    for i, (x,y) in enumerate([(-.077,.62),(-.127,.564),(-.153,.50),
                                (-.17,.428),(-.183,.352),(-.196,.267)]):
        part = foil if death or i == 0 else wood
        part.sweep([(x-(.095 if death else .053),y-.085,0,0,0),(x,y-.053,0,.056,.05),
                    (x+.041,y-.029,0,.044,.043),(x+.048,y+.024,0,0,0)], 8)
    foil.sweep([(.17,.43,0,.062,.06),(.158,.445,0,.079,.068),
                (.152,.461,0,.082,.067),(.143,.47,0,.077,.057)])
    foil.turn([(.136,.14),(.15,.164),(.164,.161),(.174,.14)], 24)


def _mitre(wood, foil, y, ink=False):
    # Two solid lobes separated by an actual oblique cut. The opening is also
    # legible from above: the plane dividing the lobes has a modest Z skew.
    for side in (-1,1):
        rings = []
        for h,r in [(0,.075),(.04,.123),(.096,.153),(.151,.146),
                    (.198,.115),(.26,.058),(.298,.023),(.31,0)]:
            ring = []
            for i in range(15):
                a = pi*i/14
                dx = side*((.023 if ink else .018)+r*sin(a)*.81)
                dz = r*cos(a)*.85
                offset = .126*(h-.14)+.512*dz if ink else .36*(h-.14)+.24*dz
                ring.append((dx+offset, y+h, dz))
            rings.append(ring if side == 1 else ring[::-1])
        wood.loft(rings)
        if not ink:
            # Narrow polished lips make the real cut legible in dark wood from above.
            for direction in (-1,1):
                foil.sweep([(side*.021+.36*(h-.14)+.24*direction*r*.85,y+h,
                             direction*r*.85,.007,.007)
                            for h,r in [(.04,.123),(.096,.153),(.151,.146),
                                        (.198,.115),(.26,.058),(.298,.023)]],6)
    foil.bud(.019 if ink else .065, y+.312, 0, .036,.037)
    foil.turn([(y-.01,.067),(y+.012,.106),(y+.021,.111),(y+.028,.087)])


def _star(wood, foil, y, death):
    # A castellated, openwork diadem rather than a cylinder with dots.
    wood.turn([(y-.03,.07),(y,.107),(y+.05,.149),(y+.085,.12),
               (y+.085,0)])
    foil.turn([(y+.022,.118),(y+.035,.148),(y+.05,.151),(y+.058,.13)])
    for i,a in enumerate(_angles(8)):
        h = (.248 if death else .198) - (.043 if i % 2 else 0)
        tip = .22 if death else .193
        wood.sweep([(r*sin(a),y+t,r*cos(a),d,d)
                    for r,t,d in [(.107,.033,.05),(.146,.105,.041),
                                  (tip-.009,h-.026,.02),(tip,h,0)]], 7)
        if death:
            # Long inward thorns preserve the star profile from directly above.
            foil.sweep([(r*sin(a),y+h+t,r*cos(a),d,d) for r,t,d in
                        [(.206,-.035,.017),(.213,.0,.025),(.18,.048,.018),
                         (.121,.089,0)]],7)
        else:
            foil.bud(tip*sin(a),y+h,tip*cos(a),.027,.035,8)
    wood.turn([(y+.055,.06),(y+.094,.09),(y+.143,.069),(y+.166,0)])
    foil.bud(0,y+.158,0,.036,.045)


def _cross(wood, foil, y, death, ink=False):
    wood.turn([(y-.025,.063),(y,.112),(y+.028,.146),(y+.048,.135),
               (y+.099,.09),(y+.11,0)])
    foil.turn([(y+.013,.12),(y+.024,.149),(y+.037,.151),(y+.044,.129)])
    wood.sweep([(0,y+.06,0,.088,.071),(0,y+.11,.021,.076,.069),
                (0,y+.145,.062,.045,.038),(0,y+.169,.048,0,0)],16)
    # Splayed ends. Tilt the heraldic cross so both cameras see its arms.
    outline = [(-.055,.15),(.055,.15),(.034,.037),(.134,.058),
               (.134,-.044),(.034,-.027),(.055,-.147),(-.055,-.147),
               (-.034,-.027),(-.134,-.044),(-.134,.058),(-.034,.037)]
    tilt = .79 if ink else .64
    if ink:
        # Leave a lip of the body around the cross for pale squares and sky.
        wood.plate(outline,y+.205,0,tilt,[(-.039,0),(-.037,1.16),(.024,1.16),
                                           (.032,1.09),(.032,0)])
        foil.plate(outline,y+.205,0,tilt,[(.032,0),(.033,1.025),(.045,1),(.046,0)])
    else:
        foil.plate(outline,y+.205,0,tilt,[(-.042,0),(-.041,.87),(-.03,1),
                                         (.029,1),(.042,.88),(.043,0)])
    wood.plate([(0,.057),(.057,0),(0,-.057),(-.057,0)],y+.205,0,tilt,
               [(.041,1),(.061,.82),(.076,0)])
    if death:
        # A broken nimbus floating behind the memorial cross.
        for k in (-1,1):
            wood.sweep([(k*.08,y,.0,.037,.03),(k*.169,y+.077,-.034,.028,.024),
                        (k*.20,y+.183,-.105,.021,.02),(k*.165,y+.297,-.16,0,0)],8)


def _classic(kind, death, ink=False):
    wood, foil = Cut(), Cut()
    r = [0,.176,.212,.202,.223,.222,.24][kind]
    _foot(wood, foil, r, death)
    if kind == 2:
        _steed(wood, foil, death)
        return wood, foil
    y = [0,.273,0,.397,.342,.50,.508][kind]
    w = [.0,.78,0,.94,1.34,1.,1.05][kind]
    if death:
        # Funeral lantern: narrow fluted heart suspended inside bowed ribs.
        wood.turn([(.125,.12),(.168,.082),((y+.16)*.5,.022),
                   (y-.045,.052),(y,.105)],12)
        for a in _angles(7):
            wood.sweep([(rad*sin(a)*w,h,rad*cos(a)*w,d,d) for h,rad,d in
                        [(.127,.117,.03),(.17,.138,.026),((y+.17)*.5,.117,.014),
                         (y-.027,.083,.021),(y,.086,.03)]],7)
        foil.bud(0,(y+.135)*.5,0,.055,.07,8)
    else:
        wood.turn([(.137,.63*r),(.161,.59*r),(.182,.5*r),
                   (.19+.10*(y-.27),.074*w),(.19+.34*(y-.20),.062*w),
                   (y-.05,.060*w),(y-.025,.076*w),(y,.097*w)],48,
                  facets=12,f=.062)
    wood.turn([(y-.047,.074*w),(y-.04,.114*w),(y-.019,.131*w),
               (y-.005,.124*w),(y+.005,.091*w),(y+.008,0)])
    foil.turn([(y-.046,.096*w),(y-.036,.127*w),(y-.025,.13*w),(y-.017,.114*w)])
    if kind == 1:
        wood.turn([(y-.01,.053),(y+.009,.078),(y+.041,.103),
                   (y+.087,.112),(y+.136,.102),(y+.176,.073),
                   (y+.195,.038),(y+.202,0)], 12 if death else 28)
        if death:
            foil.turn([(y+.117,.1),(y+.13,.111),(y+.14,.104),(y+.15,.087)],12)
    elif kind == 3:
        _mitre(wood, foil, y, ink)
    elif kind == 4:
        wood.turn([(y-.01,.121),(y+.013,.169),(y+.033,.185),
                   (y+.126,.185),(y+.137,.157),(y+.137,.105),
                   (y+.094,.103),(y+.094,0)],24)
        for a in _angles(6):
            wood.loft([[(r*sin(a+x),h,r*cos(a+x)) for x,r in
                        [(-.305*w,outer),(.305*w,outer),(.305*w,.11),(-.305*w,.11)]]
                       for h,w,outer in [(y+.11,1,.185),(y+.205,1,.187),
                                         (y+.215,.9,.175),(y+.216,.89,.11)]])
            foil.loft([[(r*sin(a+x),h,r*cos(a+x)) for x,r in
                        [(-.27,.172),(.27,.172),(.27,.117),(-.27,.117)]]
                       for h in (y+.216,y+.222)])
            foil.cap([(r*sin(a+x),y+.223,r*cos(a+x)) for x,r in
                      [(-.27,.172),(.27,.172),(.27,.117),(-.27,.117)]])
        foil.turn([(y+.086,.177),(y+.1,.191),(y+.111,.191),(y+.121,.18)])
    elif kind == 5:
        _star(wood,foil,y,death)
    elif kind == 6:
        _cross(wood,foil,y,death,ink)
    return wood,foil


def _funerary(kind):
    """A separate stone-carving grammar: wax, beast, split bell, tower, fan, crown."""
    stone, cut = Cut(), Cut()
    radius = [0, .165, .202, .205, .233, .229, .247][kind]
    _foot(stone, cut, radius, True)
    if kind == 1:
        # Short candle, uneven wax rim and an off-centre carved wick.
        stone.turn([(.115,.104),(.14,.109),(.32,.103),(.343,.095),
                    (.352,.078),(.326,.067),(.322,0)],16)
        for i,a in enumerate(_angles(5)):
            y = .302 - .012*(i%2)
            stone.sweep([(.103*sin(a),y-.07,.103*cos(a),0,0),
                         (.108*sin(a),y-.03,.108*cos(a),.018,.018),
                         (.101*sin(a),.344,.101*cos(a),.022,.022)],8)
        cut.sweep([(.014,.326,-.012,.015,.015),(.008,.383,-.004,.013,.011),
                   (-.009,.411,.007,0,0)],7)
    elif kind == 2:
        # A gaunt ferry beast: long open throat and an angular lower jaw.
        _steed(stone, cut, True)
        # The negative space is preserved; only the crest rises beyond the ears.
        for i in range(3):
            x=-.072-i*.026
            cut.sweep([(x,.59-i*.052,0,.024,.024),
                       (x-.084,.71-i*.038,0,0,0)],6)
    elif kind == 3:
        # A hollow bell split on an oblique plane, with a real negative gap.
        stone.turn([(.117,.113),(.17,.095),(.247,.061),(.309,.081),(.326,.106)],12)
        for side in (-1,1):
            rings=[]
            for y,r in [(.315,.079),(.335,.112),(.383,.122),(.451,.116),
                         (.546,.081),(.607,.048),(.651,.015)]:
                ring=[]
                for i in range(19):
                    a=pi*i/18
                    z=r*cos(a)
                    ring.append((side*(.024+r*sin(a))+.29*(y-.46)+.23*z,y,z))
                rings.append(ring if side==1 else ring[::-1])
            stone.loft(rings)
        cut.turn([(.321,.095),(.335,.131),(.352,.129),(.364,.11)],16)
        cut.bud(.043,.67,0,.026,.044,8)
    elif kind == 4:
        # Squat half-drowned tower. Four wide merlons read from either camera.
        stone.turn([(.115,.17),(.151,.162),(.342,.179),(.366,.195),
                    (.402,.195),(.403,.115),(.365,.109),(.35,0)],16)
        for a in _angles(4):
            stone.loft([[(r*sin(a+x),h,r*cos(a+x))
                         for x,r in [(-.48,outer),(.48,outer),(.48,.112),(-.48,.112)]]
                        for h,outer in [(.37,.194),(.492,.194),(.509,.178),(.509,.113)]])
            cut.loft([[(r*sin(a+x),h,r*cos(a+x)) for x,r in
                       [(-.45,.176),(.45,.176),(.45,.116),(-.45,.116)]]
                      for h in (.510,.516)])
            cut.cap([(r*sin(a+x),.517,r*cos(a+x)) for x,r in
                     [(-.45,.176),(.45,.176),(.45,.116),(-.45,.116)]])
        for h in (.208,.232):
            cut.turn([(h,.169),(h+.008,.174),(h+.018,.171)],16)
    elif kind == 5:
        # A pierced fan crown, distinctly wide and low compared with the king.
        stone.turn([(.12,.13),(.17,.101),(.32,.046),(.42,.074),(.46,.105),(.48,.096)],16)
        cut.turn([(.435,.094),(.45,.126),(.472,.129),(.483,.105)],16)
        for i in range(7):
            a=-1.1+i*(2.2/6)
            x=.248*sin(a)
            height=.66+.085*cos(a)
            stone.sweep([(0,.463,0,.031,.037),(x*.55,.558,-.01,.025,.03),
                         (x,height,-.023,.026,.025),(x*.99,height+.018,-.02,0,0)],8)
            cut.bud(x,height,-.014,.024,.025,7)
        # Two side stays add true depth without filling the fan's holes.
        for z in (-.075,.075):
            stone.sweep([(-.17,.605,z,.018,.02),(0,.723,z,.016,.018),
                         (.17,.605,z,.018,.02)],8)
    elif kind == 6:
        # Highest piece: four broken crown arms frame a narrow upright cross.
        stone.turn([(.117,.147),(.173,.112),(.40,.052),(.545,.102),
                    (.576,.14),(.602,.14),(.615,.111),(.614,.07)],16)
        for i,a in enumerate(_angles(4)):
            top=.79 if i==1 else .865
            stone.sweep([(.118*sin(a),.58,.118*cos(a),.041,.041),
                         (.171*sin(a),.707,.171*cos(a),.035,.034),
                         (.16*sin(a),top,.16*cos(a),.025,.025),
                         (.157*sin(a),top+.006,.157*cos(a),0,0)],8)
        cut.plate([(-.028,.12),(.028,.12),(.025,.027),(.074,.027),
                   (.074,-.02),(.025,-.02),(.028,-.071),(-.028,-.071),
                   (-.025,-.02),(-.074,-.02),(-.074,.027),(-.025,.027)],
                  .78,.006,.68,[(-.019,0),(-.018,1),(.018,1),(.02,0)])
        cut.turn([(.576,.134),(.59,.151),(.603,.148),(.61,.129)],16)
    return stone,cut


def _cannon():
    # This is the only imported rule. Keep its round lacquer seal and red glyph.
    wood, foil = Cut(), Cut()
    wood.turn([(0,0),(0,.194),(.018,.222),(.054,.237),(.119,.233),
               (.15,.223),(.168,.2),(.168,0)],40)
    foil.turn([(.046,.232),(.057,.238),(.079,.237),(.085,.226)],40)
    foil.turn([(.166,.206),(.177,.199),(.177,.18),(.166,.176)],40)
    return wood,foil,(.184,0,pi/2,.309)


def _ink_figure(kind):
    """Same lathed profile in both worlds, with gilding replaced by ink cuts.
    The extra contrasting marks are all relief on the physical piece, readable
    both from the chair and from directly overhead. No text or billboard.
    """
    wood, trim = _classic(kind, False, ink=True)
    if kind == 1:
        # Thin collar at the shoulder, leaving the sphere unbroken.
        trim.turn([(.303,.096),(.310,.105),(.318,.106),(.321,.099)],28)
    elif kind == 2:
        # The narrow light ridge leads from the mane to the brow.
        trim.sweep([(x,h,0,r,w) for x,h,r,w in [
            (-.194,.245,.026,.004),(-.18,.337,.025,.013),
            (-.155,.46,.026,.017),(-.124,.555,.028,.023),
            (-.068,.608,.041,.023),(-.021,.627,.033,.018),
            (.022,.632,.027,.013),(.074,.614,.018,.008),(.105,.591,0,0)]],10)
    elif kind == 3:
        # An inlaid oblique groove between the mitre lobes. The dark or light
        # contrasting side of the gap stays visible from the overhead camera.
        trim.loft([[(.126*(h-.14) + .512*z + dx, .397+h, z)
                   for dx,z in [(-.022,r),(.022,r),(.022,-r),(-.022,-r)]]
                   for h,r in [(.026,.076),(.095,.132),(.149,.124),(.20,.097),
                               (.26,.049),(.294,.018),(.31,0)]])
    elif kind == 5:
        # Follow each tapering crown point up to its pearl.
        for i,a in enumerate(_angles(8)):
            h = .698 - (.043 if i%2 else 0)
            trim.sweep([(r*sin(a),y,r*cos(a),d,d)
                        for r,y,d in [(.124,.562,.015),(.155,.599,.024),
                                      (.183,h-.022,.017),(.193,h,.008)]],8)
    return wood, trim


def _ink_materials(write):
    for finish in ['black_body', 'white_body', 'black_trim', 'white_trim', 'cinnabar']:
        write(f'assets/materials/wash_{finish}.tres',
              f'''[gd_resource type="ShaderMaterial" load_steps=2 format=3]
[ext_resource type="Shader" path="res://assets/shaders/ink_carving.gdshader" id="1"]
[resource]
shader = ExtResource("1")
shader_parameter/light_piece = {str(finish.startswith('white')).lower()}
shader_parameter/inlay = {str(finish.endswith('trim')).lower()}
shader_parameter/vermilion = {str(finish == 'cinnabar').lower()}
''')


def build_pieces(Scene,mat,v,c,cyl,ball,box,write):
    _ink_materials(write)
    for family in ('hall','ink','death'):
        prefix = '' if family == 'hall' else family+'_'
        folder = '' if not prefix else family+'/'
        for kind in range(1,8):
            glyph = None
            if kind == 7:
                body,band,glyph = _cannon()
            elif family == 'ink':
                body,band = _ink_figure(kind)
            elif family == 'death':
                body,band = _funerary(kind)
            else:
                body,band = _classic(kind, False)
            tag = 'seal_7' if kind == 7 else f'{family}_{kind}'
            parts = [(name,m.export(write,tag+'_'+name.lower()))
                     for name,m in [('Carving',body),('Inlay',band)]]
            for side in ['black','white']:
                s=Scene('Piece')
                for name,path in parts:
                    finish = prefix+(side if name=='Carving' else 'gold')
                    if family == 'ink':
                        finish = 'wash_'+side+('_body' if name=='Carving' else '_trim')
                        if kind == 7 and name == 'Inlay':
                            finish = 'wash_cinnabar'
                    props={'mesh':s.external(path,'ArrayMesh'),
                           'material_override':mat(s,finish)}
                    if kind == 2 and not glyph:
                        props['rotation']=v(0,.36 if side=='black' else pi-.36,0)
                    s.node(name,'MeshInstance3D','.',props)
                if glyph:
                    y,z,tilt,width=glyph
                    dark = side=='black'
                    color = c(1,.56,.27) if dark else c(.63,.056,.012)
                    if family == 'death':
                        color = c(.99,.895,.63) if dark else c(.098,.09,.082)
                    if family == 'ink':
                        color = c(1,.383,.197) if dark else c(.68,.104,.044)
                        width = .262
                    s.node('Glyph','Label3D','.',{
                        'text':'"炮"',
                        'font':s.external('assets/fonts/Reading.tres','FontVariation'),
                        'font_size':120,'pixel_size':round(width/120,6),
                        'position':v(0,y,z),'rotation':v(-tilt,0,0),
                        'modulate':color,'outline_size':1,'outline_modulate':color,
                        'double_sided':'false','no_depth_test':'false','cast_shadow':0,
                        'alpha_cut':0,'render_priority':1})
                s.save(f'scenes/pieces/{folder}{side}_{kind}.tscn')


def _cloak(body, cape, thread, death, crest=True):
    # Deep folds run continuously through the expanding hem. The asymmetric
    # shoulder yoke covers the hinges without preventing the offer animation.
    body.loft([[(rx*sin(a)*(1+wave*cos(13*a+.28*y)),
                 y+.024*sin(3*a),rz*cos(a)*(1+wave*cos(13*a+.28*y))-.06)
                for a in _angles(60)]
               for y,rx,rz,wave in [(-.4,.95,.52,.136),(.11,.79,.45,.125),
                (.49,.60,.38,.101),(.84,.54,.351,.061),(1.1,.57,.346,.045),
                (1.31,.619,.347,.041),(1.47,.52,.315,.027),(1.52,.02,.05,0)]])
    width=.86 if death else .77
    def fold(h,r,amplitude,twist):
        return [(r*sin(a)*(1+.043*cos(9*a)),
                 h+amplitude*(.103*sin(3*a)-.247*max(0,cos(a))**4+twist*sin(a-.2)),
                 r*.638*cos(a)*(1+.044*cos(9*a))-.021)
                for a in _angles(56)]
    cape.loft([fold(h,r,w,t) for h,r,w,t in
               [(1.052,.58,1,.12),(1.089,width*.974,.97,.112),
                (1.21,width,.91,.079),(1.386,width*.942,.72,.071),
                (1.517,.55,.31,.082),(1.557,.29,.1,0),(1.476,.18,.1,0)]])
    thread.loft([fold(h,r,w,t) for h,r,w,t in
                 [(1.105,width*.973,.96,.11),(1.11,width*.99,.96,.11),
                  (1.139,width*.997,.95,.104),(1.153,width*.98,.95,.104)]])
    # Swathed collar, interrupted bands loop to a small diamond fastening.
    cape.loft([fold(h,r,w,t) for h,r,w,t in
               [(1.389,.32,1,-.1),(1.45,.563,1.06,-.129),
                (1.55,.578,.8,-.091),(1.627,.441,.61,-.075),(1.656,.322,.42,0)]])
    for k in (-1,1):
        thread.sweep([(0,1.149,.452,.019,.019),(.17*k,1.232,.437,.014,.014),
                      (.359*k,1.325,.368,.013,.013),(.5*k,1.398,.263,.014,.014),
                      (.59*k,1.484,.161,.019,.019)],8)
    diamond = [(0,.124),(.081,0),(0,-.136),(-.081,0)]
    thread.plate(diamond,1.15,.466,.16,[(-.031,0),(-.03,1),(.018,1),(.052,0)])
    if crest:
        body.plate(diamond,1.15,.466,.16,[(.032,.58),(.068,0)])


def _traveller_head(mask, straw, cord, fabric):
    # Closed travelling veil and a tilted reed hat. No eyes float in the shadow.
    mask.sweep([(0,-.354,.093,.148,.124),(0,-.251,.11,.218,.183),
                (0,-.079,.088,.267,.251),(0,.122,.066,.274,.242),
                (0,.278,.033,.192,.18),(0,.32,0,0,0)],24)
    fabric.turn([(-.418,.21),(-.286,.339),(-.242,.336),(-.222,.301)],
                24,z=.043,scale_z=.89)
    def brim(r,h,n=56):
        return [(r*sin(a),h+.115-.035*r*cos(a)-.138*r*sin(a)+r*.013*cos(4*a),
                 r*.94*cos(a)) for a in _angles(n)]
    straw.loft([brim(r,h) for r,h in [(0,.092),(.384,.056),(.775,.001),
                  (.828,.015),(.821,.034),(.745,.078),(.568,.168),(.327,.305),
                  (.194,.376),(.118,.397),(.059,.428),(0,.438)]])
    for h,r,w in [(.012,.827,.031),(.101,.712,.012),(.296,.35,.032),(.406,.116,.018)]:
        cord.loft([brim(r-.015,h-.006),brim(r+.008,h),brim(r+.007-w*1.6,h+w),
                   brim(r-.026-w*1.6,h+w+.005)])
    # Tapering woven battens and a solitary knotted cord.
    for a in _angles(20):
        x,z=sin(a),.94*cos(a)
        cord.sweep([(r*x,h+.115-.035*r*cos(a)-.138*r*sin(a)+r*.013*cos(4*a),r*z,d,d)
                    for r,h,d in [(.811,.033,.007),(.569,.17,.007),
                                  (.321,.31,.005),(.116,.398,.004)]],6)
    cord.turn([(-.404,.007),(-.382,.012),(-.005,.012),(.112,.009)],
              n=8,x=.564,z=.333)
    cord.bud(.564,-.38,.333,.037,.058,8)
    fabric.turn([(-.604,0),(-.579,.045),(-.431,.028),(-.407,.018)],
                n=12,x=.564,z=.333,facets=6,f=.136)


def _reaper_head(shadow, shroud, bone, cold):
    # A recessed, faceless vault and a fractured halo. The inner surface is
    # intentionally pitch black even in the presence of the board's key light.
    arch=[(0,.583),(.16,.457),(.312,.258),(.373,.028),(.39,-.194),
          (.441,-.397),(.205,-.37),(0,-.503),(-.205,-.37),(-.441,-.397),
          (-.39,-.194),(-.373,.028),(-.312,.258),(-.16,.457)]
    shroud.plate(arch,0,-.017,.126,[(-.376,0),(-.29,.818),(-.098,1.12),
                                 (.191,1),(.311,.873),(.278,.77),(.19,.7)])
    shadow.plate(arch,0,-.017,.126,[(.175,.8),(.216,.86),(.218,0)])
    bone.plate(arch,0,-.017,.126,[(.294,.885),(.317,.862),(.319,.84),(.296,.825)])
    # A tethered clasp below the vault, not a luminous eye floating in the face.
    bone.sweep([(-.14,-.36,.27,.013,.013),(0,-.46,.31,.014,.014),
                (.14,-.36,.27,.013,.013)],8)
    bone.plate([(0,.065),(.032,0),(0,-.069),(-.032,0)],-.45,.319,.126,
               [(0,1),(.015,.74),(.026,0)])
    def arc(radius,depth,start,stop):
        return [(radius*sin(start+(stop-start)*i/36),radius*cos(start+(stop-start)*i/36)+.02,
                 depth) for i in range(37)]
    # Individual closed arcs with mitred ends, not a flat sprite.
    for k in (-1,1):
        for start,stop in [(.072,1.31),(1.394,2.3)]:
            for r,w,part in [(.696,.031,bone),(.637,.006,cold)]:
                part.loft([[(x+w*cos(b)*sin(a),y+w*cos(b)*cos(a),z+w*sin(b))
                            for b in _angles(8)]
                           for i,(x,y,z) in enumerate(arc(r,-.392,k*start,k*stop))
                           for a in [k*(start+(stop-start)*i/36)]][::k])
        for j in range(4):
            x=.5+.086*j
            bone.sweep([(k*x,-.563-.031*j,-.286,.015,.013),
                        (k*(x+.032),-.197,-.301,.009,.008),
                        (k*(x+.014),.321-j*.137,-.327,.011,.01)],7)
            cold.bud(k*x,-.565-.031*j,-.286,.023,.054,6)
    bone.plate([(0,.166),(.061,0),(0,-.172),(-.061,0)],.727,-.39,0,
               [(-.02,0),(-.009,1),(.031,0)])


def _arm(k, death):
    sleeve, binding, glove, ring = Cut(),Cut(),Cut(),Cut()
    def cuff(t,r):
        # From shoulder down to the wrist. A perpendicular elliptical loop.
        return [(-k*.096*t+r*cos(a)*(1+.053*cos(8*a)),
                 -.494*t+r*.78*sin(a), t*.752+r*.511*sin(a))
                for a in _angles(28)]
    sleeve.loft([cuff(t,r) for t,r in [(-.171,.01),(-.07,.188),(.141,.216),
                 (.502,.169),(.684,.155),(.815,.199),(.838,.185),
                 (.82,.098),(.713,.086),(.695,.003)]])
    for t,r in [(.613,.162),(.773,.192)]:
        binding.loft([cuff(t-.015,r-.024),cuff(t,r),cuff(t+.027,r+.009),
                      cuff(t+.052,r-.007)])
    # Gloved hand curved around the offered relic; the skeletal version is
    # narrower, with visible metacarpals and raised joints.
    if not death:
        glove.loft([[(rx*cos(a),h+ry*sin(a),z) for a in _angles(20)]
                    for z,rx,ry,h in [(-.214,.048,.043,.102),
                     (-.137,.087,.068,.041),(-.023,.115,.061,-.003),
                     (.062,.111,.046,-.011),(.104,.067,.033,-.008),
                     (.117,0,0,.011)]])
    else:
        glove.bud(0,.035,-.112,.066,.041)
    fingers=[]
    for i in range(5):
        finger = Cut()
        thumb = i == 4
        x=k*((i-1.5)*.051 if not thumb else -.104)
        d=(.241,.266,.248,.21,.145)[i]
        r=.013 if death else .025
        rows=[(x*.28,.048,-.125,r*1.5),(x,-.008,.069,r*1.09),
              (x*1.12,.002,d*.665,r),(x*1.094,.036,d*.886,r*.817),
              (x*.986,.07,d,r*.647),(x*.95,.073,d+.012,0)]
        if thumb:
            rows=[(0,.008,-.06,.035),(x,.006,-.019,r*1.4),
                  (x*1.31,.028,.035,r*1.21),(x*1.33,.075,.085,r),
                  (x*.99,.097,.124,r*.83),(x*.91,.1,.132,0)]
        finger.loft([[(u+rad*cos(a),h+rad*.89*sin(a),z) for a in _angles(9)]
                    for u,h,z,rad in rows])
        for u,h,z,rad in rows[1:4]:
            if death:
                finger.bud(u,h,z,rad*1.33,rad*1.24,8)
        if i==1:
            ring.bud(x*1.086,.009,d*.501,.027,.028)
        pivot=(x,-.008,.069) if not thumb else (-k*.104,.006,-.019)
        fingers.append((finger.translated(tuple(-q for q in pivot)),pivot))
    return sleeve,binding,glove,ring,fingers


def build_listener(s,mat,v,c,cyl,ball,box,write):
    # Keep pivots and animation paths stable across the two occupants.
    s.node('Head','Node3D','.',{'position':v(0,1.82,.014)})
    for k,arm in [(-1,'LeftArm'),(1,'RightArm')]:
        s.node(arm,'Node3D','.',{'position':v(k*.56,1.232,.118)})
        s.node('Hand','Node3D',arm,{'position':v(-k*.096,-.494,.752)})
        for i,name in enumerate(('Little','Ring','Middle','Index','Thumb')):
            x=k*((i-1.5)*.051 if i<4 else -.104)
            pivot=(x,-.008,.069) if i<4 else (-k*.104,.006,-.019)
            s.node(name,'Node3D',arm+'/Hand',{'position':v(*pivot)})

    def cloth(rgb):
        return s.resource('StandardMaterial3D',{'albedo_color':c(*rgb),'roughness':.965})
    def glow(rgb):
        return s.resource('StandardMaterial3D',{'shading_mode':0,'albedo_color':c(*rgb)})
    deep=glow((.008,.012,.016))
    cold=glow((.52,.906,.961))
    russet=mat(s,'sash')
    reed=mat(s,'reed')
    midnight=cloth((.044,.107,.132))

    for death in (False,True):
        name='Ferryman' if death else 'Mortal'
        def asset(part,mesh,finish,parent='.'):
            tag=(name+'_'+parent.replace('/','_').replace('.','body')+'_'+part).lower()
            path=mesh.export(write,tag)
            s.node(name+part,'MeshInstance3D',parent,
                   {'mesh':s.external(path,'ArrayMesh'),'material_override':finish,
                    'visible':'false' if death else 'true'})

        coat=mat(s,'death_black' if death else 'robe')
        trim=mat(s,'death_gold' if death else 'gold')
        glove=mat(s,'death_white' if death else 'glove')
        cape=midnight if death else russet
        body,yoke,edging=Cut(),Cut(),Cut()
        _cloak(body,yoke,edging,death)
        asset('Mantle',body,coat)
        asset('Stole',yoke,cape)
        asset('Clasp',edging,trim)
        void,headdress,stitch,details=Cut(),Cut(),Cut(),Cut()
        if death:
            _reaper_head(void,headdress,stitch,details)
        else:
            _traveller_head(void,headdress,stitch,details)
        asset('Veil',void,deep,'Head')
        asset('Hood' if death else 'ReedHat',headdress,coat if death else reed,'Head')
        asset('Halo' if death else 'HatCord',stitch,trim,'Head')
        asset('Lantern' if death else 'Tassel',details,cold if death else cape,'Head')
        for k,arm in [(-1,'LeftArm'),(1,'RightArm')]:
            sleeve,braid,palm,signet,fingers=_arm(k,death)
            asset('Sleeve',sleeve,coat,arm)
            asset('Cuff',braid,trim,arm)
            asset('Palm',palm,glove,arm+'/Hand')
            asset('Signet',signet,trim,arm+'/Hand')
            for i,(mesh,pivot) in enumerate(fingers):
                asset('Finger',mesh,glove,arm+'/Hand/'+('Little','Ring','Middle','Index','Thumb')[i])
            # Articulated cloth segments are authored; the actor only poses them.
            for part in ('ReachUpper','ReachForearm'):
                s.mesh(name+part,arm,'CylinderMesh',
                       {'top_radius':.165 if part=='ReachUpper' else .105,
                        'bottom_radius':.205 if part=='ReachUpper' else .163,
                        'height':1.,'radial_segments':16,'rings':6},(0,0,0),coat)
                s.nodes[-1][3]['visible']='false'
            s.mesh(name+'MovingCuff',arm+'/Hand','CylinderMesh',
                   {'top_radius':.106,'bottom_radius':.119,'height':.061,'radial_segments':20},
                   (0,.07,-.163),trim,rotation=(pi/2,0,0))
            s.nodes[-1][3]['visible']='false'
