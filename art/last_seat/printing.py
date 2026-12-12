"""Objects exchanged in the four stations of the printing district."""
from carve import *
from kitchen import lantern
from cast import carve
from estuary import sextant
def docket():
    part('PromiseBackdrop',(0,0,0),'Wager')
    block('midnight',(0,.572,-5.5),(21.,15.,.111))
    # Strings of pierced coins above a fan-coloured screen.
    for i in range(34):
        a=(i+.5)*pi/34
        block('wine' if i%2 else 'violet',(2.21*cos(a),2.21*sin(a)-1.573,-4.23),(.199,4.31,.115),.012,turn(z=a-pi/2))
        rod('copper',(.832*cos(a),.832*sin(a)-1.573,-4.084),
            (3.529*cos(a),3.529*sin(a)-1.573,-4.084),.012,n=7)
        disc('gold',(3.484*cos(a),3.484*sin(a)-1.573,-4.053),.062,.014,n=10)
    for s in (-1,1):
        lantern((s*2.57,1.371,-2.931),1.04)
        for i in range(3):
            x=s*(1.603+.374*i)
            low=.72+.42*sin(i*2)
            rod('ginger',(x,low-.172,-3.433),(x,3.63,-3.433),.009)
            for j in range(5):
                y=low+.311*j
                ring('brass',(x,y,-3.41),.135,.037,turn(pi/2),n=16)
                block('tea',(x,y,-3.393),(.165,.168,.047),.008)
                block('gold',(x,y,-3.359),(.118,.12,.028),.005)
                block('wine',(x,y,-3.338),(.072,.072,.028),.003)
        for i in range(3):
            for j in range(4+i*2):
                cylinder('brass' if j%2 else 'copper',(s*(1.267+i%2*.123),.107+j*.022,.45+.139*i),.061,.021,n=16,b=.002)
    part('WagerCup',(.0,.13,0),'Wager')
    profile('oxblood',(0,0,0),[(.139,0),(.169,.011),(.166,.047),(.117,.221),
          (.112,.271),(.087,.289),(.04,.289)],28)
    for y,r in ((.032,.167),(.192,.131),(.261,.114)): ring('gold',(0,y,0),r,.006,n=28)
    cylinder('brass',(0,.291,0),.082,.014,n=18)
    part('SealNotice',(0,.099,0),'Wager')
    block('salt',(0,.006,0),(.295,.01,.161),.004)
    for i in range(3):
        block('char',(-.047+i*.007,.013,-.036+i*.031),(.137-i*.014,.002,.009))
    cylinder('oil',(.081,.016,.012),.048,.012,n=13)
    ring('bright',(.081,.024,.012),.031,.004,n=11)
    part('Coin',(.0,.16,.0),'Wager')
    cylinder('gold',(0,.012,0),.078,.024,n=19)
    ring('brass',(0,.026,0),.062,.006,n=24)
    block('brownskin',(0,.027,0),(.042,.006,.042),.002)

def clock():
    part('Tower',(0,0,0),'Tower')
    block('midnight',(0,0,-5.8),(21.,15.,.115))
    for side in (-1,1):
        x=side*1.941
        for d in (-1,1):
            rod('brass',(x+d*.798,-.481,-4.),(x+d*.798,3.38,-4.),.043)
        block('tea',(x,1.,-4.108),(1.611,4.,.123))
        sextant((x,1.501,-3.784),.917,'chrome','slip')
        for i in range(12):
            a=i*tau/12
            block('ink',(x+.611*cos(a),1.501+.611*sin(a),-3.682),(.092,.037,.024),.005,turn(z=a))
        for i in range(8):
            rod('chrome',(side*(3.005+i*.114),-.44,-3.672),
                (side*(3.005+i*.114),2.816-(i%3)*.193,-3.672),.028,n=8)
    part('Hand',(.0,.95,-3.121),'Tower')
    rod('ink',(0,-.154,0),(0,.628,0),.037,r2=.013,n=9)
    block('teal',(0,.501,0),(.087,.086,.013),.009,turn(z=.784))
    disc('brass',(0,0,.03),.086,.036,n=21)
    part('Bob',(0,.986,-2.91),'Tower')
    rod('brass',(0,0,0),(0,-.939,0),.023)
    disc('gold',(0,-.916,.038),.163,.033,n=28)
    disc('teal',(0,-.916,.069),.128,.019,n=28)
    ring('bright',(0,-.916,.073),.107,.013,turn(pi/2),n=26)
    part('Gear',(0,1.387,-3.37),'Tower')
    for r,b in ((.41,.039),(.368,.013),(.116,.039)): ring('copper',(0,0,0),r,b,turn(pi/2),n=34)
    for i in range(20):
        a=i*tau/20
        block('brass',(.443*cos(a),.443*sin(a),0),(.074,.071,.059),.007,turn(z=a))
        if i%4==0: rod('gold',(.107*cos(a),.107*sin(a),0),(.374*cos(a),.374*sin(a),0),.019,n=8)
    for key,wood in [('Stopper','teal'),('Runner','husk')]:
        part(key,(0,.114,0),'Tower')
        profile(wood,(0,0,0),[(.061,0),(.046,.019),(.031,.043),(.038,.117),(.053,.141),(.031,.159)],12,smooth=False)
        orb('skin',(0,.191,0),.046,n=13,l=8)
        for s in (-1,1):
            rod('gold',(s*.038,.124,0),(s*.077,.184,0),.009,n=7)
            orb('char',(s*.022,.194,.041),.006,n=8,l=5)
        cylinder(wood,(0,.227,0),.069,.016,n=11)
        rod('brass',(0,.221,0),(0,.309,0),.006,n=6)
        orb('bright',(0,.316,0),.012,n=8,l=5)

def library():
    part('Library',(0,0,0),'Library')
    block('ink',(0,1.,-5.51),(21.,15.,.25))
    for j in range(5):
        y=-.426+.66*j
        z=-4.02
        block('pear',(0,y,z),(9.6,.075,.543))
        block('mahogany',(0,y-.094,z+.172),(9.6,.142,.111))
        x=-4.65
        while x<4.68:
            w=rng.uniform(.087,.195)
            h=rng.uniform(.316,.543)
            block(rng.choice(['storm','wine','teal','delft','tea','oil','ink','slateblue']),
                  (x+w*.5,y+.041+.5*h,z),(w-.006,h,.366),.012)
            for d in [0,.044]:
                block('brass',(x+w*.5,y+h-.044-d,z+.186),(w-.021,.014,.012),.003)
            x+=w
    for x in (-3.259,-1.311,1.311,3.259):
        block('oak',(x,.917,-3.634),(.169,4.,.218))
        block('brass',(x,.941,-3.516),(.019,3.97,.019))
    for s in (-1,1):
        lantern((s*1.898,1.274,-2.291),.83)
        for i in range(4):
            shade=['teal','wine','cobalt','midnight'][i]
            block(shade,(s*1.314,.139+i*.101,-.356),(.298,.096,.417),.011,turn(y=i*.076))
            block('paper',(s*1.316,.134+i*.101,-.326),(.272,.068,.426),.008,turn(y=i*.076))
    part('ManualPage',(0,.119,0),'Library')
    block('paper',(.187,0,0),(.369,.019,.461),.008)
    for sign in (-1,1):
        block('brick',(.182,.011*sign,-.169),(.27,.006,.02),.003)
        for j in range(4):
            block('tea',(.149,.011*sign,-.107+.031*j),(.219-j*.014,.006,.007),.002)
        for i in range(4):
            for j in range(4):
                block('oil' if (i+j)%2 else 'husk',(.118+.034*i,.012*sign,.049+.034*j),(.033,.003,.033),.001)
        block('red',(.311,.012*sign,.171),(.043,.004,.039),.001)
    part('Graphite',(1.316,.144,.376),'Library')
    rod('ginger',(0,0,0),(.108,.279,.106),.018,n=6)
    rod('char',(0,0,0),(.009,.034,.012),.004,r2=.018,n=6)
    rod('brass',(.11,.279,.106),(.12,.318,.122),.021,n=8)

def press():
    part('Impression',(0,0,0),'Press')
    block('midnight',(0,.413,-5.01),(22.,17.,.251))
    for s in (-1,1):
        for i in range(4):
            x=s*(1.207+.539*i)
            block('tea',(x,.934,-3.859),(.511,3.012,.199),.016)
            for j in range(8):
                y=-.115+.327*j
                block('oak' if (j+i)%2 else 'mahogany',(x,y,-3.709),(.491,.298,.152),.018)
                block('darkgold',(x,y,-3.621),(.309,.149,.018),.005)
                block('cloth',(x,y,-3.595),(.214,.073,.022),.003)
                block('tea',(x,y,-3.579),(.104,.019,.018),.002)
        # One hanging strip per previously rejected win.
        for i in range(6):
            x=s*(1.441+.397*i)
            z=-3.164+.129*sin(2.08*i)
            y=1.811+.132*cos(i*1.4)
            block('paper',(x,y,z),(.261,.727,.012),.006,turn(z=.081*sin(i)))
            for q in range(5):
                block('cobalt',(x+.023*sin(i),y+.262-.071*q,z+.009),(.164-.007*q,.012,.008),.003)
            block('oil',(x+.066,y-.231,z+.01),(.062,.072,.011),.003)
        wire('brass',[(s*.42,2.41,-3.202),(s*1.491,2.251,-3.261),(s*3.841,2.541,-3.181)],.018)
        rod('iron',(s*1.223,-.086,-2.741),(s*1.219,2.392,-2.741),.084)
        for j in range(12):
            ring('chrome',(s*1.219,.161*j,-2.741),.087,.021,n=12)
        lantern((s*2.414,1.039,-2.606),.763)
    part('Chase',(0,.14,0),'Press')
    block('iron',(0,.023,0),(.326,.062,1.129),.021)
    block('brass',(0,.062,0),(.285,.013,1.061),.009)
    block('ink',(0,.071,0),(.259,.015,1.042),.006)
    part('Type',(0,.12,0),'Press')
    block('slate',(0,0,0),(.064,.153,.068),.007)
    block('silver',(0,.077,0),(.021,.009,.052),.003)
    block('silver',(0,.077,.007),(.041,.009,.011),.003)
    for i,(key,ink) in enumerate((('Original','ink'),('Carbon','cobalt'))):
        part(key,(.28*i,.128,0),'Press')
        block('paper' if not i else 'slip',(0,0,0),(.267,.012,.424),.005)
        for s in (-1,1):
            block(ink,(s*.109,.007,0),(.006,.003,.364),.001)
            block(ink,(0,.007,s*.182),(.219,.003,.007),.001)
        for j in range(16):
            block('cloth' if not i else 'teal',((.134 if not i else -.134),.001,-.193+.026*j),(.015,.011,.013),.003)
        for j in range(4):
            block(ink,(0,.008,.048+.027*j),(.147-.018*j,.004,.009),.001)
        ring(ink,(0,.009,-.073),.078,.006,n=20)
        cylinder('oil' if not i else 'blueblack',(.055,.011,.12),.033,.008,n=9)
    for name in ('Bun','Archive','Claim','Swap','Remove','Home'):
        part('Sign'+name,(-.311,.176,0),'Press')
        if name=='Bun':
            orb('rust',(0,.012,0),.053,.036,.048,n=16,l=8)
            ring('gold',(0,.014,0),.052,.005,n=20)
        elif name=='Archive':
            block('oil',(0,.006,0),(.094,.009,.024),.003)
            for s in [-1,1]: block('oil',(s*.029,.007,.032),(.013,.009,.049),.003)
        elif name=='Claim':
            orb('teal',(0,.009,-.032),.026,.008,.026,n=11,l=6)
            block('teal',(0,.006,.009),(.037,.009,.058),.004)
            block('teal',(0,.006,.038),(.067,.009,.012),.004)
        elif name=='Swap':
            for s in [-1,1]:
                block('oil',(0,.006,-s*.021),(.092,.009,.013),.004)
                block('oil',(s*.04,.009,-s*.031),(.031,.012,.018),.004,turn(y=-.75))
        elif name=='Remove':
            for s in [-1,1]:
                block('teal',(0,.008,0),(.104,.009,.016),.003,turn(y=s*.785))
        else:
            for s in [-1,1]:
                block('oil',(s*.019,.006,-.013),(.069,.008,.02),.001,turn(y=-s*.658))
            block('oil',(0,.006,.022),(.068,.008,.033),.001)
    part('Tray',(0,.111,0),'Press')
    block('tea',(0,0,0),(.325,.053,.536),.009)
    for s in [-1,1]: block('gold',(s*.145,.026,0),(.019,.029,.518),.006)
    rod('gold',(-.107,.048,-.191),(.107,.048,-.191),.014,n=10)
    part('Fibre',(0,.116,0),'Press')
    block('paper',(0,0,0),(.017,.003,.024),.001)

def build():
    for k in ('Broker','Clock','Reader','Printer'): carve(k)
    docket()
    clock()
    library()
    press()
    keeper()

def keeper():
    # A matching first-person glove carries the primary to the perforation.
    part('Keeper',(0,.182,.71),'Press')
    orb('ink',(0,0,.024),.094,.062,.128,n=24,l=10)
    for j in range(4):
        x=(1.5-j)*.044
        contact=(x+.016,.005,-.144+.012*abs(1-j))
        wire('char',[(x,.012,-.013),(x,.006,-.077),contact],[.024,.022,.019])
        wire('brass',[(x,.036,-.011),(x,.028,-.069)],.004)
        orb('brass',(x,.028,-.071),.017,.009,.016,n=10,l=6)
        orb('char',contact,.019,n=10,l=6)
    wire('ink',[(.047,.009,.034),(.103,.036,-.032),(.124,.072,-.087)],[.048,.037,.028])
    orb('ink',(.124,.072,-.087),.028,n=14,l=8)
    wire('gold',[(.052,.034,.051),(.106,.057,-.024),(.127,.094,-.077)],.005)
    cylinder('brass',(-.039,.063,-.007),.035,.012,n=9,b=.004)
    cylinder('red',(-.039,.074,-.007),.027,.012,n=9,b=.003)
    part('KeeperSleeve',(0,.14,1.19),'Press')
    profile('ink',(0,0,0),[(.176,.0),(.147,.407),(.123,.513),(.098,.566),(.083,.609)],24,whirl=.044)
    profile('sable',(0,0,0),[(.129,.472),(.142,.514),(.14,.537),(.108,.562),(.1,.577)],24)
    for y,r in ((.48,.139),(.535,.14),(.574,.103)): ring('gold',(0,y,0),r,.007,n=24)
