"""The ferryman's tide-polished stone pieces and lamp-lit shoal."""
from carve import *
palette(dict(whalebone='ebddbb'),.709,.021,8)
palette(dict(deepVerdigris='385358',fogSilver='a8b6b2',oldKey='c49455'),.481,.428,2)
palette(dict(pitchstone='222334'),.612,.063,7)
def hull(kind,m,edge,scale):
    # All six have a common broken-dodecagon waterline. Each gets its own
    # stem and sign, silhouette verified at the gameplay camera distance.
    y=.006
    body=[(.012,.0),(.907,.0),(1.,.016),(.98,.046),(.91,.068),(.975,.09),
          (.954,.103),(.705,.137),(.59,.162),(.419,.237),(.304,.29)]
    if kind==1:
        body=[(r,h*.685) for r,h in body]
    elif kind in [2,4]:
        body=body[:8]
    elif kind==6:
        body += [(.321,.405),(.525,.518)]
    elif kind==5:
        body += [(.32,.412),(.414,.485)]
    profile(m,(0,0,0),[(r*scale,h,scale*.961*r) for r,h in body],12,phase=pi/12,smooth=False)
    for height,r,b in [(.054,.938,.008),(.098,.982,.009)]:
        ring(edge,(0,height*(.685 if kind==1 else 1.),0),r*scale,b,n=12,k=6)
    if kind in [3,5,6]:
        for i in range(6):
            a=i*tau/6
            path=[(r*scale*cos(a),h,r*scale*sin(a)) for r,h in body[7:]]
            wire(edge,path,.006,n=6)
def bishop(m,e,glint):
    # Split beacon. Hand-cut two separate wedges on opposite sides
    # of the open diagonal incision rather than painting a fake slash.
    cylinder(m,(0,.325,0),.131,.088,n=18,b=.014,taper=.85)
    ring(e,(0,.357,0),.121,.009,n=19)
    for sign in (-1,1):
        rows=[]
        for h,r in [(.354,.053),(.418,.114),(.483,.158),(.536,.137),(.623,.084),(.688,.029)]:
            row=[]
            for i in range(14):
                a=-pi/2+pi*i/13
                x=sign*(.017+r*cos(a))+(h-.503)*.342
                row.append((x,h,r*sin(a)))
            rows.append(row)
        grid(m,rows,flip=sign<0,caps=True)
        wire(e,[(sign*.024+(h-.503)*.342,h,r*.997) for h,r in
            [(.372,.075),(.418,.114),(.483,.158),(.536,.137),(.623,.084),(.688,.029)]],.008)
    orb(glint,(.067,.703,0),.034,n=16,l=7)
    wire(e,[(.001,.547,.137),(.011,.618,.091),(.041,.683,.041),(.063,.719,.012),
            (.073,.687,-.034),(.041,.624,-.088),(.004,.543,-.141)],.017,n=6)
def horse(m,e,g):
    # Knuckled sea-horse carved across the grain.
    profile(m,(0,0,0),[(.143,.135,.141),(.16,.204,.126,-.027),(.136,.274,.106,-.055),
             (.118,.35,.079,-.083),(.115,.431,.083,-.066),(.085,.512,.065,-.039)],20)
    profile(m,(0,.429,0),[(.044,-.059,.048,.136),(.127,-.04,.075,.092),
            (.169,.026,.09,.05),(.143,.094,.075,.009),(.066,.129,.063,-.042)],18,turn(z=-.19))
    for j in range(5):
        y=.234+.054*j
        x=-.192-.037*cos((j-1)*.95)
        block(e,(x+.027,y+.046,0),(.124,.037,.104),.009,turn(z=.391-j*.201))
    for s in (-1,1):
        profile(m,(-.079,.513,s*.049),[(.043,0,.027),(.031,.055,.019,-.015),(.001,.101,.004,-.049)],8,smooth=False)
        orb(e,(.054,.479,s*.079),.028,n=12,l=7)
        orb(g,(.061,.482,s*.098),.012,n=10,l=6)
        orb(e,(.194,.39,s*.062),.013,n=10,l=6)
        wire(e,[(.147,.374,s*.055),(.119,.441,s*.08),(.142,.49,s*.049)],.009)
    ring(e,(.147,.431,0),.091,.012,turn(z=1.16),aspect=.87,n=22)
def tower(m,e,g):
    # Twin light wells between the crenels of a crossing tower.
    profile(m,(0,0,0),[(.143,.121),(.157,.166),(.124,.213),(.128,.267),(.168,.302),
           (.175,.327),(.154,.356)],8,phase=pi/8,smooth=False)
    ring(e,(0,.311,0),.162,.012,n=8)
    for s in (-1,1):
        cylinder(g,(s*.079,.409,0),.05,.141,.074,n=8)
        for d in (-1,1):
            rod(m,(s*.096,.344,d*.092),(s*.096,.47,d*.092),.022,n=7)
    cylinder(m,(0,.485,0),.178,.052,n=8)
    ring(e,(0,.47,0),.179,.009,n=8)
    for j in range(4):
        a=j*pi*.5+.785
        block(m,(.112*cos(a),.525,.112*sin(a)),(.092,.104,.098),.011,turn(y=-a))
        block(e,(.112*cos(a),.574,.112*sin(a)),(.088,.017,.091),.006,turn(y=-a))
def queen(m,e,g):
    # A corolla cut from a single translucent shell.
    profile(m,(0,0,0),[(.053,.451),(.116,.468),(.149,.501),(.097,.544),(.139,.605)],24,whirl=.037)
    ring(e,(0,.522,0),.132,.013,n=20)
    for i in range(8):
        a=i*pi/4.
        h=.706-.018*(i%2)
        x,z=.195*cos(a),.195*sin(a)
        wire(m,[(.108*cos(a),.537,.108*sin(a)),(.155*cos(a),.618,.155*sin(a)),(x,h,z)],[.052,.05,.021],9)
        orb(e,(x,h,z),.033,n=13,l=7)
    cylinder(e,(0,.638,0),.033,.215,n=16)
    orb(m,(0,.703,0),.083,.077,.083,n=20)
    orb(g,(0,.753,0),.042,n=12,l=7)
def king(m,e,g):
    # Mouth of the harbour bell points to the water, key suspended above.
    profile(m,(0,0,0),[(.041,.419),(.117,.468),(.188,.513),(.202,.537),
            (.199,.566),(.166,.586),(.134,.693),(.088,.738),(.042,.756)],24)
    for h,r in [(.572,.193),(.526,.198),(.686,.133)]:
        ring(e,(0,h,0),r,.011,n=24)
    for i in range(8):
        a=i*pi/4
        x,z=.189*cos(a),.189*sin(a)
        orb(e,(x,.538,z),.018,n=10,l=6)
        wire(e,[(x*.87,.596,z*.87),(x*.692,.683,z*.692)],.008)
    rod(e,(0,.702,0),(0,.812,0),.032,n=9)
    block(e,(0,.822,0),(.297,.074,.091),.009)
    block(e,(0,.822,0),(.072,.04,.242),.007)
    block(e,(0,.823,0),(.074,.197,.091),.01)
    block(g,(0,.822,.037),(.058,.058,.031),.01,turn(z=pi/4))
def pawn(m,e,g):
    profile(m,(0,0,0),[(.052,.174),(.092,.215),(.112,.251),(.089,.286)],20)
    ring(e,(0,.221,0),.101,.011,n=18)
    orb(m,(0,.361,0),.114,.119,.114,n=24)
    ring(e,(0,.311,0),.107,.008,n=18)
    orb(g,(0,.375,.11),.015,n=8,l=6)
def beacon(name,core):
    part(name,(-1.8,.02,-1.451) if core else (1.8,.02,-1.451),'Shoal')
    profile('sea',(0,0,0),[(.11,0),(.142,.023),(.092,.057),(.072,.108),(.08,.153),
                     (.121,.19),(.119,.222)],6,phase=pi/6,smooth=False)
    ring('chrome',(0,.215,0),.115,.008,n=6)
    cylinder('moon' if core else 'slip',(0,.319,0),.066,.183,n=6)
    for i in range(6):
        a=i*pi/3
        rod('iron',(.087*cos(a),.207,.087*sin(a)),(.067*cos(a),.42,.067*sin(a)),.008,n=6)
    profile('obsidian',(0,0,0),[(.08,.416),(.16,.398),(.132,.432),(.044,.462),(.024,.492)],6,smooth=False)
    ring('chrome',(0,.414,0),.143,.009,n=6)
    orb('silver',(0,.508,0),.029,n=12,l=6)
def build():
    for side in ('Bone','Onyx'):
        for k,model in enumerate([pawn,horse,bishop,tower,queen,king],1):
            m,e,g=('whalebone','deepVerdigris','oldKey') if side=='Bone' else ('pitchstone','fogSilver','oldKey')
            part('Ferry'+side+str(k),((k-3.5)*.58,0,.5 if side=='Bone' else -.5),'Ferry')
            hull(k,m,e,[.164,.201,.194,.202,.209,.215][k-1])
            model(m,e,g)
    beacon("FerryLamp",True)
    beacon("FerryWake",False)
