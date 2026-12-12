"""Hand-shaped pearwood cook, bamboo vault, slate hearth and meal for two."""
from carve import *

def cook():
    part('ChenApron',(0,0,-1.69),'Chen')
    profile('peacock',(0,0,0),[(.58,-.16,.31),(.54,.33,.30),(.55,.73,.34),
            (.61,1.03,.32),(.61,1.13,.30),(.56,1.21,.28),(.32,1.307,.213),(.19,1.31,.18)],52,whirl=.018)
    cylinder('shade',(0,1.34,0),.182,.36,.19)
    # Apron with three bands, folded pocket and embroidered rice sprig.
    profile('salt',(0,0,.16),[(.443,.16,.297),(.493,.5,.272),(.385,.675,.275),
            (.328,.95,.281),(.255,1.096,.247),(.267,1.113,.247)],48,whirl=.015)
    for h,rx,rz in [(.584,.465,.28),(.61,.448,.28),(1.085,.267,.25)]:
        ring('oil',(0,h,.161),rx,.012,aspect=rz/rx)
    for s in (-1,1):
        wire('salt',[(s*.244,1.08,.322),(s*.247,1.19,.264),(s*.211,1.302,.131),(s*.138,1.337,.063)],.048)
        disc('gold',(s*.224,1.125,.297),.036)
        block('denim',(s*.265,.813,.321),(.037,.468,.022),.005,turn(.019,s*.45,-s*.226))
    wire('curry',[(.05,.664,.45),(-.013,.823,.451),(-.087,.966,.42)],.009)
    for j in range(5):
        for s in (-1,1):
            orb('saffron' if j%2 else 'ginger',(.009-j*.024+s*.048,.768+.049*j,.449-.005*j),
                .044,.018,.014,turn(z=s*.66+.19),12,6)
    for j in range(2):
        ring('brass',(0,1.327+j*.025,0),.19,.009)
    part('ChenHead',(0,1.655,-1.675),'Chen')
    profile('cheek',(0,0,.008),[(.072,-.31,.06,0,.054),(.18,-.291,.167,0,.056),
            (.286,-.25,.264,0,.042),(.367,-.168,.329,0,.018),(.397,-.09,.363),
            (.39,.026,.354),(.373,.172,.335),(.315,.293,.279),(.164,.364,.14),(.04,.381,.038)],40)
    orb('shade',(0,-.286,.082),.118,.039,.112)
    # Carved curls, tied bandana. Twin ends are angled independently.
    orb('walnut',(0,.093,-.157),.428,.351,.315,n=36)
    orb('char',(-.08,.24,-.404),.28,.238,.26,n=30)
    for s in (-1,1):
        orb('skin',(s*.382,-.044,.021),.082,.103,.077)
        disc('gold',(s*.419,-.066,.084),.028)
        ring('gold',(s*.421,-.125,.069),.043,.011,turn(pi/2),1.33,28)
        orb('teafoam',(s*.424,-.181,.068),.022,.028,.021)
        orb('char',(s*.299,.128,.174),.103,.235,.097,turn(.14,0,s*-.35))
        orb('ebony',(s*.196,.21,.249),.169,.091,.119,turn(.26,0,s*.41))
        orb('rose',(s*.255,-.114,.282),.083,.044,.022,turn(.09,s*.68,0))
        for i in range(3):
            disc('mahogany',(s*(.218+i*.022),-.12+(i%2)*.015,.311-(i*.015)),.006,.008,n=12)
        x=s*.151
        # Porcelain eyes, dark engraved lids, lower lash and a brass hinge.
        orb('lip',(x,-.042,.333),.091,.077,.038,turn(.12,s*.35,s*.07))
        orb('white',(x,-.037,.343),.082,.068,.047,turn(0,s*.26,s*.05))
        orb('blackeye',(x-s*.017,-.047,.383),.049,.057,.022)
        orb('iris',(x-s*.017,-.052,.40),.043,.043,.014)
        orb('ink',(x-s*.017,-.046,.411),.028,.039,.008)
        orb('hot',(x-.018-s*.017,-.025,.419),.010,.011,.006,n=12,l=6)
        wire('ebony',[(s*.072,-.04,.38),(s*.104,.014,.391),(s*.151,.031,.386),
                    (s*.205,.018,.361),(s*.252,-.008,.328)],[.009,.014,.016,.015,.008])
        wire('char',[(s*.069,.101,.36),(s*.144,.117,.351),(s*.215,.093,.316),(s*.26,.062,.285)],
             [.018,.02,.016,.006])
        wire('shade',[(s*.235,-.07,.314),(s*.263,-.064,.305),(s*.284,-.066,.28)],.004)
        wire('shade',[(s*.062,-.164,.353),(s*.107,-.208,.329),(s*.14,-.208,.319)],.005)
    orb('nose',(0,-.078,.383),.058,.080,.07)
    orb('skin',(0,-.119,.389),.073,.041,.055)
    for s in (-1,1):
        orb('shade',(s*.031,-.136,.424),.011,.006,.011,n=12,l=7)
    arc('lip',(0,-.154,.35),.11,.04,pi*1.08,pi*1.99,.010)
    orb('rose',(0,-.204,.341),.042,.012,.009)
    profile('oil',(0,0,-.063),[(.425,.144,.413),(.452,.196,.425),(.459,.27,.425),
        (.417,.334,.401),(.343,.38,.366),(.229,.419,.28),(.026,.456,.05)],40,turn(.124,0,.054),whirl=.018)
    ring('salt',(0,.197,-.04),.448,.016,turn(.124,0,.054),aspect=.95)
    for i in range(23):
        a=i*tau/23
        x=.451*cos(a)
        z=.418*sin(a)
        orb('ginger',(x,.241-z*.12+x*.05,z-.034),.014,.02,.014,turn(z=.35),10,7)
    for j in range(2):
        orb('red',(.385+.038*j,.312-.102*j,.03),.143,.085,.074,turn(z=.32-j*.56))
    star('milk',(.381,.246,.141),.072,5)
    mitten('Chen','peacock','chive','skin','cheek','salt')
def mitten(name,coat,band,base,palm,trim):
    # Joint meshes use +Y along the bones. Hands point toward the viewer (+Z).
    for slot in ('Upper','Fore'):
        part(name+slot,(.61,1.084,-1.619) if slot=='Upper' else (.849,.68,-1.42),name)
        if slot=='Upper':
            profile(coat,(0,0,0),[(.12,-.13),(.193,-.071),(.21,.033),(.18,.245),
                 (.187,.348),(.16,.475),(.148,.534),(.107,.564)],28,whirl=.031)
            cylinder(band,(0,.407,0),.181,.058,b=.011)
            for y in (.368,.444): ring(trim,(0,y,0),.174,.005)
        else:
            profile(coat,(0,0,0),[(.111,-.052),(.162,.004),(.168,.092),
                 (.146,.263),(.115,.357),(.091,.421),(.086,.468)],28,whirl=.037)
            profile(band,(0,0,0),[(.107,.324),(.15,.335),(.154,.369),(.147,.386),
                                (.142,.399),(.148,.411),(.134,.44),(.109,.449)],32,whirl=.049)
            for y in (.374,.425): ring(trim,(0,y,0),.149 if y<.4 else .143,.007)
            ring('gold',(0,.452,0),.091,.009)
    part(name+'Joint',(.66,.7,-1.53),name)
    orb(base,(0,0,0),.105,.106,.106,n=16,l=9)
    ring('brass',(0,0,0),.109,.007,turn(pi/2),n=20)
    part(name+'Palm',(.701,.183,-1.18),name)
    orb(base,(0,0,-.013),.082,.075,.081,n=18,l=8)
    ring('gold',(0,-.003,.004),.076,.007,turn(pi/2),aspect=.901,n=24)
    orb(palm,(0,-.004,.071),.102,.054,.1,n=20,l=9)
    for j in range(4):
        x=(j-1.5)*.047
        orb(base,(x,.004,.135),.024,.029,.025,n=10,l=6)
    part(name+'Phalanx',(.713,.179,-1.036),name)
    cylinder(palm,(0,0,.032),.023,.065,.024,rot=turn(pi/2),n=12,taper=.94,b=.007)
    orb(base,(0,.001,.065),.021,.022,.021,n=12,l=7)
    part(name+'Tip',(.713,.174,-.971),name)
    orb(palm,(0,0,.031),.021,.022,.042,n=12,l=8)
    if base in ('skin','cheek','shade'):
        orb('salt',(0,.019,.048),.014,.004,.016,n=10,l=6)
def bun(m,r,h,p,n=48):
    def ridges(q,a,j):
        q.y+=h*(.02*sin(a*7+j*.2)+.009*cos(a*15))*sin(pi*j/9)
        q.x*=1+(.004*j)*cos(7*a+j*.3)
        q.z*=1+(.005*j)*cos(7*a+j*.3)
        return q
    top=[(.63,0),(.891,.043),(.98,.172),(1,.323),(.965,.51),(.885,.716),
         (.731,.853),(.529,.945),(.291,.986),(.02,1.)]
    profile(m,p,[(w*r,t*h) for w,t in top],n,drift=ridges)
    for j in range(22 if r>.2 else 7):
        a=rng.uniform(0,tau)
        w=rng.uniform(.15,.55)
        orb('bread',(p[0]+r*w*cos(a),p[1]+h*(1.-.249*w*w),p[2]+r*w*sin(a)),r*.023,r*.013,r*.035,turn(y=a),8,4)
def bamboo(split=False):
    # Full latch, bound willow joints, layered woven lid. Both layers pivot together.
    part('Steamer' if split else 'Basket',(0,.83,0),'Kitchen')
    profile('bamboo',(0,0,0),[(0,-.19),(1.08,-.19),(1.117,-.151),(1.128,.065),(1.1,.102),(1.061,.096),(1.033,-.107),(0,-.121)],72)
    for i in range(-11,12):
        length=sqrt(1.045**2-(i*.087)**2)
        block('pear' if i%3==0 else 'pine',(i*.087,-.082,0),(.079,.032,2*length),.008)
    for i in range(48):
        a=i*pi/24
        block(['bamboo','pine','pear','pine'][i%4],(1.116*sin(a),-.035,1.116*cos(a)),(.145,.228,.03),.009,turn(0,a,0))
        if i%2==0:
            for offset in (-.012,.012):
                block('tea',(1.14*sin(a+offset),-.063,1.14*cos(a+offset)),(.013,.138,.021),.004,turn(-.07,a+offset,0))
    for h in (-.17,-.136,.043,.094):
        ring('curry' if h<.05 else 'bamboo',(0,h,0),1.124,.025,n=80)
    for s in (-1,1):
        rod('pear',(s*1.13,0,-.224),(s*1.13,.187,-.233),.045)
        ring('rope',(s*1.13,.205,-.243),.151,.025,turn(z=pi/2),n=26)
    if not split: bun('dough',.686,.52,(.221,-.026,.071),76)
    for a in (-.87,.09,.94):
        bun('flour',.232,.19,(-.616*cos(a),.009,.778*sin(a)),26)
    if split:
        part('Loaf',(.221,.804,.071),'Kitchen')
        bun('dough',.686,.52,(0,0,0),76)
        return
    part('Lid',(0,1.531,0),'Kitchen')
    profile('pear',(0,0,0),[(0,.028),(1.111,.002),(1.151,.027),(1.15,.123),(1.062,.138),(1.027,.064),(0,.063)],72)
    # A deep rim seals the basket until the whole lid is lifted.
    profile('pine',(0,0,0),[(1.09,-.416),(1.121,-.402),(1.127,.018),(1.081,.041),(1.07,-.412)],72,caps=False)
    for i in range(36):
        a=tau*i/36
        block(('pear','bamboo','pine')[i%3],(1.118*sin(a),-.188,1.118*cos(a)),(.191,.378,.028),.009,turn(y=a))
        if not i%3:
            for t in (-.031,.031):
                block('tea',(1.137*sin(a+t),-.208,1.137*cos(a+t)),(.012,.18,.027),.004,turn(y=a+t,z=.087))
    for h in (-.39,-.322,-.071,-.039):
        ring('rope' if h<-.38 else 'curry',(0,h,0),1.136,.021,n=80)
    for j in range(2):
        for i in range(-13,14):
            x=i*.076
            length=sqrt(1.056**2-x*x)
            block('pine' if j==0 else 'bamboo',(x,.071+i*.0004,.0) if not j else (0,.061,-x),
                (.064,.018,2*length) if not j else (2*length,.018,.064),.006)
    for r in (.255,.282,1.033,1.069,1.133):
        ring('curry' if r<1.12 else 'pine',(0,.124,0),r,.021,n=60)
    for s in (-1,1):
        arc('rope',(0,.119,s*.056),.192,.145,0,pi,.035)
    for j in range(17):
        t=pi*j/16
        rod('rope' if j%2 else 'tea',(.191*cos(t),.119+.146*sin(t),-.089),
            (.191*cos(t),.119+.146*sin(t),.089),.017,n=9)
    part('Bite',(.72,1.16,.349),'Kitchen')
    bun('flour',.088,.107,(0,.003,0),32)
    for i in range(6):
        a=i*pi/3
        orb('dough',(.048*cos(a),.061,.089*sin(a)),.014,.021,.014,n=8,l=5)
    part('Crumb',(.61,1.24,.36),'Kitchen')
    orb('flour',(0,0,0),.011,.008,.01,n=8,l=5)

def bowl(p,r,m,chip=False):
    x,y,z=p
    profile(m,p,[(0,0),(.43*r,.01*r),(.48*r,.13*r),(.49*r,.2*r),(.78*r,.354*r),
                 (.94*r,.58*r),(.99*r,.72*r),(r,.81*r),(.94*r,.84*r),(.77*r,.5*r),
                 (.5*r,.33*r),(0,.26*r)],40)
    ring('brass',(x,y+.078*r,z),r*.463,.006,n=32)
    ring('jade',(x,y+.667*r,z),.971*r,.012,n=34)
    if chip:
        wire('teal',[(x+.2*r,y+.81*r,z+.981*r),(x+.074*r,y+.57*r,z+.954*r),
                     (x+.159*r,y+.419*r,z+.851*r),(x+.094*r,y+.364*r,z+.791*r)],.004)
        wire('brass',[(x+.07*r,y+.574*r,z+.957*r),(x+.01*r,y+.551*r,z+.951*r),
                      (x-.118*r,y+.499*r,z+.921*r)],.003)
def meal():
    part("Parcel",(-1.317,.109,-.289),"Kitchen")
    for j in range(3):
        h=.043+j*.095
        cylinder('brick' if j==2 else 'lacquer',(0,h,0),.173,.091,b=.009)
        ring('brass',(0,h+.037,0),.169,.008)
    for s in (-1,1):
        block('tea',(s*.178,.205,0),(.026,.413,.05),.008)
        disc('gold',(s*.176,.212,.026),.009)
    rod('tea',(-.181,.409,0),(.181,.409,0),.027,n=14)
    cylinder('oil',(0,.295,0),.174,.032)
    star('gold',(0,.159,.17),.04)
    part('Soup',(1.311,.092,.11),'Kitchen')
    bowl((0,0,0),.169,'teafoam',True)
    cylinder('husk',(0,.116,0),.147,.008,n=36)
    for j in range(8):
        a=rng.uniform(0,tau)
        x,z=.097*cos(a),.097*sin(a)
        block('jade' if j%3 else 'flour',(x,.123,z),(.031,.008,.012),.001,turn(y=a))
    rod('tea',(.034,.124,.032),(.124,.202,.19),.012)
    part("Cup",(1.327,.11,-.334),"Kitchen")
    profile('teafoam',(0,0,0),[(0,0),(.056,0),(.056,.013),(.078,.026),
        (.094,.073),(.098,.142),(.105,.153),(.092,.152),(.086,.063),(.07,.046),(0,.021)],32)
    ring('gold',(0,.145,0),.099,.004)
    ring('jade',(0,.052,0),.088,.006)
    cylinder('tea',(0,.127,0),.09,.007)
    part("Wrap",(-1.316,.089,.345),"Kitchen")
    orb('denim',(0,.069,0),.181,.075,.144,n=18,l=8)
    for s in (-1,1):
        orb('peacock',(s*.043,.161,0),.068,.03,.052,turn(z=.68*s),n=14,l=8)
    wire('salt',[(-.156,.094,.05),(-.082,.137,.005),(.001,.152,0),
                 (.093,.141,-.004),(.151,.11,-.059)],.005)

def lantern(pos,size):
    x,y,z=pos
    rod('char',(x,y+.2*size,z),(x,4.46,z),.013)
    profile('lamp',pos,[(.094*size,-.37*size),(.18*size,-.31*size),(.239*size,-.22*size),
           (.262*size,0),(.239*size,.195*size),(.145*size,.302*size),(.081*size,.345*size)],24)
    for j in range(11):
        a=tau*j/11
        wire('mahogany',[(x+r*size*cos(a),y+h*size,z+r*size*sin(a)) for r,h in
            [(.094,-.37),(.18,-.31),(.239,-.22),(.262,0),(.239,.195),(.145,.302),(.081,.345)]],.009,n=5)
    for h in (-.326,.307):
        cylinder('tea',(x,y+h*size,z),.174*size,.067*size,n=18)
        ring('brass',(x,y+h*size,z),.173*size,.009,n=20)
    cylinder('oil',(x,y-.446*size,z),.043*size,.234*size,n=14)
    orb('brass',(x,y-.384*size,z),.053*size,n=10,l=6)

def hearth():
    part('Hearth',(0,0,0),'Kitchen')
    block('night',(0,1,-4.711),(15,7,.26))
    # Moon-window and tiled indigo field with raised stars at the corners.
    for i in range(-11,12):
        for j in range(-3,7):
            x,y=.445*i,.445*j
            if x*x+(y-1.31)**2<2.5: continue
            m=rng.choice(['tile','tile2','delft','tile','tile3'])
            block(m,(x,y,-4.483),(.434,.435,.136),.024)
            if (i+j)%2==0 and abs(i)<8:
                block('turquoise',(x,y,-4.413),(.087,.087,.019),.005,turn(z=.785))
                disc('gold',(x,y,-4.396),.014,.009,n=8)
    disc('midnight',(0,1.21,-4.26),1.903,.165,n=78)
    disc('grass',(0,1.21,-4.139),1.772,.125,n=78)
    for r,m,b in [(1.889,'tea',.119),(1.959,'brass',.026),(1.767,'oak',.055),(1.694,'brass',.019),
             (1.391,'oak',.044),(1.364,'bright',.008)]:
        ring(m,(0,1.21,-4.067),r,b,turn(x=pi/2),n=76)
    for h in range(36):
        a=h*tau/36
        rod('tea',(1.415*cos(a),1.21+1.415*sin(a),-4.074),(1.674*cos(a),1.21+1.674*sin(a),-4.074),.022,n=7)
        disc('gold',(1.547*cos(a),1.21+1.547*sin(a),-4.054),.019,.019,n=9)
    for j in (-1,1):
        x=j*2.1
        for p in (-3.89,-2.17,2.17,3.89):
            block('tea',(p,.488,-4.09),(.136,5.4,.24),.018)
            block('brass',(p+.037,.488,-3.961),(.016,5.4,.02),.004)
        for h in (.019,.804,1.53,2.49):
            block('pear',(j*3.75,h,-4.028),(3.14,.083,.724),.009)
            block('mahogany',(j*3.75,h-.086,-3.692),(3.131,.096,.094),.006)
            for q in range(3):
                px=j*(2.474+.54*q)
                if q==0 and h>.4:
                    for n in range(2):
                        bowl((px,h+.04+n*.11,-3.827),.219,'teafoam')
                else:
                    scale=rng.uniform(.76,1.24)
                    p=(px,h+.047,-3.916)
                    profile(rng.choice(['turquoise','teal','lake','tile','delft','brick']),p,
                            [(.02,.002),(.125,.009),(.195,.138*scale),(.196,.27*scale),(.114,.328*scale),
                             (.097,.398*scale),(.09,.44*scale)],18)
                    cylinder('oil',(px,h+.443*scale,-3.916),.134,.047,n=14)
                    ring('gold',(px,h+.42*scale,-3.916),.132,.009,n=17)
        lantern((j*1.658,1.474,-2.609),1.02)
        lantern((j*3.969,1.116,-2.918),.73)
        for k in range(4):
            px=j*(.91+.32*k)
            block('brass',(px,.32,-3.318),(.022,.514,.022))
            disc('copper',(px,.079,-3.307),.134,.041)
            disc('brass',(px,.079,-3.278),.093,.025)
    for i in range(-2,3):
        x=i*.49
        length=sqrt(1.347**2-x*x)
        block('tea',(x,1.21,-4.026),(.031,2*length,.081))
        block('tea',(0,1.21+x,-4.029),(2*length,.031,.081))
    block('tea',(0,.407,-3.516),(5.,.092,.209))
    block('char',(0,-1.08,-3.1),(16.,.16,8.))

def build():
    hearth()
    cook()
    bamboo()
    meal()
