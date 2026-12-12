"""The white seat, the joint rota, the unadorned table and the walk out."""
from carve import *
from cast import carve
from kitchen import lantern

def coronation():
    part('Fanfare',(0,0,0),'Court')
    block('midnight',(0,1.,-5.8),(27.,13.,.237))
    for j in range(44):
        a=(j+.5)*pi/44
        x,y=cos(a),sin(a)
        rod('brass' if j%2 else 'tarnish',(.7*x,.7*y-.421,-3.991),
            (3.916*x,3.916*y-.421,-3.991),.026 if j%2 else .068,n=9)
        if j%2:
            block('gold',(2.144*x,2.144*y-.421,-3.983),(.135,.136,.048),.011,turn(z=a+.786))
        else:
            block('wine',(3.111*x,3.111*y-.421,-4.104),(1.831,.341,.067),.019,turn(z=a))
    for radius,width in [(1.611,.034),(2.413,.022),(3.643,.012)]:
        arc('gold',(0,-.421,-3.918),radius,radius,0,pi,width,count=52)
    for s in (-1,1):
        x=2.841*s
        for j in range(13):
            u=x+s*.11*j
            rod('wine' if j%2 else 'oil',(u,-.931,-3.5),(u,4.,-3.5),.118,n=14)
        for j in range(4):
            arc('gold',(x+s*.74,2.371-.061*j,-3.311),.901,.601,pi,tau,.012)
        rod('brass',(x,-.968,-3.11),(x,3.,-3.11),.077)
        lantern((x,1.226,-2.832),1.127)
    part('Coronet',(.0,.114,.0),'Court')
    profile('gold',(0,0,0),[(.141,.0),(.171,.008),(.168,.051),(.15,.063),(.139,.069),(.132,.009)],20,smooth=False)
    for j in range(8):
        a=j*tau/8
        x,z=.151*cos(a),.151*sin(a)
        profile('gold',(x,.051,z),[(.04,0),(.057,.047),(.021,.091)],6,smooth=False)
        orb('red',(x,.136,z),.022,n=9,l=6)
    ring('wine',(0,.026,0),.168,.013,n=19)
    part('KingIndent',(0,.122,.0),'Court')
    for r in (.085,.057): ring('darkgold',(0,.001,0),r,.004,n=22)
    for a in [0,pi*.5]:
        block('walnut',(0,.001,0),(.081,.003,.011),.007,turn(y=a))
    part('InviteSlip',(0,.121,0),'Court')
    block('paper',(0,.001,0),(.225,.005,.18),.004)
    for s in [-1,1]: block('teal',(0,.004,.071*s),(.192,.002,.003))
    block('gold',(.084,.007,.059),(.047,.004,.046))
    block('brick',(.084,.009,.059),(.029,.004,.028))
    part('Signature',(0,.124,0),'Court')
    wire('slateblue',[(-.046,.011,.042),(-.012,.011,-.034),(-.017,.011,.044),(.024,.011,-.039),(.022,.011,.062)],.006)
    wire('slateblue',[(-.061,.01,.023),(.051,.01,-.016)],.005)

def hands():
    fabrics=['chive','cobalt','oil','storm','cloth','midnight','wine','peacock','ink']
    skin=['ivory','ocher','brownskin','flax','skin','cheek','maple','toffee','ink']
    rings=['brass','tarnish','silver','chrome','copper','gold','jade','sand','gold']
    for j in range(9):
        cloth=fabrics[j]
        flesh=skin[j]
        trim=rings[j]
        wide=.094+.012*sin(2.72*j)
        part('Signer'+str(j),(0,.18,0),'Hands')
        orb(flesh,(0,.0,.064),wide,.058,.114,n=18,l=10)
        orb(flesh,(0,.0,-.011),.081,.061,.087,n=15,l=8)
        for n in range(4):
            x=(n-1.5)*wide*.486
            reach=.237+.016*cos(n-1.)+.011*sin(j*1.314)
            tip=(x*1.04,-.063,reach)
            mid=(x*1.03,-.011,reach-.068)
            rod(flesh,(x,0,.116),mid,.022,n=9)
            rod(flesh,mid,tip,.022,r2=.017,n=10)
            orb(flesh,tip,.017,n=9,l=6)
            orb(flesh,mid,.021,n=8,l=5)
            if j==8:
                wire('gold',[(x,.023,.096),(x*1.031,.009,reach-.067),(x*1.04,-.048,reach)],.003,n=6)
            elif j%4==n: ring(trim,(x,-.008,.151),.022,.005,turn(pi*.5),n=11)
        wire(flesh,[(wide*.671,.004,.051),(wide*1.152,.0,.12),(wide*.884,-.046,.169)],[.037,.028,.024])
        orb(flesh,(wide*.886,-.044,.171),.024,n=9,l=6)
        if j==8:
            cylinder('brass',(-.037,.058,.094),.031,.016,n=8)
            cylinder('red',(-.037,.067,.094),.024,.011,n=8)
        part('Cuff'+str(j),(0,.19,-.44),'Hands')
        profile(cloth,(0,0,0),[(.168,.0),(.164,.271),(.143,.471),(.121,.511),(.109,.577),(.093,.608)],19,whirl=.042)
        for h in ([.45,.507,.557] if not j%2 else [.514,.558]):
            ring(trim,(0,h,0),.147 if h<.51 else .126,.009,n=19)
        if j%3==0:
            profile(trim,(0,.398,0),[(.145,0),(.158,.034),(.158,.064),(.142,.078)],18,smooth=False)
        else:
            for n in range(8):
                a=n*tau/8
                orb(trim,(.134*cos(a),.503,.134*sin(a)),.014,n=8,l=6)
    part('Rota',(0,.14,.0),'Hands')
    block('paper',(0,.01,0),(1.123,.023,.678),.018)
    for s in [-1,1]:
        block('slateblue',(s*.521,.026,0),(.006,.006,.606))
        block('slateblue',(0,.026,s*.305),(1.055,.006,.006))
    for s in [-1,1]:
        block('slateblue',(s*.173,.026,0),(.004,.006,.606))
        block('slateblue',(0,.026,s*.102),(1.041,.006,.004))
    part('Rest',(0,.154,0),'Hands')
    for s in (-1,1):
        block('delft',(s*.087,.004,0),(.012,.006,.092 if s<0 else .056))
    block('delft',(0,.003,.007),(.189,.006,.009))
    block('delft',(.021,.003,-.012),(.134,.006,.027))
    orb('delft',(-.062,.003,-.021),.019,.005,.021,n=12,l=6)
    part('PalmInk',(0,.147,0),'Hands')
    orb('oil',(0,.0,.013),.041,.004,.038,n=13,l=7)
    for i in range(4):
        orb('oil',((i-1.5)*.022,0,-.035-.014*sin(i)),.008,.004,.021,n=9,l=6)
    orb('oil',(.047,0,-.002),.009,.004,.021,turn(y=.39),n=11,l=7)

def town():
    part('Garrison',(0,0,0),'Hall')
    block('tile',(0,.0,-5.433),(23.,21.,.181))
    disc('dawn',(0,1.547,-4.748),.796,.072,n=42)
    for i in range(17):
        x=i*.509-4.071
        h=.673+.491*sin(i*3.821)
        block('midnight',(x,h-.755,-4.471),(.521,1.732,.314))
        for y in (-.51,-.241,.028,.297):
            block('lamp',(x,h-.487+y,-4.301),(.111,.113,.027))
    for i in range(8):
        x=(i-3.5)*.743
        shade=['oak','walnut','tea'][i%3]
        z=-2.497-.117*abs(i-3.5)
        block(shade,(x,.418,z),(.671,1.514,.141),.037)
        block('darkgold',(x,.722,z+.079),(.597,.732,.054),.021)
        block('tea',(x,.719,z+.115),(.571,.702,.012))
        block('paper',(x,.718,z+.135),(.479,.608,.019))
        for j in range(i+1):
            block('ink',(x-.146+.096*(j%4),.783-.174*(j//4),z+.147),(.042,.121,.009),.005)
        block('oil',(x+.161,.501,z+.15),(.069,.069,.011))
        lantern((x,1.671,z),.598)
        rod('tea',(x,1.892,z),(x,3.2,z),.014,n=8)
    part('PaleHall',(0,0,0),'Dining')
    block('night',(0,.0,-4.735),(21.,13.,.161))
    for i in range(29):
        x=(i-14)*.314
        block('pear' if i%2 else 'oak',(x,.611,-4.377),(.309,4.514,.084),.016)
    for s in [-1,1]:
        x=s*2.073
        block('teal',(x,1.133,-3.892),(2.078,2.721,.107),.017)
        block('tile2',(x,1.113,-3.814),(1.918,2.594,.054),.017)
        for i in range(7):
            y=.189+i*.062
            wire('mint' if i%2 else 'teal',[(x-1.+j*.052,y+.039*sin(j*.56+i*.417),-3.771) for j in range(39)],.009,n=5)
        for a in range(3):
            rod('oak',(x+(a-1)*.796,-.097,-3.692),(x+(a-1)*.796,2.632,-3.692),.044,n=9)
        for h in [.112,1.911,2.241]:
            rod('pine',(x-.974,h,-3.692),(x+.974,h,-3.692),.034,n=9)
        lantern((x,1.194,-2.883),.752)
    for i in range(5):
        j=i*.072
        arc('gold',(0,1.012,-3.491),.517+j,.517+j,0,tau,.011,count=36)

def threshold():
    part('Threshold',(0,0,0),'Steps')
    block('night',(0,.871,-6.3),(18.,9.,.137))
    for i in range(27):
        z=(i-14)*.237
        block('oak' if i%3==0 else 'tea',(0,-.048,z),(4.,.091,.232),.007)
        for s in [-1,1]:
            cylinder('brass',(s*.827,-.006,z),.013,.011,n=8,b=.003)
    block('pear',(0,.011,-.41),(3.14,.042,.163),.018)
    block('brass',(0,.026,-.399),(3.,.014,.027))
    for s in [-1,1]:
        block('oak',(s*.914,1.217,-.573),(.431,2.436,.613),.026)
        block('brass',(s*.911,.092,-.573),(.462,.196,.647),.027)
        lantern((s*.812,.224,-1.895),.469)
        for j in range(4):
            x=s*(1.42+.231*j)
            rod('oak',(x,.0,-2.969),(x,2.977,-2.969),.098,n=11)
    part('Fatigues',(0,.5,.0),'Steps')
    profile('storm',(0,.402,-.074),[(.109,0),(.149,.153),(.127,.329),(.154,.56),(.17,.841)],19,whirl=.053)
    ring('copper',(0,.503,-.074),.133,.012,n=18)
    part('Trouser',(0,.4,.0),'Steps')
    profile('chive',(0,.483,-.071),[(.13,0),(.144,.112),(.162,.251),(.171,.503)],19,whirl=.051)
    part('ShadeStep',(0,0,0),'Steps')
    orb('walnut',(0,.006,.039),.122,.005,.211,n=19,l=6)
    part('Glove',(0,.104,.0),'Dining')
    orb('ink',(0,.026,0),.099,.029,.117,n=13,l=7)
    for i in range(4):
        x=(i-1.5)*.047
        wire('ink',[(x,.026,.071),(x*1.177,.022,.175+.041*sin(i))],.023,n=8)
        wire('chrome',[(x,.045,.069),(x*1.177,.043,.172+.041*sin(i))],.004,n=6)
    wire('ink',[(-.042,.026,.018),(-.105,.027,.074),(-.115,.022,.13)],.027,n=9)
    block('chrome',(0,.022,-.064),(.181,.046,.017),.009)

def build():
    for key in ('King','Witness','Guest'): carve(key)
    coronation()
    hands()
    town()
    threshold()
