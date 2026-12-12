"""The press and the mooring. Vertex density is reserved for the tear edge."""
from carve import *

def writ():
    for s in (-1,1):
        key='Deckle' if s<0 else 'CarbonBlue'
        paper='hemp' if s<0 else 'indigoSheet'
        mark='inknut' if s<0 else 'bleed'
        part(key,(.137*s,.128,0),'Folio')
        # Shared cutting die. Tune the fold to be faint until pulled.
        def point(u,v,top):
            spine=(1.-u)**4
            x=s*(-.137+.271*u)+spine*(.002*sin(98*v)+.0011*sin(623*v))
            z=-.212+.424*v+.00091*cos(19*u+33*v)
            y=top*.006+.002*spine+.00065*sin(31*v)*sin(25*u)
            return V((x,y,z))
        steps=[.0,.011,.025,.044,.072,.111,.143,.188,.216,.251,.274,.31,.42,.6,.73,.86,.947,.978,1.]
        levels=[i/44 for i in range(45)]
        for top in (-1,1):
            grid(paper,[[point(u,v,top) for u in steps] for v in levels],False,flip=(top!=s))
        for u in (0.,1.):
            grid('fiber',[[point(u,v,k) for k in (-1,1)] for v in levels],False)
        for v in (.0,1.):
            grid('fiber',[[point(u,v,k) for k in (-1,1)] for u in steps],False)
        for j in range(22):
            q=j/22+.012
            a=point(0,q,1)
            b=point(.012,q+.017,1)
            wire('rag' if j%2 else 'jute',[a,b,b+V((-.005*s,.002,.001))],.0017,n=5)
        for j in (-1,1):
            wire(mark,[V((j*.112,.009,.18*i/13)) for i in range(-13,14)],.0027,n=7)
            wire(mark,[V((.113*i/13,.009,.18*j)) for i in range(-13,14)],.0024,n=7)
        for j in range(4):
            block(mark,(-.013,.009,.048+.027*j),(.127-.016*j,.0028,.006),.001)
        for r in (.071,.079): ring(mark,(0,.009,-.073),r,.0029,n=40)
        cylinder('stamp' if s<0 else 'bleed',(.061,.012,.124),.032,.008,n=9)
        for j in range(6):
            a=tau*j/6
            orb('stamp' if s<0 else 'bleed',(.061+.03*cos(a),.012,.124+.03*sin(a)),.005,.002,.005,n=7,l=4)
        # A little relief, distinct even in a monochrome sample.
        for i in range(1 if s<0 else 2):
            block('fiber' if s<0 else 'indigoSheet',(.054+.014*i,.0167,.124),(.006,.002,.022),.001)
        for i in range(6):
            z=.061+.011*i
            wire(mark,[(-.097,.01,z),(-.085,.01,z)],.0013,5)

def glove():
    # Flaccid five-finger kid glove with an empty cuff, raised seams and a stud.
    part('TossedGlove',(.0,.115,.0),'Mooring')
    rot=turn(pi/2)
    profile('gloveKid',(0,.029,0),[(.066,-.097,.024),(.096,-.093,.032),
        (.093,-.068,.025),(.087,-.023,.022),(.114,.029,.029),(.108,.074,.025),(.084,.091,.021)],25,rot,whirl=.039,caps=False)
    profile('ink',(0,.029,0),[(.078,-.092,.023),(.078,-.035,.018),(.006,-.022,.008)],26,rot,caps=False)
    ring('oxidized',(0,.029,-.094),.091,.006,rot,.32,n=26)
    ring('nickel',(0,.029,-.065),.088,.0041,rot,.28,n=26)
    for j in range(4):
        x=(j-1.5)*.048
        z=[.207,.219,.206,.173][j]
        path=[(x,.028,.061),(x*1.13,.028,.087),(x*1.234,.023,z-.043),(x*1.357,.022,z-.016),(x*1.368,.021,z)]
        wire('gloveKid',path,[.024,.024,.021,.019,.006],13)
        wire('nickel',[(a+.003,b+.0185,c) for a,b,c in path[:-1]],.0026)
        for i in range(6):
            v=i/6
            wire('mothGrey',[(.746*x,.053,-.037+v*.099),(.746*x,.053,-.027+v*.099)],.00198)
    wire('gloveKid',[(-.082,.03,.004),(-.117,.037,.038),(-.142,.026,.081),(-.144,.024,.106)], [.031,.029,.023,.016],13)
    wire('nickel',[(-.094,.053,.007),(-.133,.047,.056),(-.143,.044,.089)],.003)
    cylinder('coin',(.027,.059,-.061),.014,.009,n=13)
    block('oxidized',(.0,.055,-.062),(.104,.009,.019),.004)

def dock():
    part('Mooring',(0,.0,.0),'Mooring')
    # One shallow tide through two openings. Keep the negative space around
    # the sleeves. The rear wall belongs to the quay rather than the throne.
    block('night',(0,.0,-5.159),(21.,17.,.092))
    for s in (-1,1):
        block('wetsleeve',(s*3.996,.0,-4.291),(2.671,8.,.3))
        block('silt',(s*2.887,.0,-4.097),(.363,8.,.271))
        for x in (1.95,2.238,2.712):
            rod('duck',(s*x,-1.0,-4.097),(s*x,4.118,-4.097),.032,n=9)
        for y in (.17,.23):
            block('fog',(s*2.907,y,-4.258),(1.981,.047,.094))
        # Stitching along the tide recedes into the back of the hall.
        for i in range(7):
            z=-4.417+i*.009
            path=[]
            for j in range(26):
                x=s*(.758+j*.088)
                path.append((x,.291+.037*i+.039*sin(2.3*x+i*.409)+.013*cos(17*x+i*.742),z))
            wire('mothGrey' if i in [0,5] else 'indigo',path,.0057 if i in (2,6) else .0038,n=5)
        for i in range(4):
            y=.604+i*.348
            disc('oxidized',(s*2.73,y,-3.932),.028,.013,n=9)
        rod('oxidized',(s*2.195,1.39,-3.652),(s*2.195,4.,-3.652),.009,n=8)
        cylinder('silt',(s*2.195,1.31,-3.652),.089,.106,n=10)
        cylinder('moon',(s*2.195,1.186,-3.652),.072,.149,n=10)
        ring('nickel',(s*2.195,1.102,-3.652),.083,.008,n=18)
    block('duck',(0,-1.0,-4.317),(8.072,2.107,.292))

def build():
    writ()
    glove()
    dock()
