"""Wardrobe. Authored in local stage units. Source poses are display stands.
Use the isolated study switch to audition alternatives without replacing
the selected source archive.
"""
from carve import *
palette(dict(bisque='ebd4a2',walrus='d0b776',umberbone='745036'),.47,0,8)
palette(dict(rag='E8CB94',sheaf='BE9354',rind='857055',flimsy='ffe7b0'),.86,0,9)
palette(dict(honey='ba7040',maple2='CE7A45',burnish='a34d32',inknut='351B1F',
             musk='7D3325',fig='913B2F',lipWood='c76b50',cedar='A34C2C',wax='e99d62',
             auburn='4d2720',boneWhite='f5d6a4',pitch='171318',malt='7b3928',cocoa='663026',
             hazel='713925',tired='8c4633',blackTea='3f1f1e',cracker='e7b47d'),.565,0,1)
palette(dict(calico='e3c495',twill='658889',tabasco='a63628',vermilion='b64634',
             oat='D6AF73',khaki='A47950',smock='215757',smockDark='113739',piping='81b69e',
             liquorice='361520',terry='FBDEA4',slipstitch='f5ce87',straw='b28048',
             fawn='c69263',wool='354651',moth='835343',selvedge='f7dcb3'),.826,0,4)
palette(dict(oxidized='80644b',mellow='c68f50',coin='d3a360',nickel='93a799'),.426,.72,2)
palette(dict(ocean='348082',pupil='1a1516',chestnut='673525'),.191,.042,3)
palette(dict(cakeDust='f1d293'),.873,.0,6)

def bench():
    for j,key in enumerate(['honey','rag','smock','bisque','coin','ocean']):
        part('Gauge'+str(j),((j-2.5)*.363,0,0),'Coupons')
        # Same turned blank, flat section, edge bevel, re-entrant neck and round head.
        profile(key,(0,0,0),[(.145,.01),(.159,.023),(.159,.046),(.151,.064),
            (.126,.082),(.104,.212),(.084,.239),(.099,.247),(.111,.257),(.107,.272),
            (.073,.281),(.07,.294),(.031,.345)],46)
        orb(key,(0,.379,0),.119,.117,.117,n=50,l=29)
        for i in range(2):
            ring(key,(0,.029+.016*i,0),.16,.004,n=46)
        block(key,(0,.182,.121),(.112,.123,.049),.007)

def build(study=''):
    if study=='bench':
        bench()
        return
    build_cast(study)


# Shoulder, eye pivot and weight distribution are shared with the casting study.
# A head is not a sphere scaled to different dimensions. Each blank has its
# own chin relief, temple, brow plane, crown and front/back eccentricity.
SPEC={
    'Cook': ((-.049,1.592,.209),(.605,1.023,.102),.68,.43),
    'Binder': ((.031,1.629,.109),(.382,1.129,.071),.403,.282),
    'Caller': ((.0,1.59,.047),(.635,1.149,.012),.515,.294)
}
def section(name,slot,at):
    part(name+slot,V(at)+V((0,0,-1.69)),name)

def cloth_body(key,version):
    anchor,shoulder,w,d=SPEC[key]
    if version=='A': w*=.845 if key=='Cook' else 1.246
    if version=='C': w*=1.252 if key=='Cook' else .76
    thick='B'==version
    if key=='Cook':
        # Broad at the blades, chest weighted towards the table.
        curve=[(.78*w,-.134,.68*d),(.894*w,.328,.83*d),(.96*w,.574,.922*d,.018,.021),
               (w,.851,d,-.021,.047),(1.013*w,1.009,.96*d,-.023,.074),
               (.929*w,1.115,.89*d,-.059,.096),(.754*w,1.186,.763*d,-.07,.121),
               (.45*w,1.257,.644*d,-.058,.164),(.166,1.312,.157,-.049,.209)]
    elif key=='Binder':
        curve=[(.75*w,-.117,.691*d),(.704*w,.438,.726*d,-.046,.025),
            (.795*w,.817,.863*d,-.033,.066),(.949*w,1.004,.818*d,.013,.061),
            (w,1.136,.873*d,.024,.049),(.907*w,1.191,.781*d,.028,.059),
            (.162,1.278,.154,.029,.074),(.098,1.355,.094,.032,.082)]
    else:
        curve=[(.887*w,-.291,d),(.683*w,.471,d,.003,-.051),
               (.71*w,.802,.824*d),(.72*w,1.097,.79*d),(.86*w,1.217,.78*d),(.14,1.357,.154)]
    def drape(q,a,j):
        q.x*=1+.054*cos(9*a+.379*j)*(.216+abs(j-4)*.126)
        q.z*=1+.034*cos(13*a+j*.289)
        if key=='Binder': q.y-=q.x*.169
        if version=='C': q.x+=.22*(q.y-.334)
        return q
    profile(dict(Cook='smock',Binder='wool',Caller='midnight')[key],(0,0,0),curve,56,drift=drape)
    x,y,z=anchor
    if key!='Caller':
        rod('burnish',(x,1.215,z-.039),(x,1.487,z),.187 if key=='Cook' else .113)
    else:
        ring('oxidized',(x,1.291,z),.183,.028)

def head_blank(key,version,origin):
    # The pearwood surfaces are carved on the front as well as the outline.
    if key=='Cook':
        rows=[(.071,-.359,.084,.017,.145),(.192,-.34,.176,.025,.124),(.267,-.314,.249,.035,.089),
             (.354,-.272,.295,.021,.052),(.416,-.196,.331,.009,.035),(.438,-.117,.359,.005,.016),
             (.418,-.058,.363,.0,.009),(.381,.016,.349,-.013,.008),(.363,.061,.345,-.011,.007),
             (.372,.129,.336,-.013,.0),(.364,.194,.331,-.01,.0),(.348,.267,.311),(.261,.344,.231),(.04,.394,.068)]
    elif key=='Binder':
        rows=[(.041,-.38,.056,-.042,.129),(.098,-.343,.117,-.033,.126),(.158,-.296,.169,-.023,.102),
              (.191,-.222,.2,-.017,.082),(.24,-.139,.236,-.013,.061),(.289,-.051,.251,.0,.035),
              (.295,-.008,.248,.001,.021),(.281,.045,.234,.007,.018),(.281,.091,.257,.018,.013),
              (.27,.139,.27,.034,.009),(.263,.219,.278,.03,.0),(.251,.283,.221,.01,-.014),
              (.204,.327,.191),(.064,.383,.109)]
    else:
        rows=[(.026,-.454,.097,.0,.096),(.134,-.296,.181,.007,.06),(.233,-.181,.224,.0,.021),
              (.352,.036,.311),(.324,.21,.294),(.23,.343,.265),(.138,.412,.231),(.047,.492,.117)]
    def plane(q,a,j):
        f=max(0,sin(a))**.57
        if version=='A':
            if key=='Cook':
                q.y*=1.097
                q.x*=.861-.27*max(0,-q.y)
            elif key=='Binder':
                q.x*=1.171
                q.y*=.89
            else:
                q.x*=.726
                q.y*=1.018
        if version=='C':
            q.x=(q.x-.327*q.y)*1.247
            q.y*=.761
        if key!='Caller':
            q.z+=.074*f*(1.-sin(a))
            q.z+=f*(.018*exp(-((q.y+.104)/.058)**2)-.018*exp(-((q.y-.032)/.037)**2))
            q.y+=q.x*(.029 if key=='Cook' else -.091)
        q.x+=.003*cos(8*a+.67*j)
        return q
    profile({'Cook':'maple2','Binder':'cracker','Caller':'midnight'}[key],origin,rows,
            36 if key!='Caller' else 17,drift=plane,phase=.037,smooth=key!='Caller')

def hair_block(key,Vn,O,simple=False):
    def p(x,y,z): return V(O)+V((x,y,z))
    if key=='Cook':
        w=.434 if Vn=='B' else .365
        if Vn=='C': w=.551
        orb('inknut',p(-.01,.117,-.164),w,.329,.317,n=32)
        for s in [-1,1]:
            orb('burnish',p(s*(w-.012),-.08,.009),.071,.103,.063,turn(z=.23*s))
            if Vn=='C':
                orb('tabasco',p(s*.418,.229,.0),.214,.136,.163)
        if Vn=='A':
            # Upright, more formal kerchief and a tied peak.
            profile('smock',p(-.021,.153,-.048),[(.386,.0,.411),(.417,.117,.432),(.316,.229,.337),(.244,.279,.22),(.013,.384,.067)],40,turn(z=.02),whirl=.018)
            return
        # Low horizontal wrap pulled into two asymmetrical trailing petals.
        profile('tabasco',p(-.036,.13,-.047),[(w-.016,.013,.355),(w+.011,.073,.393),
            (w+.006,.186,.387),(w-.041,.233,.338),(.312,.27,.293),(.2,.31,.218),(.027,.322,.034)],48,turn(.112,.03,.088),whirl=.023)
        orb('inknut',p(-.173,.316,-.291),.256,.17,.196,turn(z=-.344))
        for s in [-1,1]:
            orb('vermilion',p(.371+s*.045,.308+s*.033,.121),.163,.068,.064,turn(z=.65+s*.814),n=22)
        orb('tabasco',p(.319,.25,.181),.077,.068,.071)
        rod('oxidized',p(-.546,.333,-.04),p(-.219,.178,.053),.017)
        orb('jade',p(-.553,.334,-.04),.041,.029,.027)
    if key=='Binder':
        orb('pitch',p(.013,.111,-.137),.312 if Vn!='A' else .364,.331,.293)
        for s in [-1,1]:
            orb('honey',p(s*(.311 if Vn=='B' else .352),-.042,.042),.06,.11,.037,turn(z=-.35*s))
        if Vn=='B':
            profile('inknut',p(.054,.208,-.031),[(.301,-.081,.288),(.312,.034,.338),
                    (.348,.112,.299),(.247,.213,.219,-.111,.0),(.104,.25,.194,-.192,.053),
                    (.029,.214,.168,-.304,.046)],27,turn(.16,.04,-.131),whirl=.026)
            orb('inknut',p(-.227,.261,.139),.136,.172,.133,turn(z=-.726))
            rod('copper',p(.234,.011,.128),p(.371,.404,.021),.018)
        if Vn=='A':
            for s in [-1,1]:
                for j in range(3):
                    orb('blackTea',p(s*(.254-.074*j),.214+.084*j,.124),.129,.14,.122)
        if Vn=='C': block('ink',p(.051,.331,-.056),(.611,.329,.512),.074,turn(z=.39))
    if key=='Caller':
        r=.527 if Vn=='B' else .355
        if Vn!='C': ring('oxidized',p(0,.025,-.323),r,.026,turn(pi/2),n=54)
        if Vn=='A':
            for s in [-1,1]:
                rod('bisque',p(s*.236,.195,.004),p(s*.536,.479,-.218),.069,.004)
        elif Vn=='C':
            profile('midnight',p(.043,.392,-.056),[(.686,-.188,.459),(.38,.058,.356),(.183,.103,.153),(.01,.189,.048)],14,smooth=False)

def cuts():
    for k in SPEC:
        for v in 'ABC':
            part('Draft'+k+v,(('ABC'.index(v)-1)*2.48,0,list(SPEC).index(k)*-2.36),'Mass studies')
            cloth_body(k,v)
            anchor,shoulder,w,d=SPEC[k]
            head_blank(k,v,anchor)
            hair_block(k,v,anchor,True)
            for s in [-1,1]:
                p=V((s*shoulder[0],shoulder[1],shoulder[2]))
                if v=='C': p.x+=.16
                e=V((s*({'A':.728,'B':.997,'C':.575}[v]),.617+.134*s,.227))
                wrist=V((s*(.667 if k!='Binder' else .419),.235,.718))
                if v=='A': wrist.y+=.217
                if v=='C': wrist.y+=.369*(1+s)
                if k=='Caller': e.y+=.147
                r={'Cook':.212,'Binder':.114,'Caller':.176}[k]
                rod('wool',p,e,r,r*.873)
                orb('wool',p,r*.994)
                rod('smock',e,wrist,.912*r,.643*r)
                orb('honey',wrist,.112,.079,.191)
                orb('wool',e,.925*r)

def build_cast(study):
    if study=='cuts':
        cuts()
        return
    cast_members(study)

def sleeves(key,version):
    anchor,shoulder,_,_=SPEC[key]
    cook=key=='Cook'
    ghost=key=='Caller'
    scale={'Cook':1.17,'Binder':.786,'Caller':.953}[key]
    if version=='A': scale*=.901 if cook else 1.115
    coat={'Cook':'smock','Binder':'wool','Caller':'woolen'}[key]
    trim={'Cook':'piping','Binder':'tabasco','Caller':'oxidized'}[key]
    base={'Cook':'burnish','Binder':'honey','Caller':'bisque'}[key]
    palm={'Cook':'maple2','Binder':'cracker','Caller':'bisque'}[key]
    for seg in ('Upper','Fore'):
        up=seg=='Upper'
        section(key,seg,shoulder if up else (.819,.627,.271))
        if up:
            curve=[(.064,-.126),(.144,-.075),(.179,-.023),(.19,.027),(.182,.153),(.17,.217),(.163,.246),
                   (.174,.287),(.151,.328),(.151,.372),(.179,.402),(.17,.428),(.142,.452),(.126,.541),(.11,.561)]
        else:
            curve=[(.087,-.078),(.134,-.023),(.146,.037),(.149,.117),(.129,.192),(.121,.244),
                  (.136,.267),(.143,.288),(.123,.313),(.123,.381),(.067,.414),(.053,.43)]
        if ghost and up:
            curve=[(.08,.087),(.102,.103),(.113,.159),(.143,.315),(.161,.376),(.117,.513),(.086,.551)]
        if ghost and not up:
            curve=[(.073,-.031),(.124,.072),(.136,.237),(.188,.337),(.197,.378),(.183,.396),(.111,.354),(.084,.309)]
        def seam(q,a,j):
            q.y+=.019*sin(a*2.4+.37*j)*min(1,max(0,1-abs(j-5)/5))
            q.x+=.017*sin(1.5*a+.37*j)
            return q
        profile(coat,(0,0,0),[(r*scale,y) for r,y in curve],32,whirl=.041,drift=seam)
        if up:
            for h,r in ((.334,.153),(.345,.153)):
                ring(trim,(0,h,0),scale*r,.0048,n=32)
            if not ghost:
                for j in range(8):
                    a=2.126+.153*j
                    r=.173*scale
                    rod(trim,(r*cos(a),.131,r*sin(a)),(r*cos(a+.042),.147,r*sin(a+.042)),.004,n=7)
        else:
            if ghost:
                for y,r in ((.309,.179),(.368,.188),(.39,.187)): ring(trim,(0,y,0),scale*r,.006)
                ring('bisque',(0,.433,0),.088,.009)
                continue
            profile('calico' if cook else 'rag',(0,0,0),
                    [(r*scale,y) for r,y in ((.13,.318),(.142,.328),(.145,.36),(.131,.39),
                    (.153,.412),(.148,.437),(.112,.443),(.066,.446))],37,whirl=.033)
            for h,r in ((.349,.146),(.398,.142),(.421,.151)):
                ring(trim,(0,h,0),scale*r,.0049,n=38)
            for j in range(17):
                t=.321+j*.359
                a=t+.062
                r=.148*scale
                wire('terry',[(r*cos(t),.351,r*sin(t)),(r*cos(a),.372,r*sin(a))],.0038)
            if cook:
                for i in range(45):
                    a=.04+2.68*(i/45)+.23*cos(3.91*i)
                    r=scale*(.155 if i%3 else .144)
                    y=.343 if i%3==0 else .412+.016*sin(i*.652)
                    orb('cakeDust',(r*cos(a),y,r*sin(a)),.0044+.0055*(i%4==0),.005,.012,n=7,l=4)
    section(key,'Joint',(.811,.656,.219))
    orb(base,(0,0,0),.097*scale,.104*scale,.097*scale,n=20,l=9)
    ring('oxidized',(0,0,0),.102*scale,.006,turn(pi/2),n=28)
    section(key,'Palm',(.664,.214,.588))
    span,knuckle,length={'Cook':(.055,.151,.075),'Binder':(.042,.134,.09),'Caller':(.043,.14,.087)}[key]
    w=span*2.08
    orb(base,(0,.0,-.018),w*.79,w*.68,w*.813,n=20,l=11)
    ring('oxidized',(0,.0,.003),w*.736,.007,turn(pi/2),.85,n=26)
    profile(palm,(0,0,0),[(w*r,z,w*d) for z,r,d in
          ((-.024,.438,.293),(.017,.69,.465),(.043,.901,.51),(.091,1.,.549),(.117,.977,.492),(knuckle,.868,.334))],
          24,turn(pi/2))
    for j in range(4):
        x=(j-1.5)*span
        orb(base,(x,.002,knuckle),span*.516,span*.584,span*.51,n=16,l=8)

        # Pale rubbed ridges where the hand bends.
        wire('bisque' if ghost else 'wax',[(x*.686,.049*scale,.052),(x*.902,.051*scale,.091),(x,.031*scale,.14)],.0029)
        if cook:
            for i in range(4):
                orb('cakeDust',(x+.014*sin(2.02*i+j),.03,.137+.006*i),.005,.003,.005,n=7,l=4)
    section(key,'Phalanx',(.667,.212,.588+knuckle))
    profile(palm,(0,0,0),[(r*span,h*length,d*span) for r,h,d in
            ((.383,-.08,.39),(.488,.13,.47),(.436,.43,.457),(.478,.67,.472),(.403,.911,.443))],
            17,turn(pi/2))
    for i in range(2):
        ring(base,(0,.0,length*(.761+.094*i)),span*.453,.00195,turn(pi/2),.984,n=17)
    orb(base,(0,.0,length),span*.431,span*.482,span*.468,n=14,l=8)
    for loc in ['Tip','InkTip'] if key=='Binder' else ['Tip']:
        section(key,loc,(.667+(.084 if loc=='InkTip' else .0),.212,.588+knuckle+length))
        profile(palm,(0,0,0),[(r*span,h*length,d*span) for r,h,d in
            ((.342,.0,.389),(.435,.139,.449),(.466,.411,.46),(.448,.625,.433),(.347,.793,.359),(.068,.867,.083))],
            17,turn(pi/2))
        orb('boneWhite' if not ghost else 'bisque',(0,.406*span,.544*length),.343*span,.093*span,.177*length,
            turn(.14),14,9)
        wire(base,[(-span*.326,.357*span,.489*length),(0,.454*span,.343*length),(span*.326,.357*span,.482*length)],.00168)

def hem(key,version):
    # A cut panel lofted over a bent torso with three weighted pleats.
    def pin(u,t):
        w=(.581-.268*t)*(.883 if version=='A' else 1.)
        x=u*w-.047*t
        y=.04+1.01*t+.031*u-.016*cos(3.34*u)
        fold=(.012+.021*(1.-t))*cos(12*u+1.12*t)+.006*cos(21*u-2.35*t)
        z= .419+.139*t-.108*u*u+fold
        return V((x,y,z))
    def line(t): return [pin(j/25,t) for j in range(-25,26)]
    grid('calico',[line(j/20) for j in range(21)],False,True)
    for sign in (-1,1):
        wire('khaki',[pin(sign,i/24) for i in range(25)],.0085)
        left=pin(sign*.89,1)
        wire('oat',[left,left+V((-.024*sign,.074,-.04)),(-.06+.292*sign,1.223,.366),(-.046+.207*sign,1.238,.144)],.041)
        disc('mellow',left+V((0,.005,.039)),.036,.017,n=18)
        disc('oxidized',left+V((0,.005,.049)),.012,.011,n=12)
    for j in [.099,.119,.858,.945,.972]:
        wire('tabasco' if j>.9 else 'khaki',line(j),.008 if j!=.119 else .004)
    for i in range(22):
        x=-.863+.081*i
        wire('terry',[pin(x,.899),pin(x+.042,.897)],.0042)
    # Embroidered wheat, coarse stem and alternating ears.
    wire('straw',[pin(-.33+i*.023,.443+.018*i)+V((0,0,.023)) for i in range(20)],.0076)
    for j in range(6):
        s=1 if j%2 else -1
        p=pin(-.221+.051*j,.553+.045*j)+V((s*.028,0,.035))
        orb('tabasco' if j==3 else 'straw',p,.018,.041,.008,turn(z=-s*.726),n=12,l=5)

def features(key,version):
    O=SPEC[key][0]
    section(key,'Head',O)
    head_blank(key,version,(0,0,0))
    hair_block(key,version,(0,0,0))
    if key=='Caller':
        mask(version)
        return
    cook=key=='Cook'
    if cook:
        width=.433 if version=='B' else .354
        # Tied cloth, rows of stitches and an uneven black frizz.
        ring('terry',(-.035,.211,-.042),width+.023,.011,turn(.112,.03,.088),.411/(width+.023))
        for i in range(12):
            a=.274+i*.226
            r=width+.021
            x=r*cos(a)-.035
            z=.407*sin(a)-.046
            wire('slipstitch',[(x,.266+.086*x-.107*z,z),(x-.016,.29+.086*x-.107*z,z)],.006)
        for s in (-1,1):
            x=width*s
            orb('inknut',(x*.812,.071,.146),.068,.169,.072,turn(z=.317*s),n=18,l=9)
            for j in range(4):
                wire('tarnish',[(x*.867+j*.004*s,.148,.212),(x*.806+j*.008*s,.072,.209),(x*.874+j*.004*s,.015,.176)],.004)
            disc('mellow',(x,-.087,.073),.026)
            ring('mellow',(x,-.161,.086),.042,.009,turn(pi/2),1.38,n=26)
            orb('jade',(x,-.209,.084),.024,.031,.029)
            cheek=V((s*(.254 if version=='B' else .21),-.114,.311))
            orb('lipWood',cheek,.092,.049,.019,turn(.022,.582*s,.2*s),n=20,l=9)
            for i in range(3):
                orb('musk',cheek+V((s*.02*(i-1),-.008+.013*(i%2),.023-.011*(i-1))),.006,n=9,l=4)
            wire('tired',[(s*.202,-.052,.356),(s*.244,-.044,.336),(s*.293,-.027,.274)],.0036)
            wire('tired',[(s*.192,-.066,.366),(s*.227,-.067,.354),(s*.269,-.062,.308)],.0035)
            wire('tired',[(s*.102,-.129,.39),(s*.138,-.161,.365),(s*.177,-.18,.34)],.0047)
        orb('wax',(-.008,-.061,.366),.071,.099,.084,turn(z=.052),n=21,l=11)
        orb('lipWood',(-.008,-.107,.402),.094,.06,.068,n=24)
        for s in (-1,1): orb('musk',(s*.043,-.138,.446),.019,.009,.015,n=14,l=7)
        orb('burnish',(.303,-.181,.279),.019,.016,.013,n=10,l=6)
        wire('tired',[(-.073,-.289,.313),(.022,-.293,.308),(.093,-.285,.297)],.0038)
    else:
        features_binder(version)
    eyes(key,version)


def eyes(key,version):
    cook=key=='Cook'
    O=SPEC[key][0]
    for s in (-1,1):
        x=(.151 if cook else .118)*s
        y=.006 if cook else .019-.014*s
        z=.361 if cook else .266
        if version=='A' and cook: x*=.876
        c=V((x,y,z))
        orient=turn(-.014,.396*s,.076*s if cook else -.118)
        def local(u,h,w): return c+orient@V((u,h,w))
        section(key,'BrowL' if s<0 else 'BrowR',O)
        path=[local(s*u,h,.012) for u,h in [(-.072,.101),(-.037,.113),(.024,.108),(.081,.09),(.116,.057)]]
        if not cook:
            path=[local(s*u,h,.015) for u,h in [(-.081,.081),(-.037,.078),(.029,.104),(.076,.117),(.113,.104)]]
        wire('inknut',path,[.009,.023,.021,.016,.005],10)
        for half in [False,True]:
            section(key,'Half' if half else 'Glance',O)
            rx=.099 if cook else .084
            center=.003 if not half else -.008
            # Painted almond behind a cut ebony lid. No luminous eye dots.
            def edge(t):
                return .042*(1-t*t) if not half else .013*(1-t*t)
            def point(u,v):
                curve=1.-u*u
                return local(rx*u,center+v*edge(u),.012+.013*curve*(1.-v*v))
            grid('boneWhite',[[point(j/10,k/5) for j in range(-10,11)] for k in range(-5,6)],False)
            wire('inknut',[point(j/10,1.) for j in range(-10,11)],[.004+.011*(1.-(j/10)**2) for j in range(-10,11)],9)
            wire('musk',[point(j/10,-1.) for j in range(-10,11)],.0043)
            if half:
                orb('pitch',local(-s*.018,-.009,.022),.026,.011,.006,orient,16,7)
            else:
                orb('chestnut',local(-s*.016,-.004,.023),.035,.04,.009,orient,18,8)
                orb('pitch',local(-s*.017,-.005,.029),.021,.03,.006,orient,16,8)
                orb('terry',local(-s*.017-.006,.014,.035),.005,n=8,l=4)
    for shy in [False,True]:
        section(key,'Hush' if shy else 'Smile',O)
        pos=V((.0,-.183,.382) if cook else (-.009,-.196,.306))
        span=.138 if cook else .078
        def arc_p(t):
            return pos+V((span*t,((.039*t*t-.021 if not shy else .006-.017*t*t) if cook else (.016*t*t-.011 if not shy else .003-.012*t*t))+.013*t,-.029*t*t))
        wire('musk' if shy else 'inknut',[arc_p(j/10) for j in range(-10,11)],[.006+.008*(1.-(j*.1)**2) for j in range(-10,11)],10)
        wire('lipWood',[arc_p(j/10)+V((0,-.017,-.004)) for j in range(-7,8)],.009)
        for s in [-1,1]:
            orb('musk',arc_p(.984*s),.011,.013,.008,n=10,l=5)

def puppet(name,version):
    section(name,'Coat',(0,0,0))
    cloth_body(name,version)
    if name=='Cook': hem(name,version)
    else: layers(name,version)
    features(name,version)
    sleeves(name,version)

def cast_members(study):
    import kitchen
    kitchen.bamboo(split=True)
    puppet('Cook','A' if study=='cook-A' else 'B')
    puppet('Binder','A' if study=='costumes-A' else 'B')
    puppet('Caller','C' if study=='costumes-A' else 'B')
    import crossing
    crossing.build()


palette(dict(dryBark='483847',sealBrown='784035',violetInk='1f2540',mulberry='8e3d44',fiber='eace95',gum='cba475',mothGrey='778399'),.687,.0,4)
palette(dict(hemp='ebd59e',indigoSheet='bfdeed',jute='94724C',softRed='CE4632'),.794,0.,9)
palette(dict(fog='38445a',silt='1c2736',wetsleeve='142132',indigo='264664',woolen='334c65',duck='182434',gloveKid='211f2a'),.784,.0,4)
palette(dict(printerDye='151838',stamp='b4392e',bleed='273c54'),.531,.0,1)

def features_binder(version):
    # Narrow temples, the high plane of the brow, one tarnished fold-down lens.
    for s in (-1,1):
        tx=.293 if version=='B' else .331
        wire('blackTea',[(s*tx,-.078,.08),(s*tx*.879,.082,.176),(s*tx*.73,.208,.166)],
             [.018,.043,.087],12)
        wire('sealBrown',[(s*.054,.073,.266),(s*.115,.067-.012*s,.263),(s*.19,.057,.234)],.009,8)
        wire('burnish',[(s*.121,-.045,.286),(s*.18,-.054-.023*s,.254),(s*.22,-.047,.214)],.006,9)
        wire('musk',[(s*.174,-.069,.259),(s*.189,-.076,.254),(s*.205,-.076,.241)],.0031,7)
        disc('oxidized',(s*(tx+.022),-.053,.079),.021,.016,n=11)
        disc('mellow',(s*(tx+.022),-.053,.093),.008,.009,n=12)
        arc('honey',(s*(tx+.016),-.024,.083),.027,.055,.306,2.96,.006)
    # The bridge is whittled into a downward wedge.
    profile('wax',(-.016,-.07,.26),[(.019,-.094,.026,-.002,.059),(.047,-.069,.057,-.004,.073),
            (.069,-.049,.074,.0,.063),(.033,.039,.051,.014,.026),(.018,.141,.047,.028,-.015)],10,phase=.251,smooth=False)
    for s in [-1,1]:
        orb('musk',(.029*s-.012,-.13,.341),.011,.007,.01,n=10,l=6)
    if version=='B':
        # Side combing follows the printmaker's part.
        for i in range(8):
            x=-.283+.061*i
            wire('blackTea',[(x,.367,.071),(x+.024,.278,.216),(x+.059,.234,.268),(x+.112,.196,.26-.059*sin(i*.971))],
                [.018,.038,.041,.01],n=8)
            wire('malt',[(x,.331,.161),(x+.02,.273,.259),(x+.104,.212,.278)],.005)
        wire('cocoa',[(.141,.115,.24),(.038,.093,.289),(-.079,.117,.284)],.0048)
        for i in range(5):
            rod('printerDye',(.311+.002*i,.291,.065+.004*i),(.352+.002*i,.41,.032),.0023,n=6)
        # Copper rule, two strata of worn impression pads.
        wire('sealBrown',[(.092,.14,.277),(.128,.152,.264),(.143,.173,.242)],.0031)
        # Ink on the side of his jaw where he rests his thumb.
        for i in range(4):
            orb('printerDye',(.153+.012*sin(i*2.3),-.093-.019*i,.277-.006*i),
               .006,.011 if i==2 else .005,.007,n=9,l=5)
    else:
        for i in range(5):
            orb('pitch',(.101-.056*i,.249+.061*sin(i),.269),.107,.103,.082,turn(z=i*.26),n=18,l=9)
    ring('oxidized',(-.124,-.01,.338),.118,.011,turn(pi/2,-.247,-.092),n=42)
    ring('mellow',(-.124,-.01,.347),.122,.0048,turn(pi/2,-.247,-.092),n=42)
    wire('oxidized',[(-.244,.002,.312),(-.306,.017,.162),(-.328,.031,.019)],.0098)
    wire('coin',[(-.231,-.068,.305),(-.264,-.144,.279),(-.283,-.191,.147),(-.279,-.146,.047),(-.294,-.072,.046)],.004)
    for j in range(4):
        ring('mellow',(-.231-.012*j,-.065-.028*j,.312-.017*j),.012,.003,turn(pi/2),n=12)

def layers(key,version):
    if key=='Binder':
        # Off-axis lapels fold over a rigid inked apron. Blank receipt in pocket.
        profile('mulberry',(.032,1.266,.081),[(.174,-.05,.167),(.174,.028,.166),
            (.137,.071,.147),(.138,.12,.131)],32,turn(z=-.139),whirl=.055)
        for j in range(3):
            ring('fiber',(.032,1.259+.029*j,.071),.171-j*.009,.0051,turn(z=-.139),n=31)
        for s in [-1,1]:
            wire('indigo',[(s*.211,1.244,.198),(s*.256,1.136,.232),(s*.163,.963,.308),(s*.109,.889,.324)],
                    [.062,.076,.048,.04],n=12)
            wire('selvedge',[(s*.215,1.244,.231),(s*.246,1.136,.291),(s*.172,.955,.349),(s*.129,.881,.352)],.01)
        def apron(u,t):
            return V((u*(.307-.114*t)+.062*t-.041,.143+.834*t-.032*u,
                 .357+.049*t-.072*u*u+.011*sin(10*u+1.74*t)))
        grid('fawn',[[apron(i/18,j/21) for i in range(-18,19)] for j in range(22)],False)
        for s in [-1,1]:
            wire('khaki',[apron(s,j/17) for j in range(18)],.012)
            p=apron(.87*s,1.)
            wire('moth',[p,(s*.24+.01,1.164,.221),(s*.196,1.232,.024)],.0244)
            disc('coin',p+V((0,.007,.019)),.026,.014)
            disc('oxidized',p+V((0,.007,.029)),.011,.009)
        for i in range(5):
            wire('printerDye' if i<3 else 'mulberry',[apron(.124+i*.073,.842)-V((0,0,-.019)),
                apron(.089+i*.063,.773)-V((0,0,-.019)),apron(-.139+i*.062,.714-.026*i)-V((0,0,-.022))],
                [.006,.0095,.0022],7)
        block('rag',(-.087,.547,.431),(.158,.209,.012),.005,turn(z=-.196))
        block('tabasco',(-.075,.604,.443),(.101,.008,.004),.001,turn(z=-.196))
        block('dryBark',(-.114,.431,.449),(.244,.211,.021),.021,turn(z=.087))
        for j in range(9):
            wire('calico',[(-.224+.025*j,.511+.002*j,.461),(-.211+.025*j,.512+.002*j,.461)],.0027)
        for j in range(2):
            rod('mellow',(-.174+j*.018,.514,.448),(-.228+j*.036,.713,.432),.009,n=9)
    if key=='Caller':
        # Separate shoulder plates end before the sleeve. The frame stays open.
        for i in range(5):
            y=.403+i*.18
            r=.224+i*.038
            def edge(q,a,j):
                q.y+=.099*sin(a*-3.1+.627*i)*(.79 if j==0 else .536)
                return q
            profile('fog' if i%2==0 else 'wetsleeve',(0,y,.03),
                    [(r+.052,-.147,.264),(r+.086,-.058,.282),(r+.071,.117,.266),(r,.18,.249)],23,
                    turn(z=.163*(-1)**i),drift=edge,smooth=False,caps=False)
        for s in [-1,1]:
            ribbon=[V((s*x,y,z)) for x,y,z in ((.173,1.317,.189),(.348,1.17,.234),(.254,1.062,.271),(.176,.891,.319),(.077,.738,.357),(.011,.65,.347))]
            wire('fog',ribbon,[.029,.073,.069,.048,.041,.009])
            wire('oxidized',[p+V((0,0,.037)) for p in ribbon],.009)
            for i in range(4):
                p=ribbon[i+1]+V((0,0,.071))
                disc('mellow',p,.017,n=12)
            wire('silt',[(s*.079,1.311,.134),(s*.276,1.296,.105),(s*.395,1.219,.086)],.079)
        ring('nickel',(0,.919,.37),.106,.012,turn(pi/2),n=42,arc=5.27,start=.349)
        wire('bisque',[(0,.952,.391),(.026,.897,.397),(-.029,.785,.39)],[.018,.021,.005])
        wire('mellow',[(0,.965,.391),(-.026,.927,.397),(.013,.883,.39)],.0058)
        for i in range(5):
            disc('oxidized',(0,.618-.069*i,.351),.015,.017,n=12)

def mask(version):
    # Split ivory shells. The empty space between them stays dark at all times.
    section('Caller','Mask',SPEC['Caller'][0])
    for s in (-1,1):
        coordinates=[
            (.0,.312,.24),(.121,.238,.289),(.231,.224,.247),(.32,.177,.172),(.282,.052,.235),
            (.214,.034,.321),(.092,-.028,.384),(.071,-.043,.4),(.084,-.092,.384),(.236,-.021,.299),
            (.197,-.112,.29),(.148,-.203,.247),(.11,-.238,.265),(.066,-.302,.284),(.028,-.381,.237),
            (.027,-.137,.378),(.0,.01,.408),(.0,.121,.369)]
        verts=[(s*x,y,z+.03) for x,y,z in coordinates]
        front=[(0,1,17),(1,2,17),(2,3,4,5),(17,2,5,6),(17,6,7,16),(16,7,8,15),
               (8,9,10,11),(8,11,12,15),(15,12,13,14)]
        n=len(verts)
        side=[(i,(i+1)%n,(i+1)%n+n,i+n) for i in range(n)]
        verts+=[(x*.976,y*.993,z-.031) for x,y,z in verts]
        mesh('bisque',verts,front+[tuple(n+j for j in f[::-1]) for f in front]+side,False)
        # Broken cheek rim and a dark brow sweep, both silhouette-readable.
        wire('oxidized',[(s*.293,.169,.244),(s*.279,.066,.287),(s*.135,.017,.384),(s*.082,-.022,.416)],
             [.009,.018,.012,.007])
        wire('mellow',[(s*.221,-.036,.327),(s*.164,-.112,.317),(s*.129,-.203,.295),
             (s*.06,-.301,.318)],[.009,.011,.006,.002])
        for i in range(3):
            disc('oxidized',(s*(.104+.052*i),.165+.009*i,.373-.031*i),.008,.012,n=11)
        if s>0:
            wire('umberbone',[(.157,.215,.323),(.134,.181,.353),(.159,.139,.354),(.112,.106,.377)],.0037)
    wire('oxidized',[(0,.352,.266),(0,.298,.298),(0,.146,.384),(0,.03,.426),(0,-.124,.418)],
         [.008,.032,.02,.009,.003])
    block('jade',(0,.246,.336),(.059,.059,.028),.012,turn(z=pi/4))
    section('Caller','Head',SPEC['Caller'][0])
    if version=='B':
        # A lightly hammered officer's measuring hoop, never a luminous disk.
        for i in range(18):
            a=tau*i/18
            p=V((.527*cos(a),.025+.527*sin(a),-.319))
            rod('coin',p+V((.017*cos(a),.017*sin(a),.0)),p+V((.043*cos(a),.043*sin(a),.0)),.0076,n=7)
            if i%3==1: disc('nickel',p+V((.0,.0,.026)),.013,.012,n=10)
        ring('nickel',(0,.025,-.328),.467,.008,turn(pi/2),n=57,arc=5.331,start=-1.071)
    else:
        ring('tarnish',(.043,.204,-.056),.679,.017,aspect=.672)
    for s in [-1,1]:
        wire('fog',[(s*.041,.449,.029),(s*.182,.296,.206),(s*.316,.077,.238),(s*.26,-.172,.211),(s*.128,-.368,.139)],
             [.038,.061,.053,.092,.027])
        wire('silt',[(s*.041,.431,.072),(s*.184,.279,.232),(s*.311,.074,.278),(s*.254,-.149,.267),(s*.137,-.344,.178)],
             [.043,.039,.034,.033,.01])
        for j in range(3):
            y=-.149-j*.037
            ring('coin',(s*.253,y,.203),.018,.004,turn(pi/2),n=11)
