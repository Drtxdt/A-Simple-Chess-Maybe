"""Offline detail carving. All dimensions are in authored local space, +Z toward the player.

Small details sharing a finish are batched as one OBJ. The same solids are visible from
the side, from above and in moving hands. No texture atlas or network dependency.
"""
from math import sin, cos, sqrt, pi, tau
from carving import Cut, _angles


def unit(v):
    n = sqrt(sum(x*x for x in v))
    return tuple(x / n for x in v)


def cross(a, b):
    return (a[1]*b[2]-a[2]*b[1], a[2]*b[0]-a[0]*b[2], a[0]*b[1]-a[1]*b[0])


def tube(mesh, path, r, n=7):
    """A shaped pipe with graduated widths and mitred corners."""
    radius = [r]*len(path) if type(r) in [int, float] else r
    rings, side = [], None
    for i, (center, w) in enumerate(zip(path, radius)):
        before, after = path[max(i-1, 0)], path[min(i+1, len(path)-1)]
        tangent = unit(tuple(b-a for a, b in zip(before, after)))
        if side is None:
            side = (0, 0, 1) if abs(tangent[2]) < .95 else (0, 1, 0)
        up = unit(cross(tangent, side))
        side = cross(up, tangent)
        rings.append([tuple(v+w*(x*cos(a)+y*sin(a)) for v,x,y in zip(center,side,up)) for a in _angles(n)])
    mesh.loft(rings)


def hoop(mesh, x, y, z, rx, ry, w, n=32, horizontal=False, start=0, end=tau):
    path = []
    for i in range(n+1):
        a = start + i*(end-start)/n
        path.append((x+rx*cos(a),y,z+ry*sin(a)) if horizontal else (x+rx*cos(a),y+ry*sin(a),z))
    tube(mesh, path, w, 6)


def plaque(mesh, points, z, depth=.012, bevel=.03, slope=0):
    """Closed, slightly bevelled plaque in XY with face normal +Z."""
    cx, cy = (sum(a)/len(a) for a in zip(*points))
    mesh.loft([[(cx+(x-cx)*s, cy+(y-cy)*s, z+d+slope*(y-cy)*s) for x,y in points]
               for d,s in [(0,0),(0,1-bevel),(.24*depth,1),(.78*depth,1),(depth,1-bevel),(depth,0)]])


def block(mesh, center, extent, bevel=.01):
    x, y, z = center
    a, b, d = (v/2 for v in extent)
    k = min(a*.44,b*.44,d*.44,bevel)
    rings = []
    for dt, shrink in [(-d,1),(-d,k),(-d+k,0),(d-k,0),(d,k),(d,1)]:
        u,v = (0,0) if shrink == 1 else (a-shrink,b-shrink)
        c = min(u,v,k)
        ring = [(u,v-c),(u-c,v),(-u+c,v),(-u,v-c),(-u,-v+c),(-u+c,-v),(u-c,-v),(u,-v+c)]
        rings.append([(x+cx,y+cy,z+dt) for cx,cy in ring])
    mesh.loft(rings)


def keeper_head():
    """A walnut puppet head on a visible socket. One wire spectacle has a repair."""
    face, marks, hair, peaked, leather, brass, pearl = [Cut() for _ in range(7)]
    face.sweep([(0,-.341,-.015,0,0),(0,-.315,.015,.129,.139),(0,-.256,.021,.178,.147),
                (0,-.17,.005,.195,.17),(0,-.059,-.007,.239,.201),
                (0,.00,-.018,.26,.208),(0,.056,-.015,.252,.194),
                (0,.142,-.025,.256,.223),(0,.22,-.039,.246,.2),
                (0,.33,-.057,.201,.17),(0,.39,-.073,0,0)],24)
    # Long pegged nose, hand-carved smile, articulated lower lip.
    face.sweep([(0,-.107,.216,0,0),(0,-.096,.24,.052,.063),(.01,-.06,.255,.063,.079),
                (.008,-.007,.231,.047,.074),(0,.062,.197,.034,.042),(0,.135,.174,.019,.019)],10)
    tube(marks,[(-.135,-.151,.108),(-.087,-.182,.166),(-.01,-.185,.181),
                (.057,-.178,.175),(.122,-.132,.127)],[0,.009,.008,.009,0])
    tube(marks,[(-.197,-.123,.102),(-.161,-.194,.117),(-.132,-.261,.119),
                (-.099,-.31,.11)],[0,.006,.006,0])
    for side in [-1,1]:
        k=side
        face.bud(.248*k,-.005,-.013,.062,.103,12)
        leather.bud(.272*k,-.012,.021,.038,.069,12)
        brass.bud(.272*k,-.012,.042,.024,.028,8)
        hair.sweep([(k*.215,-.102,.018,.026,.035),(k*.217,-.043,.012,.045,.06),
                    (k*.206,.044,.025,.061,.101),(k*.199,.174,-.004,.068,.117),
                    (k*.17,.233,-.048,.087,.102)],14)
        tube(hair,[(k*.181,.107,.135),(k*.133,.126,.181),(k*.074,.124,.192),
                   (k*.035,.096,.204)],[0,.025,.026,.005])
        tube(leather,[(k*.195,-.026,.124),(k*.156,-.048,.159),(k*.112,-.058,.172)],[0,.009,0])
        # Vertical eyes set in a carved recess, tiny round inlaid lights.
        marks.bud(.102*k,.035,.175,.031,.041,14)
        pearl.bud(.102*k-.008,.049,.202,.012,.013,10)
        hoop(brass,.114*k,.016,.219,.095,.081,.010)
        tube(brass,[(.206*k,.013,.221),(.243*k,.014,.147),(.258*k,.062,.009)],.008)
        tube(hair,[(.006*k,-.105,.23),(.046*k,-.121,.224),(.101*k,-.121,.187),
                   (.157*k,-.097,.143),(.173*k,-.069,.147)],[.004,.032,.029,.013,0],10)
    tube(brass,[(-.025,.039,.22),(0,.056,.238),(.025,.039,.22)],.01)
    for i in range(3):
        tube(pearl,[(.14+i*.012,-.060+i*.005,.204),(.13+i*.012,-.053+i*.005,.232)],.006)
    # Cloth cap, raised brim, asymmetrical crown and visible band.
    peaked.loft([[(dx+r*sin(a),y+.098*r*sin(a)+.011*cos(6*a),z+r*.89*cos(a)) for a in _angles(36)]
                 for y,dx,z,r in [(.161,0,-.03,.215),(.185,0,-.021,.28),(.244,0,-.023,.284),
                                   (.285,-.035,-.006,.329),(.335,-.051,.009,.314),
                                   (.376,-.085,.02,.246),(.398,-.092,.018,.097),(.393,-.1,.017,0)]])
    leather.loft([[((.288+.003*cos(8*a))*sin(a),y+.027*sin(a),-.022+.25*cos(a))
                   for a in _angles(40)] for y in [.164,.228]])
    for material, offset, depth in [(leather,0,.024),(brass,.004,.004)]:
        material.loft([[(sin(a)*r,y+.028*sin(a)+.013*cos(a),-.014+rz*cos(a))
                        for a in _angles(40)] for r,y,rz in [(.269,.165+offset,.26),(.284,.17+offset,.355),
                                                              (.284,.17+offset+depth,.355),(.269,.172+offset+depth,.26)]])
    brass.bud(-.10,.397,.012,.035,.016)
    brass.bud(-.10,.216,.222,.052,.055,12)
    marks.bud(-.10,.216,.259,.025,.027,10)
    return [('Face',face,'skin'),('Features',marks,'carbon'),('Hair',hair,'hair'),
            ('Cap',peaked,'cloth'),('Band',leather,'leather'),('Rims',brass,'brass'),('Light',pearl,'ivory')]


def keeper_costume():
    leather, linen, binding, ink, buttons, lining, wood = [Cut() for _ in range(7)]
    wood.turn([(1.416,.153),(1.542,.124),(1.667,.129),(1.71,.112)],20,z=.013)
    binding.turn([(1.46,.155),(1.49,.162),(1.522,.16),(1.529,.151)],24)
    # Apron follows chest curvature. The previous open outline was inside the coat.
    rows = [(.08,.559,.513),(.47,.469,.436),(.83,.427,.389),(1.01,.38,.375),(1.19,.274,.368)]
    def at(y,rx,z,t):
        return (rx*t,y+.017*sin(3*t),z-.174*abs(t)**2+.008*cos(11*t+y))
    leather.loft([[at(y,rx,z,i/12) for i in range(-12,13)] + [(0,y,.032)] for y,rx,z in rows])
    tube(binding,[at(1.19,.274,.376,i/12) for i in range(-12,13)],.012)
    for side in [-1,1]:
        k = side
        tube(binding,[at(y,rx,z+.007,k*.93) for y,rx,z in rows],.007)
        # Worn strap loops over a raised linen collar and meets a brass stud.
        tube(leather,[(k*.208,1.105,.302),(k*.291,1.276,.28),(k*.342,1.422,.209),
                      (k*.364,1.46,.077),(k*.411,1.437,-.17)],[.043,.046,.049,.051,.048],9)
        buttons.bud(k*.207,1.152,.295,.033,.035,12)
        plaque(linen,[(0,1.323),(k*.145,1.232),(k*.30,1.384),(k*.175,1.548),(0,1.462)],.212,.046,.06,-.42)
        # Shoulder pins and distressed outer sleeve puffs.
        lining.sweep([(k*.537,1.096,.1,.105,.093),(k*.541,1.231,.076,.168,.179),
                      (k*.502,1.36,.037,.164,.168),(k*.45,1.422,.04,.068,.072)],18)
        buttons.bud(k*.572,1.269,.229,.047,.05,12)
        tube(ink,[(0,1.354,.311),(k*.072,1.385,.328),(k*.161,1.399,.313)],
             [.023,.046,.073],10)
    buttons.bud(0,1.349,.332,.044,.046)
    # Pocket, real stitching and a returned ticket peeking out.
    block(ink,(-.108,.824,.404),(.285,.157,.025),.01)
    block(linen,(-.109,.902,.401),(.174,.084,.011),.008)
    for i in range(7):
        block(binding,(-.222+i*.038,.877,.42),(.018,.009,.004),.001)
    hoop(buttons,.182,.95,.35,.058,.058,.01)
    tube(buttons,[(.192,.891,.355),(.192,.768,.365),(.163,.767,.372)],.011)
    # The engraved plate is pinned above the front pocket.
    block(buttons,(0,1.075,.378),(.341,.108,.024))
    block(ink,(0,1.075,.395),(.319,.088,.01))
    return [('Neck',wood,'skin'),('Apron',leather,'leather'),('Collar',linen,'paper'),
            ('Binding',binding,'cuff'),('Tie',ink,'carbon'),('Pins',buttons,'brass'),('Epaulets',lining,'trim')]


def masks(death):
    """Mortal lacquer mask under the brim. The ferryman wears a hollow ivory cage."""
    porcelain, gilding, liner, mantle, cord = [Cut() for _ in range(5)]
    for k in [-1,1]:
        if death:
            plaque(porcelain,[(k*.014,.143),(k*.193,.25),(k*.25,.132),(k*.227,.083),
                              (k*.115,.107),(k*.025,.046)],.26,.037,.09)
            tube(porcelain,[(k*.216,.122,.276),(k*.235,.002,.281),(k*.18,-.096,.303),
                            (k*.123,-.116,.319),(k*.083,-.209,.331),(k*.059,-.274,.327)],
                 [.02,.026,.052,.037,.019,.001],8)
            tube(porcelain,[(k*.051,.117,.286),(k*.036,.053,.315),
                            (k*.039,-.067,.345),(k*.009,-.149,.37)],[.03,.038,.027,.002],8)
            tube(gilding,[(k*.06,.341,.245),(k*.094,.304,.271),(k*.122,.222,.291)],.011)
            # The lower robe hangs from a chain of bone ribs.
            for row in range(4):
                y=1.305-row*.106
                path=[(k*.044,y-.087,.572),(k*.191,y-.044,.545),(k*.321,y,.487),
                      (k*.478,y+.096,.413),(k*.629,y+.117,.325)]
                tube(cord,path,[.009,.018,.02,.014,.001],7)
            for j in range(5):
                x = k*(.438+.068*j)
                y = 1.369+.021*j
                tube(mantle,[(x,y,.303),(x+k*.026,.827,.323),(x+k*.079,.453-.094*j,.258)],
                     [.073,.054,0],7)
                tube(cord,[(x,y,.362),(x+k*.028,.828,.377),(x+k*.08,.478-.094*j,.267)],
                     [.01,.007,.001],6)
        else:
            plaque(porcelain,[(-.005*k,.107),(.233*k,.088),(.252*k,-.011),(.204*k,-.177),
                              (.082*k,-.281),(-.004*k,-.255)],.27,.081,.11,-.18)
            tube(liner,[(k*.022,-.063,.366),(k*.096,-.033,.365),(k*.179,-.019,.362),
                        (k*.222,.011,.354)],[.005,.022,.017,0],9)
            tube(gilding,[(k*.085,-.102,.371),(k*.133,-.151,.368),(k*.183,-.094,.361)],.009)
            tube(gilding,[(k*.222,-.028,.355),(k*.215,-.116,.368),(k*.20,-.154,.369)],.008)
            tube(cord,[(k*.06,1.23,.468),(k*.164,1.299,.45),(k*.307,1.367,.415),
                       (k*.427,1.427,.366),(k*.595,1.48,.21)],.007)
            # A little fringe of gilt stitches around one raised shoulder.
            for j in range(8):
                x=.19+.045*j
                y=1.17+.024*j
                z=.471-.019*j
                tube(cord,[(x*k,y,z),(x*k,y+.035,z+.012)],.007)
    if death:
        plaque(gilding,[(0,.268),(.035,.193),(0,.125),(-.035,.19)],.301,.018)
        return [('Mask',porcelain,'death_gold','Head'),('HaloStud',gilding,'death_white','Head'),
                ('Lappets',mantle,'death_black','.'),('Ribs',cord,'death_gold','.')]
    tube(porcelain,[(0,-.124,.39),(0,-.083,.387),(0,.061,.354)],[.003,.027,.013])
    tube(liner,[(-.066,-.193,.378),(0,-.19,.384),(.064,-.165,.38)],[0,.009,0])
    # A folded mantle hangs off one side. The knot follows the head during a nod.
    mantle.loft([[(-.497+.242*cos(a)+.085*y, y+.066*cos(3*a),
                    z+.123*sin(a)+.045*cos(7*a)) for a in _angles(24)]
                  for y,z in [(.133,.08),(.52,.143),(.997,.205),(1.295,.207),(1.44,.109)]])
    tube(cord,[(-.519,.141,.210),(-.505,.467,.291),(-.46,.964,.372),(-.426,1.304,.348)],.013)
    return [('Mask',porcelain,'page','Head'),('FaceCuts',liner,'hair','Head'),
            ('Lacquer',gilding,'gold','Head'),('Drape',mantle,'sash','.'),('Stitches',cord,'gold','.')]


def raised_hands(side):
    """The seated player's layered gauntlets, rolled sleeves, knuckles and thumb."""
    s = side
    glove, gilt, sleeve, bands = [Cut() for _ in range(4)]
    for material, rows in [
        (glove,[(-.221,.007,0,0),(-.203,.004,.167,.044),(-.161,.008,.196,.055),
                (-.061,.012,.215,.077),(.045,.007,.201,.078),(.133,.012,.159,.065),(.225,.012,.147,.055)]),
        (sleeve,[(.157,0,.181,.075),(.197,0,.246,.096),(.249,0,.257,.082),
                 (.324,-.012,.243,.094),(.409,-.003,.273,.113),(.593,-.011,.262,.109),
                 (.834,-.019,.296,.102),(1.117,-.067,.343,.142),(1.587,-.166,.354,.146)]),
        (bands,[(.066,.006,.181,.069),(.122,.019,.193,.084),(.187,.012,.217,.098),(.205,0,.239,.081)]),
        (gilt,[(.077,.006,.189,.073),(.098,.012,.195,.084)]),
        (gilt,[(.185,.012,.221,.098),(.201,.012,.237,.096)])]:
        material.loft([[(rx*cos(a)*(1+.028*sin(8*a)),y+ry*sin(a),z) for a in _angles(24)]
                       for z,y,rx,ry in rows])
    for i, extent in enumerate([.481,.51,.457,.386]):
        x=s*(i-1.5)*.093
        tip=x*(1.115 if s<0 else 1.237)
        path=[(x*.87,.011,-.112),(x,.024,-.201),(x*1.09,.018,-.72*extent),
              (tip,-.016,-.915*extent),(tip,-.036,-extent)]
        tube(glove,path,[.056,.047,.044,.039,.009],10)
        for j in range(1,3):
            a,y,z=path[j]
            bands.bud(a,y+.021,z,.045,.033,10)
            tube(gilt,[(a-.034,y+.041,z),(a,y+.051,z+.002),(a+.034,y+.041,z)],
                 [.003,.007,.003])
        tube(bands,[(x*.48,.076,.094),(x*.75,.091,-.036),(x,.069,-.18)],.012)
    tube(glove,[(-s*.13,0,.048),(-s*.21,.002,-.043),(-s*.266,-.012,-.17),
                (-s*.27,-.022,-.244),(-s*.233,-.046,-.286)],[.097,.08,.058,.055,.001],10)
    hoop(gilt,0,.108,.144,.057,.037,.009,16,True)
    gilt.bud(0,.115,.145,.026,.014,8)
    return [('Palm',glove,'glove'),('Trim',gilt,'gold'),('Cuff',sleeve,'robe'),('Bands',bands,'black')]


def receipt():
    """Two carbon copies with physical perforations, corresponding waxless seals and edge foil."""
    print_, edge, foil = Cut(), Cut(), Cut()
    for i in range(4):
        z = -.081+.046*i
        for j,n in enumerate([.096,.062,.036]):
            length = n*(1-.21*((i+j*2)%3))
            block(print_,(-.197+.102*j+length*.5,.0079,z),(length,.0028,.006),.001)
    hoop(print_,.135,.009,.002,.066,.066,.006,20,True)
    hoop(foil,.135,.009,.002,.049,.049,.007,20,True)
    # A tiny pawn stamp is the shared sign, no label or rules text on the piece.
    print_.turn([(.008,.022),(.01,.022),(.01,0)],14,x=.135,z=-.016)
    block(print_,(.135,.009,.011),(.024,.002,.037),.001)
    block(print_,(.135,.009,.031),(.05,.002,.009),.001)
    for k in [-1,1]:
        block(edge,(0,.009,k*.128),(.405,.002,.004),.001)
        block(edge,(k*.219,.009,0),(.003,.002,.246),.001)
        for i in range(10):
            block(print_,(k*.234,.008,-.135+i*.03),(.015,.003,.009),.001)
    return [('Copy',print_,'carbon'),('Rules',edge,'honey'),('Foil',foil,'brass')]


def cabinetwork():
    """A drawer face with a stepped moulding, brass card pull and aged paper."""
    wood, shadow, brass, card = Cut(), Cut(), Cut(), Cut()
    block(wood,(0,0,0),(.554,.395,.30),.022)
    block(shadow,(0,0,.15),(.513,.354,.013),.011)
    block(wood,(0,0,.16),(.496,.333,.034),.012)
    block(brass,(0,.056,.179),(.232,.116,.015),.006)
    block(card,(0,.056,.187),(.196,.082,.005),.002)
    for k in [-1,1]:
        brass.bud(k*.103,-.063,.197,.026,.026,10)
    tube(brass,[(-.105,-.064,.206),(-.094,-.088,.227),(-.065,-.11,.234),
                (.065,-.11,.234),(.094,-.088,.227),(.105,-.064,.206)],.012,8)
    return [('Front',wood,'walnut'),('Inset',shadow,'smoked'),('Handle',brass,'brass'),('Card',card,'paper')]


def proscenium():
    """A real folded velvet arch in front of an openwork theatre screen."""
    curtain, cord, wood, metal, wall, warmglass, blueglass, blackglass = [Cut() for _ in range(8)]
    for k in [-1,1]:
        for index, (ymin, ymax, minx, maxx) in enumerate([(-1.9,3.38,1.75,5.68)]):
            rings = []
            for j in range(21):
                t = j/20.
                inner = minx+.54-.298*cos(t*5.5)-2.03*t**4
                row = []
                for i in range(89):
                    s = i/88
                    x = inner+(maxx-inner)*s
                    y = ymin+(ymax-ymin)*t+.132*cos(9*s)*min(1.,2*(1-t))
                    pleat = (.172*cos(s*54+2*t)+.052*sin(s*113-t*2))*(.48+.54*abs(t-.47))
                    z = -3.45+.35*cos(3*t)+pleat
                    row.append((k*x,y,z))
                rings.append(row+[(k*maxx,y,-3.8),(k*inner,y,-3.8)])
            curtain.loft(rings)
            tube(cord,[(r[0][0],r[0][1],r[0][2]+.016) for r in rings],.023)
            tube(cord,[(r[2][0],r[2][1],r[2][2]+.016) for r in rings],.009)
        for mult in [.0,.16]:
            tube(metal,[(k*(1.41+mult),-1.82,-3.235),(k*(1.41+mult),.872,-3.235),
                        (k*(1.382+mult),1.318,-3.235),(k*(1.14+mult),1.76,-3.235),
                        (k*(.746+mult),2.068,-3.235),(0,2.564+mult,-3.235)],.023 if mult else .034)
        for j in range(4):
            x = k*(.232+j*.304)
            y = .663-.111*j
            plaque(blueglass if j<3 else warmglass,
                   [(x,-1.69),(x+k*.128,-.85),(x+k*.128,y+.73),
                    (x,y+1.26),(x-k*.128,y+.73),(x-k*.128,-.85)],-3.73,.027)
            for q in [-1,1]:
                tube(wood,[(x+q*.127,-1.8,-3.637),(x+q*.127,y+.672,-3.637),
                           (x,y+1.312,-3.637)],.024)
        for i in [0,2,3]:
            x = k*(1.87+.212*i)
            h = .398+.236*cos(3*i)+.316*i
            tube(metal,[(x,3.67,-2.72),(x,h+.134,-2.72)],.006)
            warmglass.turn([(h-.07,.014),(h-.03,.041),(h+.075,.041),(h+.112,.018)],8,x=x,z=-2.72)
            metal.turn([(h-.148,0),(h-.053,.048),(h-.04,.063),(h-.034,.025)],8,x=x,z=-2.72)
            metal.turn([(h+.082,.04),(h+.108,.077),(h+.129,.047),(h+.182,.014)],8,x=x,z=-2.72)
    block(wall,(0,.3,-3.92),(12,6,.10))
    hoop(metal,0,.71,-3.408,.955,.955,.014,52)
    hoop(metal,0,.71,-3.395,.907,.907,.006,52)
    for j in range(32):
        a = tau*j/32
        r = .752 if j%4 == 0 else .846
        tube(metal,[(.927*sin(a),.71+.927*cos(a),-3.398),
                    (r*sin(a),.71+r*cos(a),-3.398)],.009)
    return [('Velvet',curtain,'velvet'),('Edging',cord,'brocade'),('Screen',wood,'wood'),
            ('Tracery',metal,'gold'),('Shadow',wall,'robe'),('Lanterns',warmglass,'amber'),
            ('TallLights',blueglass,'blueglass')]


def archive_back():
    """A fanlight, two banks of narrow drawers and brass carriage rails."""
    wood, dark, brass, glass, blue, lights, parchment = [Cut() for _ in range(7)]
    block(dark,(0,.28,-3.81),(3.4,4.3,.24))
    block(blue,(0,.334,-3.667),(2.912,2.892,.027))
    for k in [-1,1]:
        for j in range(7):
            x=k*(.197*j+.213)
            block(dark,(x,.44,-3.564),(.008,3.05,.029))
        for x in [1.532,3.566]:
            block(wood,(k*x,-.105,-2.834),(.145,3.409,.42))
            block(brass,(k*x,-.066,-2.604),(.022,3.278,.032))
        block(wood,(k*2.55,1.52,-2.94),(2.2,.118,.73))
        block(brass,(k*2.55,1.459,-2.601),(2.168,.018,.041))
        for j in range(7):
            block(wood,(k*2.55,-1.512+j*.44,-2.93),(1.884,.034,.473),.007)
        for j in range(6):
            block(wood,(k*(1.724+.343*j),1.639,-2.99),(.054,.232,.295))
            block(brass,(k*(1.724+.343*j),1.674,-2.822),(.044,.027,.046))
        block(wood,(k*2.55,1.76,-2.937),(2.21,.087,.667))
        block(brass,(k*2.55,1.796,-2.615),(2.217,.025,.065))
        block(dark,(k*2.55,1.636,-3.134),(2.142,.212,.052))
        # Sculpted pendant lamp. Only the inner glass emits.
        x,z=k*1.243,-2.41
        tube(brass,[(x,2.643,z),(x,1.621,z)],.009)
        brass.turn([(1.119,0),(1.232,.092),(1.245,.154),(1.267,.174),(1.272,0)],10,x,z)
        lights.turn([(1.258,.125),(1.322,.14),(1.511,.127),(1.552,.042)],10,x,z)
        brass.turn([(1.46,.123),(1.509,.204),(1.543,.206),(1.648,.087),(1.694,.035)],10,x,z)
        for a in _angles(6):
            tube(brass,[(x+.145*sin(a),1.258,z+.145*cos(a)),(x+.136*sin(a),1.528,z+.136*cos(a))],.008)
        for j in range(2):
            block(parchment,(k*(3.41-j*.039),1.631,-2.985),(.103,.173,.039))
    for j in range(3):
        hoop(brass,0,.579,-3.478,1.08+j*.045,1.08+j*.045,.015 if j !=1 else .008,60)
    for i in range(16):
        a = i*tau/16.
        tube(brass,[(.687*cos(a),.579+.687*sin(a),-3.474),
                    (1.133*cos(a),.579+1.133*sin(a),-3.474)],[.009,.019])
    hoop(dark,0,.579,-3.404,.699,.699,.02,44)
    hoop(brass,0,.579,-3.362,.697,.697,.007,44)
    return [('Case',wood,'walnut'),('Frame',dark,'smoked'),('Wire',brass,'brass'),
            ('Sky',blue,'glazing'),('Pendant',lights,'light'),('Labels',parchment,'paper')]


def linings():
    wood, wire, cloth = Cut(), Cut(), Cut()
    for k in [-1,1]:
        for z in [-1,1]:
            x = 1.517*k
            y = 1.402*z
            path=[(x-.203*k,.109,y),(x-.13*k,.109,y-.034*z),
                  (x-.033*k,.109,y-.034*z),(x-.033*k,.109,y-.13*z),(x,.109,y-.213*z)]
            tube(wire,path,.006)
            wire.bud(x-.079*k,.109,y-.081*z,.019,.006,10)
        block(wire,(k*1.553,.103,0),(.008,.009,2.885),.002)
        block(wood,(k*1.314,.103,0),(.399,.006,2.847),.001)
        block(cloth,(k*1.323,.109,-.137),(.401,.006,1.98),.001)
        for j in range(23):
            block(wire,(k*1.496,.114,-1.041+j*.08),(.012,.003,.022),.001)
    return [('Inset',wood,'honey'),('Stitches',wire,'brass'),('Suede',cloth,'leather')]


def chair():
    carving, silk = Cut(), Cut()
    for k in [-1,1]:
        block(carving,(k*.574,1.07,.129),(.066,2.164,.038))
        block(carving,(k*.673,1.254,.129),(.028,2.205,.038))
    plaque(silk,[(0,-.189),(.472,.129),(.472,1.536),(0,1.804),(-.472,1.536),(-.472,.129)],.128,.017)
    for radius in [.338,.374]:
        hoop(carving,0,.834,.184,radius,radius*.52,.011)
    carving.bud(0,.899,.191,.091,.049,16)
    carving.sweep([(0,.729,.189,.167,.027),(0,.754,.187,.168,.026),
                   (0,.783,.188,.091,.034),(0,.843,.187,.056,.034),
                   (0,.855,.187,.102,.02),(0,.866,.18,.063,.023)],14)
    for j in range(4):
        x=(j-1.5)*.157
        tube(carving,[(x,1.064,.167),(x,1.382+.117*cos(x*10),.167)],.009)
    return [('Intarsia',carving,'brocade'),('SeatLining',silk,'velvet')]


def study():
    """Timber alcove, lattice panes and a pair of small family portraits."""
    timber, cloth, daylight, lining, foil, blank, ink = [Cut() for _ in range(7)]
    block(lining,(0,.07,-4.174),(11,4.59,.221))
    for side in [-1,1]:
        k=side
        for x in [.578,1.768,3.13,4.44]:
            block(timber,(k*x,.217,-4.014),(.083,4.187,.126))
        for j in range(3):
            block(timber,(k*2.337,-1.523+.436*j,-4.017),(4.69,.067,.119))
        # A sideboard with a bevelled surface and alternating bound book spines.
        block(timber,(k*2.606,-.496,-3.593),(2.367,.095,.569))
        block(foil,(k*2.606,-.473,-3.297),(2.367,.014,.022))
        for i in range(7 if k > 0 else 4):
            x = k*((2.221 if k > 0 else 3.062)+.148*i)
            h = .428+.124*cos(i*2.)
            block(cloth if i%3 else ink,(x,-.437+h/2,-3.579),(.134,h,.354))
            for dz in [.041,h-.069]:
                block(foil,(x,-.437+dz,-3.395),(.124,.012,.01))
    for i, (x,y,w,h) in enumerate([(1.249,.617,.687,1.044),(2.244,.87,.646,.733)]):
        block(foil,(x,y,-3.936),(w+.129,h+.13,.074))
        block(timber,(x,y,-3.894),(w+.094,h+.092,.055))
        block(blank,(x,y,-3.844),(w,h,.053))
        ink.bud(x,y+.154,-3.797,.137,.174)
        ink.sweep([(x,y-.284,-3.79,.191,.036),(x,y-.166,-3.79,.218,.035),
                   (x,y-.093,-3.799,.173,.028),(x,y-.044,-3.801,.084,.031),(x,y+.021,-3.833,.04,.034)])
    block(daylight,(-1.922,.876,-3.862),(1.824,1.969,.085))
    for i in range(5):
        block(timber,(-2.851+i*.467,.878,-3.736),(.049,2.099,.116))
    for i in range(4):
        block(timber,(-1.922,-.109+i*.672,-3.712),(1.926,.043,.148))
    block(timber,(-1.922,-.165,-3.559),(2.067,.135,.551))
    for k in [-1,1]:
        cloth.loft([[(-1.929+k*(.799+s*.517-.212*t+.117*sin(4*t)),
                      -.386+2.523*t+.031*sin(18*s),-3.562+.047*cos(21*s)) for s in [i/34 for i in range(35)]]
                     +[(-1.929+k*1.39,-.387+2.523*t,-3.602),(-1.929+k*.936,-.387+2.523*t,-3.602)]
                    for t in [j/22 for j in range(23)]])
    return [('Panel',timber,'wood'),('Curtain',cloth,'velvet'),('Glass',daylight,'skylight'),
            ('Wall',lining,'parquet'),('Trim',foil,'gold'),('Ivory',blank,'page'),('Photo',ink,'hair')]


def shore():
    """Sculpted dry-brush shore. Ink strokes have thickness even in the overhead orbit."""
    bank, pine, ferry = Cut(), Cut(), Cut()
    for i in range(12):
        x=-3.31+.117*i
        y=-1.317
        z=-2.317+.135*cos(i*5)
        r=.203+.096*sin(1.73*i)
        h=.085+.318*(1-abs(i-5.5)/6)*(.74+.26*sin(i*2.34))
        bank.sweep([(x,y-.067,z,r,r*.766),(x-.044,y+.47*h,z,r*.96,r*.793),
                    (x-.127,y+h,z,r*.55,r*.612),(x-.117,y+h+.023,z,0,0)],8)
    for j,(x0,z0,h) in enumerate([(-2.911,-2.356,1.612),(-2.479,-2.258,1.114),(-2.157,-2.38,.652)]):
        def trunk(t):
            return x0+h*(.054*sin(t*6.17)+.19*t),h*t-1.176,z0+.084*sin(4*t)
        tube(pine,[trunk(i/8) for i in range(9)],[h*(.024-.0025*i) for i in range(9)])
        for i in range(8):
            t=.33+i*.084
            x,y,z=trunk(t)
            k=1 if (i+j)%2==0 else -1
            dx=k*h*(.294-.162*t+.061*sin(7.13*i))
            tube(pine,[(x,y,z),(x+.283*dx,y+.113*h,z+.044),(x+.71*dx,y+.108*h,z+.067),
                       (x+dx,y+.143*h,z+.041)],[h*.012,h*.009,h*.006,0])
            for v in range(5):
                a=.462+.177*v
                px,py=x+a*dx,y+h*(.144+.013*sin(v*3+j))
                r=h*(.068+.047*sin(pi*v/4))
                pine.sweep([(px-.021,py-.018,z,.012,.018),(px,py,z+.028,r,.49*r),
                            (px+.015,py+.334*r,z+.042,.592*r,.222*r),
                            (px+.018,py+.449*r,z+.045,0,0)],9)
    # Tied tender. Its mast and one sloping yard break the horizon opposite the pines.
    x,y,z=2.394,-1.316,-2.811
    for j in range(4):
        tube(ferry,[(x-.424,y+.119,z),(x-.255,y+.012*j,z),
                    (x+.22,y+.011*j,z),(x+.368,y+.063,z)],[.004,.011,.008,.001])
    tube(ferry,[(x+.122,y,z),(x+.124,y+.442,z),(x+.125,y+.821,z)],[.016,.009,0])
    tube(ferry,[(x-.215,y+.463,z),(x+.239,y+.651,z)],[.008,.004])
    for j in range(7):
        ys=y+.112+.067*j
        xs=x-.177+.016*j
        tube(ferry,[(xs,ys,z),(xs+.114,ys+.04,z+.07),(x+.129,ys+.089,z)],
             [.003,.034,.013],6)
    for j in range(6):
        px=x+.159*cos(j*2.05)
        tube(ferry,[(px-.241,y+.002,z+.054+j*.049),(px+.03,y+.005,z+.053+j*.049),
                    (px+.176,y+.003,z+.054+j*.049)],[.001,.005,.001])
    return [('Rocks',bank,1.27),('Pine',pine,-.8),('Tender',ferry,-.8)]
