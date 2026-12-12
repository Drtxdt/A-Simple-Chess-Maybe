"""Repertory of split-head, turned-wood visitors. Each has its own costume,
head shape, glance and hand colour. Ghosts, office and signatures are elsewhere.
"""
from carve import *
from kitchen import mitten
palette(dict(snow='ecdfb8',bark='884438',brownskin='AC5A40',ocher='bd6f4b',flax='e8b581',
             pony='2b1e29',snowhair='c0bcb0',ivory='FFCD8C',toffee='df8a5a',lid='523134',
             moss='234638',hair='281927',vein='734138',beard='513838',moustache='b8b2a7',
             maple='CE7640',slateblue='435670',curl='412135'),.6,0.,1)

# radius, chin depth, complexion, shoulders, coat, facing, thread, hair
SPECS={
    'Surveyor':(.302,.334,'flax',.482,'denim','salt','ginger','pony'),
    'Pilot':(.308,.372,'ocher',.54,'grass','curry','teafoam','beard'),
    'Founder':(.398,.401,'brownskin',.662,'rust','iron','copper','char'),
    'Recruit':(.276,.352,'skin',.446,'storm','oil','cloth','char'),
    'Broker':(.332,.288,'toffee',.529,'violet','ginger','brass','curl'),
    'Clock':(.306,.389,'flax',.447,'smalt','silver','gold','snowhair'),
    'Reader':(.293,.414,'skin',.451,'wine','storm','gold','tea'),
    'Printer':(.322,.32,'cheek',.504,'cobalt','milk','oil','hair'),
    'Child':(.345,.287,'ivory',.372,'chive','curry','ginger','pony'),
    'Elder':(.281,.371,'skin',.466,'storm','teal','brass','snowhair'),
    'King':(.355,.389,'skin',.59,'oxblood','sable','gold','moustache'),
    'Guest':(.306,.352,'ink',.584,'midnight','sea','silver','smoky'),
    'Witness':(.29,.36,'ocher',.51,'smoke','tea','copper','char')
}

def oval_frame(p,radius=.086,m='brass'):
    ring(m,p,radius,.009,turn(x=pi/2),n=26)
    ring('char',(p[0],p[1],p[2]-.01),radius,.005,turn(x=pi/2),n=26)
    arc('snow',(p[0],p[1],p[2]+.005),radius-.011,radius-.011,1.5,2.41,.004)

def torso(key,w,coat,edge,thread):
    part(key+'Coat',(0,0,-1.69),key)
    profile(coat,(0,0,0),[(.828*w,-.18,.26),(w*.829,.161,.26),(.79*w,.72,.30),
            (w*.962,1.052,.25),(w,1.143,.246),(.85*w,1.218,.223),(.24,1.302,.17),(.132,1.33,.144)],38,whirl=.019)
    cylinder('shade',(0,1.344,0),.146,.318,.144)
    if key in ('Founder','Recruit','Witness'):
        for h in (.47,.612,.758,.893):
            r=w*(.81+h*.1)
            profile(edge,(0,h,0),[(r*1.046,-.091,.351),(r*1.064,-.073,.37),(r,.092,.343)],22,phase=pi/22,smooth=False)
            ring(thread,(0,h-.069,0),r*1.06,.008,aspect=.35/r,n=22)
            for j in range(-3,4):
                x=j*.185*r
                z=.362*sqrt(1.-(x/r)**2)
                disc('brass',(x,h,z),.015,.019,n=10)
        wire('tea',[(-w*.665,1.207,.179),(-.144,1.021,.359),(.119,.721,.413),(w*.759,.53,.269)],.044)
        wire(thread,[(w*.68,1.189,.15),(.22,1.087,.281),(.07,1.01,.343),(-.112,.969,.349)],.026)
    elif key=='Printer':
        profile('paper',(0,0,.17),[(.351,.102,.287),(.306,.483,.25),(.261,.87,.246),(.25,1.067,.22)],28)
        for s in (-1,1):
            rod('midnight',(s*.192,1.022,.318),(s*.243,1.234,.116),.04)
            disc('copper',(s*.185,1.042,.342),.027)
        for j in range(31):
            x=rng.uniform(-.18,.14)
            y=rng.uniform(.357,.964)
            z=.423+.023*(.35-y)-.16*(x/.28)**2
            orb('cobalt',(x,y,z),rng.uniform(.006,.034),rng.uniform(.005,.033),.009,n=7,l=5)
    else:
        for s in (-1,1):
            a=[(s*.237,1.291,.068),(s*.267,1.208,.193),(s*.214,1.088,.254),(s*.118,.957,.302),(-s*.207,.533,.259)]
            wire(edge,a,[.061,.068,.073,.067,.044])
            wire(thread,[(x+.027*s,y,z+.051) for x,y,z in a],.009)
        for i in range(5):
            disc(thread,(-.05+.032*i,.774-.084*i,.327),.017,.011,n=12)
    for j in range(2):
        profile(edge,(0,1.197+j*.079,0),[(.294,0,.252),(.27,.073,.212),(.211,.112,.193)],26,turn(z=(-1 if j else 1)*.052))
        ring(thread,(0,1.294+j*.067,0),.239,.009,aspect=.825,n=26)
    if key in ('Founder','Recruit','King','Elder'):
        for s in (-1,1):
            for i in range(3):
                orb(edge,(s*(w*.895+.018*i),1.158-.049*i,.03),w*.33,.078,.21,turn(z=-s*.25))
                ring(thread,(s*(w*.895+.018*i),1.15-.049*i,.03),w*.334,.01,turn(z=-s*.25),aspect=.21/(w*.33),n=24)
    if key in ('Reader','Clock','Surveyor','King','Elder'):
        for i in range(3):
            yy=.794+i*.047
            arc(thread,(0,.965,.347),.232+i*.052,.128+i*.039,3.128,6.283,.005)
        disc('gold',(0,.753,.368),.067,.027)
        star('oil',(0,.753,.39),.056,6)
    if key=='Guest':
        for i in range(5):
            r=.58-i*.051
            profile('sea' if i%2==0 else 'midnight',(0,.76+i*.114,.08),
                    [(r,0,.242),(r+.081,.103,.287),(r,.186,.25)],18,
                     turn(z=.16 if i%2 else -.16),smooth=False)
            ring('chrome',(0,.781+i*.114,.08),r+.016,.011,turn(z=.16 if i%2 else -.16),.242/r,n=18)
        block('moon',(0,.826,.405),(.065,.065,.024),.009,turn(z=pi/4))

def face(key,r,h,skin,hair):
    z=r*.946
    if key=='Guest':
        profile('midnight',(0,0,-.01),[(.368,-.398,.303),(.411,.084,.342),(.275,.351,.255),(.039,.552,.191)],12,smooth=False)
        for s in (-1,1):
            wire('chrome',[(s*.282,-.306,.284),(s*.217,.143,.354),(0,.413,.224)],.021)
            wire('sea',[(s*.254,-.306,.283),(s*.203,.131,.329),(0,.391,.221)],.055)
            block('slip',(s*.097,-.04,.359),(.105,.026,.026),.008,turn(z=.329*s))
            wire('silver',[(s*.191,.116,.342),(s*.08,.025,.368),(0,-.236,.377)],.016)
            wire('silver',[(s*.111,-.257,.341),(s*.16,-.1,.326),(s*.214,-.071,.311)],.01)
        ring('chrome',(0,.032,-.371),.541,.023,turn(pi/2),n=54)
        ring('slip',(0,.032,-.371),.593,.008,turn(pi/2),n=54)
        return
    profile(skin,(0,0,0),[(.139*r,-h,.12*z,0,.037),(.591*r,-.866*h,.68*z,0,.032),
        (.875*r,-.541*h,.893*z,0,.02),(r,-.124*h,z),(.961*r,.354*h,.973*z),(.68*r,.814*h,.684*z),
        (.151*r,.891*h,.318*z)],36)
    orb(hair,(0,.147*h,-.418*z),r*1.052,h*.878,z*.827,n=27)
    for s in (-1,1):
        # Pivoted ears, dark engraved upper lid, small brass pin.
        orb(skin,(r*s*.972,-.083,0),.059,.092,.053,n=16,l=9)
        disc('shade',(s*r*.981,-.074,.043),.026,.014,n=12)
        disc('gold',(s*r*.993,-.112,.044),.017,.019,n=12)
        eye=s*r*.362
        depth=z*.947
        width=.057 if key not in ('Child','Printer','Reader') else .075
        height=.038 if key not in ('Child','Surveyor','Printer') else .056
        orb('eye',(eye,-.017,depth),width,height,.035,turn(y=.33*s),n=20,l=9)
        orb('blackeye',(eye-.007*s,-.02,depth+.032),width*.512,height*.809,.016,n=16,l=8)
        orb('snow',(eye-.013,-.009,depth+.044),.009,.009,.006,n=10,l=6)
        wire('ink',[(eye-s*width,.002,depth+.026),(eye,.019+h*.024,depth+.021),(eye+s*width,.012,depth-.012)],
             [.006,.01,.009])
        tilt=.031 if key in ('Founder','Recruit','King') else -.01
        wire(hair,[(s*.122*r,.074-tilt,1.005*z),(s*.404*r,.09,z*.941),
             (s*.681*r,.068+tilt,.717*z)],[.021,.023,.009])
        if key in ('Child','Printer','Surveyor','Broker'):
            orb('rose',(r*s*.66,-.082,.742*z),.053,.023,.015,turn(y=.611*s),n=15,l=8)
        if key in ('Clock','Elder','Reader'):
            for j in range(2):
                wire('shade',[(s*r*.529,-.079-.018*j,z*.857),(s*r*.696,-.062-.027*j,z*.704)],.004)
    nose=.036 if key in ('Child','Printer','Surveyor') else .061
    orb(skin,(0,-.052,z),nose*.744,.102 if key!='Child' else .051,nose)
    orb('skin' if skin=='ivory' else 'rose',(0,-.107 if key!='Child' else -.067,z+.006),nose,.032,nose*.784)
    if key in ('Elder','Founder','King','Pilot','Clock'):
        for s in (-1,1):
            wire(hair,[(s*.01,-.143,z+.024),(s*.092,-.167,z+.018),
                 (s*.176,-.148,z-.027),(s*.222,-.128,z-.05)],
                 [.03,.041,.027,.009])
    if key in ('Elder','King','Founder'):
        profile(hair,(0,0,.059),[(.043,-h-.12,.04),(.161,-h,.161),
            (.245,-.196,.211),(.254,-.185,.232)],25,whirl=.044)
        for s in (-1,1):
            wire(hair,[(s*r*.858,.018,.088),(s*r*.82,-.177,.127),(s*.105,-.298,.145)],[.043,.077,.083])
    y=-.156 if key=='Child' else -.198
    z_lip=z*.915+.021
    if key in ('Founder','King','Recruit'):
        wire('lid',[(-.069,y,z_lip),(.052,y+.014,z_lip-.003)],.008)
    else:
        arc('lip',(0,y+.026,z_lip),.069,.022,pi*1.04,pi*1.958,.009)
    if key=='Broker':
        for s in (-1,1):
            arc('char',(s*.098,-.109,z+.011),.086,.055,pi+.008,tau,.016)
    headwear(key,r,h,hair,z)

def headwear(key,r,h,hair,z):
    if key in ('Reader','Clock','Surveyor'):
        for sign in (-1,1):
            if key=='Surveyor' and sign<0: continue
            oval_frame((sign*r*.391,-.015,z+.07),.108 if key=='Reader' else .091)
            rod('brass',(sign*r*.723,-.014,z+.062),(sign*r*1.012,-.021,.041),.008)
        if key!='Surveyor': rod('brass',(-.052,-.011,z+.079),(.052,-.011,z+.079),.007)
    if key in ('Printer','Surveyor','Child','Broker','Reader','Elder','King'):
        for j in range(7):
            a=(j-3)*.383
            orb(hair,(r*.838*sin(a),.177+.038*sin(7*a+1),z*.71*cos(a)),.106,.084,
                 .079,turn(z=.417*sin(6*a)),n=15,l=9)
        for s in (-1,1):
            orb(hair,(s*r*.924,.087,z*.338),.068,.169,.077,turn(z=-s*.19),n=16)
    if key=='Surveyor':
        for j in range(3):
            orb('pony',(-r-.018,.043-j*.118,-.094),.112-.016*j,.098,.111,n=16)
        orb('pony',(.128,.301,-.143),.208,.19,.19)
        rod('brass',(-.321,.179,0),(.411,.361,-.078),.011)
        disc('bright',(-.327,.179,.009),.068)
        star('gold',(-.323,.177,.035),.056,7)
        arc('ginger',(0,.107,.138),.313,.233,.05,pi-.05,.017)
    elif key=='Pilot':
        profile('pine',(0,.147,0),[(.58,.001),(.59,.018),(.551,.044),(.127,.243),(.072,.277)],
                42,turn(-.044,0,-.096))
        ring('bamboo',(0,.155,0),.589,.014,turn(-.044,0,-.096),n=48)
        for j in range(23):
            a=j*tau/23.
            rod('rope',(.532*cos(a),.207-.053*cos(a),.532*sin(a)),(.109*cos(a),.41,.109*sin(a)),.008,n=5)
        for s in (-1,1):
            wire('salt',[(s*.365,.132,.068),(s*.228,-.232,.214),(0,-.382,.146)],.009)
    elif key in ('Recruit','Founder','Witness'):
        cap='slate' if key!='Founder' else 'iron'
        profile(cap,(0,.091,0),[(r*1.19,-.064),(r*1.097,.091),(r*.898,.206),(r*.417,.287),
              (r*.128,.314)],16,smooth=False)
        ring('brass',(0,.031,0),r*1.198,.011,n=16)
        if key=='Founder':
            # The visor has three distinct apertures echoed by the mould.
            for j in (-1,0,1):
                block('tarnish',(j*.19,.201,.418),(.173,.107,.077),.013)
                block('lamp',(j*.19,.197,.457),(.111,.063,.021),.012)
            block('brass',(0,.138,.455),(.61,.017,.026))
            for s in (-1,1):
                profile('copper',(s*.331,.17,0),[(.071,0),(.067,.13,.068,s*.117),
                  (.038,.221,.041,s*.136),(.008,.279,.009,s*.138)],8,smooth=False)
        else:
            rod('gold',(0,.381,0),(0,.521,0),.015)
            orb('oil',(.078,.454,.031),.109,.053,.039,turn(z=-.37),n=16)
            disc('gold',(0,.098,r*1.184),.037)
    elif key=='Elder':
        profile('midnight',(0,.123,-.018),[(r*1.12,0),(r*1.226,.044),(r*.929,.183),(.113,.27)],
             24,turn(z=.08))
        ring('copper',(0,.142,-.018),r*1.146,.008,turn(z=.08))
    elif key=='Printer':
        for s in (-1,1):
            orb('hair',(s*.253,.219,-.1),.173,.149,.153)
            ring('oil',(s*.253,.201,-.084),.158,.023,turn(z=-s*.57))
        wire('oil',[(-.32,.117,.083),(-.207,.212,.189),(.061,.252,.182),(.291,.181,.105)],.031)
        for j in range(4):
            orb('cobalt',(.188+.019*j,-.063-.01*j,z*.802-j*.016),.012,.015,.008,n=8,l=5)
    elif key=='Clock':
        cylinder('midnight',(0,.236,0),r*.847,.205,n=22)
        cylinder('cobalt',(0,.124,0),r*1.2,.066,n=26)
        ring('gold',(0,.223,0),r*.869,.021)
        disc('gold',(0,.246,.281),.098)
        disc('ink',(0,.246,.296),.079)
        rod('snow',(0,.246,.309),(0,.306,.309),.006)
        rod('snow',(0,.246,.309),(.053,.258,.309),.006)
    elif key=='Reader':
        orb('wine',(0,.266,-.025),.349,.106,.308,turn(z=-.143))
        orb('gold',(-.019,.371,-.02),.031)
    elif key=='King':
        cylinder('gold',(0,.216,0),r*1.062,.149,n=14)
        for i in range(10):
            a=tau*i/10
            profile('gold',(.307*cos(a),.271,.307*sin(a)),
                    [(.068,.0),(.097,.077),(.032,.143)],5,smooth=False)
            orb('oil',(.307*cos(a),.41,.307*sin(a)),.035,n=9,l=6)

def carve(key):
    r,h,skin,w,coat,edge,thread,hair=SPECS[key]
    torso(key,w,coat,edge,thread)
    part(key+'Head',(0,1.664,-1.674),key)
    face(key,r,h,skin,hair)
    mitten(key,coat,edge,'tea' if skin=='ink' else skin, 'ink' if key in ('Printer','King','Guest') else skin,thread)
