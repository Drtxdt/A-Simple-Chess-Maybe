"""The two maps and the petition carried through either path."""
from carve import *
from cast import carve
from kitchen import lantern

def sextant(p,r,brass='brass',paper='paper'):
    x,y,z=p
    disc('oak',p,r,.046,n=48)
    disc(paper,(x,y,z+.037),r*.932,.036,n=48)
    for d,k in ((1.,.034),(.868,.012),(.654,.012),(.214,.015)):
        ring(brass,(x,y,z+.064),d*r,r*k,turn(pi/2),n=52)
    for j in range(48):
        a=tau*j/48
        h=.762 if j%4 else .677
        rod('tea',(x+h*r*cos(a),y+h*r*sin(a),z+.066),(x+.869*r*cos(a),y+.869*r*sin(a),z+.066),.007*r,n=5)
    for j in range(8):
        a=tau*j/8
        rod('brick' if j==2 else brass,(x,y,z+.071),(x+.65*r*cos(a),y+.65*r*sin(a),z+.09),.101*r,r2=.001,n=4)
    disc('gold',(x,y,z+.095),.086*r,.029)
def chart():
    part('SurveyWall',(0,0,0),'Map')
    block('midnight',(0,0,-5.),(22.,18.,.56))
    for i in range(-10,11):
        block('oak',(i*.51,1.4,-4.68),(.49,5.,.114))
        block('tea',(i*.51,1.4,-4.614),(.456,4.92,.038))
    for s in (-1,1):
        block('cloth',(s*1.81,1.08,-3.89),(3.56,2.83,.035))
        for h in (-.39,2.537):
            rod('pear',(s*.03,h,-3.911),(s*3.711,h,-3.911),.083)
        for i in range(17):
            block('curry',(s*(.108+i*.204),1.07,-3.869),(.005,2.68,.002))
        for j in range(13):
            block('curry',(s*1.82,-.188+j*.213,-3.862),(3.38,.006,.005))
        for k in range(11):
            x=rng.uniform(.17,3.29)
            y=rng.uniform(-.06,2.21)
            for q in range(3):
                a=rng.uniform(.07,.19)
                drift=q*.083
                wire('rope',[(s*(x+drift-a),y,-3.836),(s*(x+drift),y+a,-3.837),
                    (s*(x+drift+a),y,-3.831)],.012)
        wire('turquoise',[(s*(.087+j*.08),.991+.481*sin(.211*j)+.21*cos(.69*j),-3.823)
                for j in range(42)],.046)
        for i in range(7):
            x=.316+i*.47
            disc('brick',(s*x,.992+.481*sin(.211*i*6)+.21*cos(.69*i*6),-3.748),.059)
        lantern((s*3.173,1.181,-2.933),.87)
    sextant((1.771,1.285,-3.778),.723)
    sextant((-1.863,.42,-3.794),.42)
    part("FieldChart",(0,.14,0),"Map")
    block("paper",(.151,0,0),(.302,.01,.853))
    for j in range(6): block("curry",(.024+j*.046,.006,0),(.003,.004,.814))
    for j in range(11): block("curry",(.151,.006,-.375+j*.075),(.288,.004,.003))
    wire('teal',[(.135+.093*sin(.46*i),.012,-.374+.031*i) for i in range(25)],.012)
    for j in range(3):
        cylinder('red',(.135+.093*sin(.46*(j*9+2)),.014,-.374+.031*(j*9+2)),.018,.008,n=9)
    for z in (-.427,.427): rod('pear',(0.,0,z),(.31,0,z),.014,n=10)
    for j in range(6): block("curry",(.024+j*.046,-.006,0),(.003,.004,.814))
    for j in range(11): block("curry",(.151,-.006,-.375+j*.075),(.288,.004,.003))
    wire('brick',[(.154+.059*cos(.57*i),-.012,-.374+.031*i) for i in range(25)],.012)
    for j in range(3):
        cylinder('teal',(.154+.059*cos(.57*(j*9+2)),-.014,-.374+.031*(j*9+2)),.018,.008,n=9)
    part('MapLamp',(1.32,.088,.29),'Map')
    profile('brass',(0,0,0),[(0,0),(.139,0),(.148,.017),(.084,.049),(.037,.068),
        (.028,.197),(.089,.21),(.103,.235)],25)
    orb('lamp',(0,.317,0),.093,.135,.093,n=16)
    ring('gold',(0,.307,0),.155,.02,turn(pi/2),aspect=1.29,n=21)
    part('Crease',(0,.142,0),'Map')
    block('copper',(0,0,0),(.015,.007,2.047),.003)
    for k in range(15):
        cylinder('bright',(0,.004,-.922+.13*k),.011,.009,n=8)
    for m,r in [('Inlet','day'),('Outlet','dawn')]:
        part(m,(0,.144,0),'Map')
        block('tea',(0,0,0),(.142,.009,.083),.003)
        block(r,(0,.004,0),(.131,.007,.064),.003)
        wire('tea',[(-.015,.011,-.023),(.026,.011,0),(-.014,.011,.023)],.006)

def ferry():
    part('Quay',(0,0,0),'River')
    block('teal',(0,.54,-6.42),(18.,7.,.124))
    for i in range(42):
        x=-6+i*.324
        h=.762+1.01*sin(x*1.92)+rng.uniform(-.49,.35)
        profile('grass' if i%3 else 'lake',(x,0,-5.651),
               [(.63,-1.),(.471,h*.6+.007),(.12,h+.496)],7,smooth=False)
    disc('moon',(-1.952,1.443,-5.2),.664,.124,n=64)
    for i in range(-7,8):
        x=i*.42
        h=.846-.148*x*x
        block('tea',(x,h,-3.941),(.468,.147,.482),.037,turn(z=-.293*x))
        rod('pear',(x,h,-3.67),(x,h+.416,-3.67),.037,n=8)
        orb('gold',(x,h+.418,-3.67),.054,n=8,l=5)
    wire('mahogany',[(.42*i,1.159-.148*(i*.42)**2,-3.67) for i in range(-7,8)],.043)
    block('turquoise',(0,-.189,-2.891),(21,.08,15.))
    for i in range(108):
        x=rng.uniform(-4.21,4.21)
        z=rng.uniform(-4.044,.462)
        block('mint' if i%3 else 'delft',(x,-.149,z),(rng.uniform(.09,.368),.008,.012))
    for side in (-1,1):
        for j in range(3):
            x=side*(1.75+j*.765)
            rod('tea',(x,-.21,-1.21),(x,.796,-1.26),.071)
            for q in range(3): ring('pine',(x,.459+.061*q,-1.23),.069,.018,n=16)
            if j==0:
                lantern((x*1.14,1.387,-2.049),.97)
            for k in range(4):
                z=-1.96-.193*k
                rod('chive',(x,.012,z),(x+k*.092,1.71+.123*k,z),.019,n=7)
                for l in range(5):
                    orb('moss',(x+k*.09+(-1)**l*.095,.661+.268*l,z),
                        .133,.036,.064,turn(z=(-1)**l*.561),n=10,l=5)
    for key,shade in [('MoonStone','glaze'),('DeepStone','ink')]:
        part(key,(1.31,.08,.046),'River')
        orb(shade,(0,.033,0),.105,.038,.105,n=24,l=10)
        ring('chrome' if shade=='ink' else 'teal',(0,.036,0),.104,.004,n=22,k=5)
    part("BasketStone",(-1.313,.08,.092),"River")
    profile('pear',(0,0,0),[(.058,0),(.113,.006),(.164,.086),(.159,.144),(.146,.147),(.113,.043),(0,.027)],26)
    ring('gold',(0,.143,0),.155,.009,n=24)
    part('ReedMark',(0,.133,0),'River')
    for s in (-1,1):
        for t in (-1,1):
            wire('day',[(s*.045,.002,t*.108),(s*.109,.002,t*.108),(s*.109,.002,t*.045)],.004,n=6)

def works():
    part('Foundry',(0,0,0),'City')
    block('ink',(0,.528,-5.),(20.,17.,.122))
    for s in (-1,1):
        for h in range(24):
            x=rng.uniform(1.,4.7)
            height=rng.uniform(.04,.483)
            block('iron' if h%2 else 'dark',(s*x,1.,-4.359),(.128,4.182,.27))
            block('brick',(s*(x+.093),height,-4.332),(.011,4.31,.12))
        x=s*1.839
        block('tea',(x,.876,-3.887),(1.047,2.74,.42),.048)
        block('darkgold',(x,1.062,-3.651),(.907,1.728,.062),.016)
        block('fire',(x,1.052,-3.614),(.629,1.391,.021),.009)
        for j in range(-2,3): block('iron',(x+j*.121,1.059,-3.56),(.046,1.43,.043))
        for j in range(5): block('copper',(x,.308+.349*j,-3.512),(.986,.054,.058))
        for j in range(3):
            rod('slate',(s*(2.833+j*.326),-.32,-3.17),(s*(2.833+j*.326),3.23,-3.17),.128)
            for q in range(5):
                ring('copper',(s*(2.833+j*.326),.127+q*.571,-3.17),.136,.029,n=14)
        for i in range(8):
            block('tea',(s*(.93+i*.342),-.034,-2.816),(.318,.272,.629))
        block('fire',(s*2.,-.137,-2.334),(2.27,.124,.107))
    part('Wall',(0,.142,0),'City')
    block('iron',(0,.068,0),(.225,.136,.157),.013)
    for y in (0.,.083): block('copper',(0,y+.009,0),(.233,.027,.169),.009)
    for x in (-.077,0,.077):
        block('rust',(x,.146,.0),(.063,.062,.148),.008)
        block('copper',(x,.173,0),(.071,.012,.156),.005)
        disc('gold',(x,.054,.084),.012,.012,n=8)
    part('WallWax',(0,.131,0),'City')
    for s in (-1,1):
        block('copper',(0,0,s*.084),(.213,.008,.013),.003)
        block('copper',(s*.106,0,0),(.014,.008,.184),.005)
    for j in range(-1,2):
        block('dawn',(j*.065,.001,.0),(.036,.008,.091),.003,turn(y=.173))
    part('Tongs',(-1.33,.095,0),'City')
    for s in (-1,1):
        rod('slate',(s*.069,0,.29),(-s*.081,0,-.155),.019)
        rod('brass',(s*.074,0,.326),(s*.049,0,.193),.025)
        arc('copper',(0,.013,-.207),.087,.054,0,pi,.018)
    cylinder('gold',(0,.032,.041),.031,.045,n=12)
    part('Metal',(0,.45,0),'City')
    profile('lamp',(0,0,0),[(.008,0),(.015,.212),(.026,.601),(.041,.957)],10,whirl=.053)
    orb('dawn',(0,.957,0),.046,.058,.046,n=14,l=7)
    for j in range(7):
        orb("fire",(.039*sin(9*j),.156*j,.039*cos(9*j)),.008,.024,.008,n=8,l=4)

def standard():
    part('Regiment',(0,0,0),'Names')
    block('storm',(0,.832,-5.71),(23.,17.,.12))
    for s in (-1,1):
        for j in range(4):
            x=s*(1.076+.784*j)
            h=2.417-.168*j
            rod('oak',(x,-.152,-3.72),(x,h+.291,-3.72),.039,n=12)
            rod('brass',(x-.342,h,-3.72),(x+.342,h,-3.72),.029,n=12)
            orb('gold',(x,h+.056,-3.729),.061,.134,.061,n=13,l=6)
            rows=[]
            for k in range(18):
                row=[]
                for l in range(8):
                    q=(l-3.5)/7
                    y=h-.124*k
                    row.append((x+q*.594,y-abs(q)*.212*(k/17)**4,-3.709+.017*sin(1.86*l+k*.38)))
                rows.append(row)
            grid('wine' if j%2==0 else 'oxblood',rows,closed=False)
            for sign in (-1,1):
                block('ginger',(x+sign*.251,h-1.051,-3.667),(.027,2.127,.024))
            disc('copper',(x,h-.426,-3.627),.181)
            ring('gold',(x,h-.426,-3.583),.155,.014,turn(pi/2),n=24)
            star('salt',(x,h-.426,-3.552),.141,4+j)
            lantern((x,.953-j*.199,-3.219),.565)
    for x in (-2.52,2.52):
        rod('walnut',(x,-.7,-2.31),(x,2.537,-2.31),.111)
        for h in (-.115,.135,1.817): ring('brass',(x,h,-2.31),.143,.013,n=18)
    part('Token',(0,.107,0),'Names')
    block('oak',(0,0,0),(.18,.032,.131),.009)
    block('pear',(0,.018,0),(.163,.009,.117),.004)
    ring('brass',(.05,.023,0),.027,.004,n=17)
    part('Rivet',(0,.108,0),'Names')
    cylinder('gold',(0,.006,0),.013,.013,n=10)
    part('InkMark',(0,.108,0),'Names')
    block('oil',(0,.011,0),(.069,.013,.094),.003)
    star('tea',(0,.021,0),.022,5)

def build():
    for key in ('Surveyor','Pilot','Founder','Recruit'):
        carve(key)
    chart()
    ferry()
    works()
    standard()
