"""Second company. Distinct profiles cut to fit the old headwear and hinges.

The wardrobe is a new section, so the original Estuary, School, Imposition
and Threshold sources keep their costumes and props intact.
"""
from carve import *
import cast, kitchen, banquet, portico, printing
from fitting import NECKS

# Jaw width and depth, cheek, temple, nose, eye height, brow rise,
# shoulder bias, forward lean, sleeve radius and finger length.
CUTS={
    'Surveyor':(.422,.617,1.013,.844,.072,.032,+.021,+.116,.081,.823,1.079),
    'Pilot':   (.799,.811,1.039,.882,.096,.018,-.024,-.095,.069,1.043,.928),
    'Founder': (.923,.973,1.088,.981,.119,.022,+.035,+.051,.123,1.247,1.047),
    'Recruit': (.53,.687,.93,.919,.053,.04,+.007,-.187,.068,.814,1.017),
    'Broker':  (.724,.711,1.124,.907,.067,.023,-.021,+.153,.037,1.096,.92),
    'Clock':   (.412,.566,.967,1.,.108,.028,+.002,-.028,.056,.787,1.169),
    'Reader':  (.463,.622,1.039,.75,.086,.033,+.02,+.153,.181,.844,1.147),
    'Child':   (.642,.743,1.043,.995,.04,.043,-.003,-.111,.136,1.138,.817),
    'Elder':   (.52,.668,.917,.771,.11,.014,-.029,+.234,.184,.923,1.069),
    'King':    (.841,.952,1.016,.998,.091,.021,+.033,-.052,.017,1.179,1.004),
    'Witness': (.727,.798,.976,.95,.071,.025,+.044,+.013,.045,.932,.962),
}
palette(dict(tracing='f5e7ca',warrant='ebe1c0',bound='e8cca1'),.831,.017,9)
palette(dict(corneal='37211c',opal='b26020',charcoal='272126'),.38,.0,1)


def head(key,r,h,skin,hair):
    jaw,chin,cheek,temple,nose,eye,rise,*_=CUTS[key]
    pivot=V(NECKS[key])+V((0,0,-1.69))
    part(key+'Head',pivot,key)
    z=.946*r
    # Half-rounded back, planar carved cheeks and a flat end cut on the jaw.
    profile(skin,(0,0,0),[
        (.36*r*jaw,-h,.36*z*chin,.019,z*.431),
        (jaw*r,-h*.832,z*chin,.012,z*.16),
        ((jaw*.39+.567)*r,-h*.609,.836*z,.009,.071*z),
        (r*cheek,-h*.307,z*.973,0,.039*z),
        (r,-h*.08,z*.935),
        (r*.936,h*.113,z*.981),
        (r*temple,h*.387,z*.903),
        (r*.807,h*.642,.778*z),(r*.553,h*.837,.541*z),
        (r*.134,h*.966,.155*z)],18,phase=pi/18,smooth=key in ('Child','Surveyor','Broker'))
    orb(hair,(0,h*.127,-.438*z),r*1.034,h*.829,z*.894,n=24,l=10)
    if key in ('Clock','Reader','Elder'):
        shape(key+'Head',lambda x,y,z:(x*(1.-.173*max(y,0.)/h),min(y,.251),z))
    elif key in ('Child','King','Surveyor','Broker'):
        orb(hair,(0,.152,-.063),r*1.012,h*.593,z*.992,n=18,l=9)
    for s in (-1,1):
        # An inset black cut with a narrow cream strip, not a spherical eye.
        x=s*.393*r
        d=.894*z
        y=-.016+s*.132*rise
        wide=.081 if key in ('King','Founder','Child','Broker') else .067
        tilt=-s*.017 if key in ('Pilot','Broker') else s*.007
        rot=turn(y=.325*s,z=tilt)
        orb('lid',(x,y,d),wide*1.139,eye*1.442,.025,rot,n=14,l=7)
        orb('tracing',(x,y,d+.013),wide,eye,.025,rot,n=14,l=7)
        wire(hair,[(x-s*wide,y+tilt,d+.041),(x,y+eye+.002,d+.027),
             (x+s*wide,y+.58*rise,d+.006)],[.006,.016,.008],n=6)
        wire(hair,[(r*s*.102,y+.093-rise,z),(r*s*.423,y+.108,z*.935),
             (s*.756*r,y+.084+rise,z*.661)],
             [.021,.038 if key in ('Elder','King','Pilot') else .028,.008])
        orb(skin,(s*r*.969,-.076,0),.067,.097,.057,turn(z=-s*.16),n=14,l=7)
        disc('shade',(s*r*.991,-.074,.045),.033,.014,n=12)
        if key in ('Pilot','Surveyor','Broker'):
            ring('gold',(s*r*1.058,-.152,.041),.044,.011,turn(x=1.47),n=14)
        else:
            disc('tarnish',(s*r*.978,-.074,.063),.017,.015,n=9)
        if key in ('Elder','King','Reader','Clock','Pilot'):
            for j in range(3):
                wire('vein',[(s*r*.583,y-.075-.015*j,z*.863),
                     (s*r*.796,y-.043-.023*j,z*.731)],[.005,.002],n=5)
        if key in ('Broker','Child','Surveyor','Recruit'):
            for j in range(4):
                orb('rose',(s*r*(.482+j*.088),y-.067-j*.004,z*(.922-.061*j)),
                    .011 if j%2==0 else .007,.007,.007,n=7,l=5)
    profile('nose' if key in ('Child','Recruit','Surveyor') else skin,(0,-.072,z),
           [(nose*.49,-nose*.83,.056,.019,nose*.384),(nose,-nose*.547,nose*.75,.011,nose*.548),
            (nose*.686,.031,nose*.737),(nose*.29,.118,.038)],9,smooth=False)
    y=-h*.527
    if key not in ('Founder','King','Elder'):
        arc=.027 if key in ('Broker','Child') else -.009
        wire('lid',[(-.078,y+arc,z*.944),(.019,y+.002,z*.969),
            (.089,y+arc*(1.27 if key=='Broker' else .64),z*.932)],[.009,.016,.007])
    if key in ('Pilot','Clock','Elder','King','Founder'):
        for s in (-1,1):
            offset=.047 if key in ('Clock','King') else -.021
            wire(hair,[(s*.013,-.15,z+.043),(s*.093,-.162,z+.028),
                 (s*.173,-.141+offset,z-.031),(s*.206,-.132+offset,z-.053)],
                 [.031,.047,.029,.005])
    if key in ('Founder','Elder','King'):
        depth={'Founder':.033,'Elder':.221,'King':.117}[key]
        # Plate behind the turned locks prevents the chin crossing the beard.
        profile(hair,(0.,-.178,z*.647),[(.183*r,-depth-h+.189,.057),(.781*r,-.122,.465*z),
                  (.874*r,-.047,.472*z),(.784*r,.0,.423*z)],16,smooth=False)
        for j in range(9):
            k=(j-4)/4
            x=r*.771*k
            d=.983*z*(1.-.257*k*k)
            endpoint=-h-depth+(.112 if key=='Elder' else .047)*abs(k)
            wire(hair,[(x,-.176,d),(x*.91,-h*.814,d+.023),
                (x*jaw+.022,endpoint,d+.022)],[.052,.074,.029 if key!='Elder' else .007])
    vertices=parts[key+'Head'][0]
    hat_start=len(vertices)
    cast.headwear(key,r,h,hair,z)
    if key in ('Recruit','Founder','Witness'):
        for i in range(hat_start,len(vertices)):
            x,back,y=vertices[i]
            vertices[i]=(x,back,y+(.051 if key=='Founder' else .028))
    if key=='Child':
        for s in (-1,1):
            orb(hair,(s*.314,.167,-.028),.162,.139,.146,n=15,l=8)
            ring('oil',(s*.287,.179,-.018),.159,.019,turn(z=s*.49),n=17)
        wire('chive',[(-.319,.102,.028),(-.142,.269,.135),(.202,.239,.121),(.327,.123,.076)],.033)
    elif key=='Broker':
        for i in range(5):
            orb(hair,(-.266+i*.128,.242+.037*cos(i),-.067),.132,.142,.185,n=14,l=8)
        rod('jade',(-.337,.182,-.014),(.41,.341,-.072),.015)
        disc('gold',(.385,.339,-.051),.057)
    elif key=='Reader':
        # A pencil lives behind the left ear.
        rod('ginger',(-.282,-.073,.112),(-.373,.297,-.107),.021,n=7)
        rod('ebony',(-.373,.297,-.107),(-.395,.357,-.139),.019,.002,n=7)
    elif key=='Witness':
        wire('champagne',[(-.014,.433,.017),(-.071,.451,.083),(-.132,.377,.092)],.037)
    part(key+'Glance',pivot,key)
    for s in (-1,1):
        x=s*.393*r
        y=-.016+s*.132*rise
        d=.894*z+.037
        orb('corneal',(x,y,d),.022 if eye<.024 else .031,eye*.877,.011,turn(y=.325*s),n=13,l=7)
        orb('opal',(x-.004,y-.005,d+.011),.008,.007,.004,n=7,l=5)


def shape(key,fn):
    points=parts[key][0]
    for i,(x,nz,y) in enumerate(points):
        points[i]=blender(fn(x,y,-nz))


def costume(key,w,coat,edge,thread):
    cast.torso(key,w,coat,edge,thread)
    if key=='Surveyor':
        # Long measuring scale tucked into the sash.
        block('pine',(-.224,.773,.332),(.108,.751,.033),.008,turn(z=-.314))
        for j in range(17):
            block('ebony',(-.293+j*.012,.501+j*.037,.352),(.066 if j%4==0 else .033,.006,.006),.001,turn(z=-.314))
    elif key=='Pilot':
        for j in range(4):
            ring('rope',(.108,1.042-j*.028,.247),.381+j*.009,.021,turn(.88,.13,.375),aspect=.668,n=26)
        wire('rope',[(.451,1.072,.241),(.341,.74,.331),(.067,.543,.381)],.034)
    elif key=='Founder':
        # Extra shoulder cup at the hot side. A single copper rivet row.
        profile('iron',(-.567,1.179,.032),[(.232,-.118),(.275,-.037),(.245,.124),(.123,.192)],12,smooth=False)
        for j in range(4):
            disc('copper',(-.728+.098*j,1.196,.251),.026,n=9)
    elif key=='Recruit':
        wire('oil',[(.273,1.298,.187),(.202,1.123,.361),(-.173,.691,.437),(-.343,.461,.308)],.053)
        block('pine',(-.185,.817,.449),(.115,.193,.044),.009,turn(z=-.167))
        disc('red',(-.185,.853,.473),.026,n=9)
    elif key=='Broker':
        for i in range(4):
            wire('jade',[(-.32,1.177,.153),(-.217,.97-i*.064,.298),(.021,.849-i*.061,.331),
                (.284,.981-i*.062,.272),(.329,1.192,.199)],.017)
        disc('gold',(.02,.655,.356),.074,.029,n=11)
    elif key=='Clock':
        for i in range(13):
            ring('bronzeCog',(-.233+.022*i,1.149-.036*i,.308+.005*i),.027,.005,turn(pi/2),n=10,k=5)
        disc('gold',(.093,.646,.357),.091,n=16)
        disc('ebony',(.093,.646,.376),.055,n=12)
    elif key=='Reader':
        for j in range(4):
            block('bound',(.21,.853-j*.024,.339+j*.008),(.126,.238,.014),.002,turn(z=.291-j*.177))
        block('wine',(.21,.731,.399),(.211,.131,.047),.009)
        wire('gold',[(.118,.773,.429),(.207,.723,.431),(.305,.773,.421)],.006)
    elif key=='Child':
        for i in range(3):
            ring('ginger',(0,1.141+.06*i,.079),.301-i*.021,.062,turn(z=-.181),n=17)
        wire('ginger',[(-.181,1.221,.337),(-.247,.999,.319),(-.173,.782,.331)],.076)
    elif key=='Elder':
        wire('storm',[(-.427,1.128,.197),(-.229,.983,.36),(.236,.669,.353),(.368,.427,.187)],.069)
        for j in range(8):
            wire('milk',[(-.23+.044*j,.94-.028*j,.424),(-.205+.044*j,.991-.028*j,.436)],.006)
    elif key=='King':
        for i in range(8):
            a=(i-3.5)*.278
            disc('brass',(.466*sin(a),1.184-.152*cos(a),.315*cos(a)+.034),.052,.024,n=9)
        star('oil',(0,.968,.393),.093,7)
    elif key=='Witness':
        wire('copper',[(-.393,1.213,.226),(.022,.943,.453),(.419,1.223,.238)],.022)
        block('coalSeal',(0,.882,.461),(.115,.115,.045),.013,turn(z=pi/4))
    tilt,lean,_,_=CUTS[key][7:]
    shape(key+'Coat',lambda x,y,z:(x+tilt*max(0,y-.48)*.288,y+x*tilt,z+lean*max(0,y-.38)))


def role(key):
    r,h,skin,w,coat,edge,thread,hair=cast.SPECS[key]
    costume(key,w,coat,edge,thread)
    head(key,r,h,skin,hair)
    kitchen.mitten(key,coat,edge,skin,'ink' if key=='King' else skin,thread)
    sleeve,finger=CUTS[key][9:]
    for slot in ('Fore','Upper','Joint'):
        shape(key+slot,lambda x,y,z:(x*sleeve,y,z*sleeve))
    shape(key+'Tip',lambda x,y,z:(x,y,z*finger))
    if key=='King':
        part(key+'Palm')
        profile('ink',(0,.0,.033),[(.096,-.021,.097),(.107,.011,.119),(.086,.051,.096)],16)
    if key in ('Reader','Surveyor','Broker','Founder'):
        part(key+'Phalanx')
        ring(thread,(0,0,.028),.023,.005,turn(pi/2),n=12)
    if key=='Founder':
        part(key+'Fore')
        for i in range(3):
            ring('iron',(0,.169+i*.052,0),.207-i*.014,.031,n=13)


def objects_of_use():
    # Rebuild only objects used by hands and the office. Their pivots are
    # identical to the older set. No redirection of an entire room.
    stock=set(parts)
    banquet.hands()
    portico.record()
    portico.school()
    portico.dinner()
    kitchen.meal()
    printing.keeper()
    printing.library()
    printing.docket()
    keep={'Ledger','Warrant','Wax','Stamp','Cup','Soup','OwnerCup','ReservedCup','PrimerLeaf',
          'Keeper','KeeperSleeve','ManualPage','SealNotice','Ticket','NameTag','FlipPage','Rota','LeafPress'}
    for key in set(parts)-stock:
        if key.startswith('Cuff'):
            # Eight shoulders enter from outside the image. Narrow the
            # sleeves near the table so each has independent air around it.
            shape(key,lambda x,y,z:(x*(.44+.34*min(1,y/.49)),y,z*(.44+.34*min(1,y/.49))))
            continue
        if key.startswith('Signer'): continue
        if key not in keep:
            del parts[key]
            continue
        if key in ('Cup','Soup','OwnerCup','ReservedCup','Stamp','Wax','Keeper','KeeperSleeve'): continue
        settings=parts[key][2]
        for i,(mat,smooth) in enumerate(settings):
            if mat in ('paper','milk','sand','salt'):
                settings[i]=('bound' if key=='Ledger' else 'warrant',smooth)
    part('Ledger')
    for j in range(13):
        y=.028+j*.011
        block('tracing' if j%3 else 'bound',(.413,y,.612),(.788-j%4*.005,.005,.008),.001)
    part('Warrant')
    for j in range(3):
        block('gold',(.108-.014*j,.013,-.203),(.008,.005,.019),.001)
    part('Cup')
    for j in range(5):
        disc('glaze',(.039*sin(j),.088+.012*cos(j),.091),.007,n=8)
    part('Keeper')
    ring('brass',(.0,.016,-.012),.095,.007,turn(pi/2),n=14)


def build():
    palette(dict(coalSeal='593026',bronzeCog='bb763d'),.473,.556,2)
    for key in CUTS:
        role(key)
    objects_of_use()
    for key in list(parts):
        parts['Troupe'+key]=parts.pop(key)
        pivots['Troupe'+key]=pivots[key]
