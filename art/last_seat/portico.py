"""The schoolroom, the gate, the court record and a working supper service."""
from carve import *
from kitchen import lantern
from cast import carve
from math import hypot

def school():
    part('School',(0,0,0),'Primer')
    block('tea',(0,1.,-4.73),(13.,10.,.146))
    for side in (-1,1):
        x=2.086*side
        block('darkgold',(x,1.21,-3.721),(2.62,2.03,.21),.047)
        block('pine',(x,1.21,-3.594),(2.514,1.952,.053),.018)
        block('grass',(x,1.21,-3.552),(2.441,1.849,.053),.017)
        block('pear',(x,.251,-3.492),(2.634,.095,.249),.022)
        for y in range(7):
            rod('chive',(x-1.217,.42+y*.234,-3.511),(x+1.217,.42+y*.234,-3.511),.008,n=6)
        if side==-1:
            for i in range(2):
                off=x-.76+.741*i
                y=1.41 if i==0 else 1.189
                arc('salt',(off,y,-3.487),.251,.276,0,tau,.012)
                wire('milk',[(off,y-.261,-3.487),(off,.579,-3.487),(off-.212,.378,-3.487)],.013)
                for s in (-1,1):
                    wire('milk',[(off,.853,-3.478),(off+s*.369,.931,-3.478)],.016)
                    wire('salt',[(off,.579,-3.478),(off+s*.214,.379,-3.478)],.014)
                    disc('salt',(off+s*.099,y,-3.474),.019,n=9)
                arc('milk',(off,y-.036,-3.477),.081,.087,3.3,tau-.13,.011)
            for i in range(6):
                dx=x+.502+i*.073
                h=.148*sin(i*2.6)+1.741
                wire('salt',[(dx,h,-3.471),(dx+.041,h+.206,-3.471)],.011)
        else:
            for i in range(6):
                p=.729+i*.216
                for a,b in [((x-.581,p,-3.49),(x+.501,p,-3.49)),((x-1.303+p,.729,-3.49),(x-1.303+p,1.809,-3.49))]:
                    rod('milk',a,b,.008,n=6)
            for i in range(5):
                disc('salt' if i%2 else 'char',(x-.461+.214*i,.837+.213*((i*3)%5),-3.474),.06,n=12)
        for i in range(4):
            block('salt' if i!=2 else 'brick',(x-.997+.281*i,.317,-3.361),(.211,.042,.057),.009,turn(y=.2*i))
        rod('darkgold',(side*3.79,-.76,-3.218),(side*3.79,3.,-3.218),.181)
        lantern((side*3.42,1.312,-2.821),.696)
    part('PrimerBoard',(-1.309,.165,.0),'Primer')
    block('denim',(.206,0.,0),(.409,.055,.539),.018)
    block('gold',(.041,.025,0),(.024,.017,.521))
    block('paper',(.205,.046,0),(.376,.051,.511),.014)
    part('PrimerLeaf',(0,.16,.0),'Primer')
    block('salt',(.201,0.,0),(.387,.012,.502),.005)
    for s in (-1,1):
        y=s*.009
        for j in range(4):
            block('dark',(.184,y,-.198+j*.025),(.279-.024*j,.004,.009),.002)
        for i in range(8):
            for j in range(8):
                block('grass' if (i+j)%2 else 'paper',(.066+.037*i,y,-.064+.037*j),(.037,.003,.037),.001)
        block('oil',(.371,y,.162),(.013,.004,.053),.002)
    # An impression, not an extra chessman. Only the teacher's leaf has it.
    part('Indent',(0,.173,.0),'Primer')
    ring('tea',(.214,.012,.195),.014,.003,n=17)
    block('char',(.214,.012,.195),(.021,.003,.005),.001)
    block('char',(.214,.012,.195),(.005,.003,.022),.001)
    wire('brick',[(.214,.013,.195),(.25,.013,.195),(.216,.013,.196)],.002)

def shoe(key,upper='tea',boot=True):
    part(key,(0,.0,.0),'Shoes')
    # The sole has its own welt. The fitted pair is low and laced.
    for y,r,mat in [(.018,.111,'char'),(.046,.103,'oak' if boot else 'curry')]:
        cylinder(mat,(0,y,.039),r,.033,.207,n=22, b=.009)
    profile(upper,(0,.048,0),[(.102,0,.2,0,.04),(.102,.053,.194,0,.047),(.098,.082,.156,0,.021),
            (.086,.113,.104,0,-.049),(.089,.136,.101,0,-.071),(.097,.172,.106,0,-.072)],23)
    for i in range(3):
        y=.115+i*.019
        z=.176-.047*i
        wire('cloth' if boot else 'milk',[(-.047,y-.012,z),(.0,y,z+.011),(.047,y-.015,z)],.006)
    if boot:
        profile('tea',(0,.161,-.071),[(.096,.0,.101),(.112,.093,.119),(.112,.237,.122),
                (.125,.266,.127),(.122,.293,.123),(.102,.295,.105),(.094,.05,.104)],19)
        for y in (.214,.393,.438):
            ring('brass' if y==.393 else 'tarnish',(0,y,-.071),.117,.009,aspect=1.031,n=20)
        block('copper',(0,.382,.055),(.067,.044,.017),.013)
        block('darkgold',(0,.382,.064),(.039,.023,.017),.003)
    else:
        profile('chive',(0,.167,-.072),[(.087,.0,.098),(.1,.052,.117),(.093,.11,.101),
                (.119,.341,.154),(.141,.408,.146)],17,whirl=.046)
        ring('cloth',(0,.255,-.072),.103,.008,aspect=1.053,n=18)

def gate():
    part('Gate',(0,0,0),'Watch')
    block('tile3',(0,.0,-5.63),(23.,21.,.191))
    for j in range(28):
        x=-6.97+j*.498
        h=rng.uniform(.217,2.011)
        block('tile',(x,h*.5-1.,-4.832),(.478,h,.241),.019)
        block('night',(x,h-1.,-4.831),(.583,.098,.314),.009)
        block('dawn',(x,h-1.367,-4.701),(.117,.137,.013))
    disc('moon',(1.48,1.591,-4.432),.497,.03,n=38)
    for j in range(12):
        x=rng.uniform(-3.7,3.7)
        y=rng.uniform(.212,2.539)
        disc('moon',(x,y,-4.428),rng.uniform(.006,.019),.008,n=8)
    for s in (-1,1):
        x=1.768*s
        rod('oak',(x,-.949,-3.012),(x,3.76,-3.012),.176,n=16)
        for y in (.129,.378,1.948,2.132):
            ring('tarnish',(x,y,-3.011),.176,.031,n=22)
        for i in range(5):
            block('tea' if i%2 else 'walnut',(s*(2.206+i*.418),1.,-3.211),(.399,4.,.257),.027)
        lantern((2.41*s,1.514,-2.629),.813)
    block('oak',(0,2.31,-3.071),(8.,.325,.399))
    block('pear',(0,2.21,-2.846),(8.,.032,.039))
    part('Door',(0,0,0),'Watch')
    for j in range(5):
        block('walnut' if j%2 else 'oak',(.167+.335*j,.804,0),(.332,2.789,.168),.018)
        for i in range(5):
            disc('brass',(.163+.336*j,.076+.41*i,.089),.024,.019,n=11)
    for h in (.183,1.678):
        block('tea',(.846,h,.104),(1.681,.154,.094),.012)
        block('brass',(.404,h,.159),(.787,.066,.023),.006)
    disc('brass',(1.399,1.153,.096),.156,.076,n=21)
    ring('brass',(1.399,1.076,.144),.096,.019,turn(pi/2),n=18)
    part('WatchFlag',(1.29,.139,.02),'Watch')
    rod('oak',(0,0,0),(0,1.419,0),.024)
    for h in (.13,.184,.86,1.376):
        cylinder('brass',(0,h,0),.029,.023,n=10)
    orb('copper',(0,1.422,0),.046,n=11,l=7)
    # sewn borders and a variable number of surviving strips
    for j in range(13):
        x=.032+j*.028
        h=.428-.007*j+.036*sin(1.492*j)
        z=.046*sin(12*x)
        angle=atan2(-.552*cos(12*x),1.)
        block('oil' if j%2 else 'wine',(x,1.337-.5*h,z),(.038,h,.016),.006,turn(y=angle))
        block('brass',(x,1.31,z+.013),(.042,.013,.012),.003,turn(y=angle))
        block('curry',(x,1.337-h,z+.013),(.041,.021,.012),.005,turn(y=angle))
    arc('bright',(.17,1.118,.078),.085,.086,0,tau,.012)
    wire('bright',[(.075,1.122,.078),(.17,1.233,.078),(.258,1.118,.078)],.013)

def record():
    part('Chamber',(0,0,0),'Office')
    block('midnight',(0,1.,-4.997),(21.,17.,.224))
    # Blank pigeonholes: the actual roster is inserted on the table.
    for i in range(23):
        x=(i-11)*.427
        for j in range(8):
            h=-.372+j*.327
            block('walnut',(x,h,-3.241),(.407,.316,.241),.018)
            block('copper',(x,h,-3.118),(.211,.09,.028),.006)
            block('ash',(x,h,-3.103),(.156,.046,.01),.002)
    for s in (-1,1):
        rod('brass',(s*.946,-.997,-2.667),(s*.946,2.818,-2.667),.057)
        rod('tea',(s*2.422,-1.,-2.944),(s*2.422,3.,-2.944),.117)
        lantern((s*2.411,1.438,-2.513),.819)
    part('Ledger',(0,.926,-1.692),'Office')
    block('wine',(.411,0,0),(.82,.152,1.286),.043)
    block('paper',(.411,.085,0),(.793,.142,1.223),.028)
    block('salt',(.411,.168,0),(.804,.032,1.234),.012)
    for j in range(10):
        for i in range(3):
            block('tea',(.32-.009*i,.186,-.426+.093*j+.022*i),(.415-.047*i,.003,.008),.001)
        block('cobalt',(.629,.186,-.409+.093*j),(.072,.003,.048),.001)
    block('brick',(.377,.187,-.524),(.518,.006,.028))
    part('Wax',(0,.224,0),'Office')
    for j in range(7):
        a=j*tau/7
        orb('oil',(.057*cos(a),.004,.057*sin(a)),.038,.009,.038,n=9,l=6)
    cylinder('red',(0,.011,0),.07,.021,n=15)
    ring('gold',(0,.026,0),.055,.004,n=17)
    block('gold',(0,.026,0),(.067,.011,.011))
    block('gold',(0,.026,0),(.011,.011,.067))
    part('Stamp',(0,.26,-.718),'Office')
    block('gold',(0,.071,0),(.247,.138,.247),.021)
    profile('jade',(0,.127,.0),[(.129,.011),(.113,.087),(.064,.117),(.062,.192),(.109,.221),(.084,.303)],14)
    ring('gold',(0,.343,0),.106,.012,n=18)
    ring('gold',(0,.449,0),.074,.021,turn(pi/2),n=18)
    part('Warrant',(0,.14,.0),'Office')
    block('sand',(0,0,0),(.258,.018,.474),.013)
    for i in range(7):
        block('tea',(-.024,.01,-.169+.037*i),(.151-(i%3)*.015,.003,.009))
    block('lacquer',(.075,.013,.158),(.049,.008,.047))


def dinner():
    # Preserve the exact 05 geometry. Its far goblet originally lived inside
    # Linen. Extract every complete face of it, including glaze, wine and rim,
    # and verify the counts against the independent near service.
    finishes=dict(silk='teal',foiled='brass',cobalt='delft',celadon='teafoam',gold='gold',steel='silver',
                  robe='wine',wax='salt',flame='hot',wine='red',oak='oak',bread='dough',honey='husk',
                  rouge='red',stem='grass',cream='paper',sepia='tea',ink='brick',vellum='salt')
    anchors={
        'GiltLinen':(0,0,0),'OwnerCup':(.572,.114,.339),'ReservedCup':(-.572,.114,-.339),
        'Meal':(0,0,0),'NameTag':(0,.121,-.122),'Ticket':(-.34,.12,.198),'FirstPawn':(-.33,.113,.18),
    }
    totals={'OwnerCup':{},'ReservedCup':{}}
    for section,name in [('linen','GiltLinen'),('cup','OwnerCup'),('plate','Meal'),
                     ('card','NameTag'),('stub','Ticket'),('pawn','FirstPawn')]:
        for file in sorted((root/'assets/models/king').glob('supper_'+section+'_*.obj')):
            key=file.stem.split('_')[-1]
            vs=[]
            faces=defaultdict(list)
            for line in file.read_text(encoding='utf8').splitlines():
                if line.startswith('v '):vs.append(tuple(map(float,line.split()[1:])))
                if line.startswith('f '):
                    face=tuple(int(x)-1 for x in line.split()[1:])
                    prop=name
                    if section=='linen' and key in ('foiled','wine','gold','cobalt'):
                        near=[hypot(vs[i][0]+.572,vs[i][2]+.339)<.126 and vs[i][1]>=.114 for i in face]
                        assert all(near) or not any(near), (file,face)
                        if all(near): prop='ReservedCup'
                    faces[prop].append(face)
            for prop,fs in faces.items():
                pivot=V(anchors[prop])
                part(prop,pivot,'Service')
                indices=sorted({i for poly in fs for i in poly})
                renum={i:n for n,i in enumerate(indices)}
                pts=[V(vs[i])-pivot for i in indices]
                if prop in totals:totals[prop][key]=(len(pts),len(fs))
                mesh(finishes[key],pts,[tuple(renum[i] for i in poly) for poly in fs],
                     smooth=key not in ('silk','robe','vellum','cream'))
    assert len(totals['ReservedCup'])==4 and totals['ReservedCup']==totals['OwnerCup']
    print('Separate far goblet',totals['ReservedCup'])
    part('DampSeal',(0,.151,-.339),'Service')
    for radius in (.117,.103,.064): ring('mint',(0,0,0),radius,.003,n=6)
    for j in range(6):
        a=tau*j/6
        rod('turquoise',(.061*cos(a),0,.061*sin(a)),(.109*cos(a),0,.109*sin(a)),.004,n=6)
    part('FlipPage',(0,.166,-.122),'Service')
    block('sand',(-.248,0,0),(.493,.019,.481),.013)
    for s in (-1,1):
        block('gold',(-.239,.011*s,-.202),(.391,.004,.007))
        for j in range(5):
            block('tea' if s>0 else 'silver',(-.28,.011*s,-.148+j*.052),(.273-.027*j,.004,.009))
        block('char' if s>0 else 'paper',(-.24,.011*s,.177),(.388,.004,.032))
    part('LeafPress',(0,.144,0),'Service')
    block('pine',(0,.018,0),(.532,.031,.52),.016)
    block('paper',(0,.041,0),(.514,.036,.493),.009)
    for j in range(5):
        block('cloth',(-.038,.064,-.148+j*.052),(.273-.027*j,.004,.009))
    part('Throne',(0,0,-1.78),'Service')
    for s in (-1,1):
        x=.465*s
        block('walnut',(x,.124,-.058),(.084,2.566,.129),.021)
        orb('gold',(x,1.439,-.066),.077,n=16,l=8)
        block('oak',(x,.31,.294),(.101,.138,.701),.038)
        block('tea',(x,-.456,.584),(.109,1.56,.117),.021)
    block('wine',(0,.811,-.083),(.94,1.211,.161),.041)
    block('oil',(0,-.098,.351),(.879,.17,.719),.081)
    arc('brass',(0,1.117,.006),.372,.231,.01,3.129,.014)
    star('gold',(0,1.199,.016),.117,8)
    part('SaltDish',(0,.138,.0),'Service')
    profile('glaze',(0,0,0),[(.043,0),(.085,.017),(.11,.068),(.096,.074),(.073,.036),(.033,.029)],20)
    orb('salt',(0,.057,.0),.086,.032,.083,n=17,l=8,whirl=.07)
    ring('jade',(0,.066,.0),.112,.006,n=24)
    part('Drip',(0,.145,.0),'Service')
    orb('slip',(0,0,.0),.012,.026,.012,n=11,l=7)

def build():
    for k in ('Child','Elder'): carve(k)
    school()
    shoe('GuardBoot')
    shoe('ChildShoe','curry',False)
    gate()
    record()
    dinner()
