"""Authored structures live under SeatStage, so move playback has no scene allocations."""
def estuary(t):
    for i,actor,deco in [(7,'Surveyor','SurveyWall'),(8,'Pilot','Quay'),(9,'Founder','Foundry'),(10,'Recruit','Regiment')]:
        room=t.node('',f'Room{i}',extras='visible = false')
        t.mesh(room,'World',deco,shadow=False)
        t.actor(room,'Visitor',actor,'Coat')
        if i==7:
            for s in (-1,1):
                t.mesh(room,f'Map{s}','FieldChart')
                t.light(room,f'Copper{s}',(s*1.64,1.56,-2.54),'1, 0.6, 0.32',1.1,3.8)
            t.mesh(room,'Flame','MapLamp',(1.314,.089,.31))
            t.light(room+'/Flame','Light',(0,.314,0),'1, 0.485, 0.23',.48,2.18)
            t.mesh(room,'Crease','Crease',shadow=False)
            for j in range(4):
                t.mesh(room,f'Port{j}','Inlet' if j<2 else 'Outlet',shadow=False)
        elif i==8:
            for s in (-1,1):
                t.mesh(room,f'Bowl{s}','BasketStone',(s*1.313,.089,.103))
                for j in range(2):
                    t.mesh(room,f'Stock{s}_{j}','MoonStone' if s>0 else 'DeepStone',
                      (s*1.313,.179+j*.044,.103),extras='scale = Vector3(0.92,0.92,0.92)')
                t.light(room,f'Tide{s}',(s*1.128,1.59,-2.608),'0.31, 0.9, 0.84',1.47,4.41)
            for j in range(16):
                t.mesh(room,f'Zone{j}','ReedMark',extras='visible = false',shadow=False)
            t.mesh(room,'Gesture','MoonStone',extras='visible = false')
        elif i==9:
            for j in range(5):
                t.mesh(room,f'Mould{j}','WallWax',extras='visible = false',shadow=False)
                t.mesh(room,f'Stream{j}','Metal',extras='visible = false',shadow=False)
            t.mesh(room,'Tool','Tongs',(-1.316,.094,.361))
            for s in (-1,1):
                t.light(room,f'Furnace{s}',(s*1.839,.906,-2.811),'1, 0.293, 0.115',2.18,4.39)
            t.light(room,'Flash',(0,.384,-.132),'1, 0.4, 0.16',0,1.79)
        else:
            for j in range(8):
                token=t.mesh(room,f'Name{j}','Token')
                t.mesh(token,'Seal','InkMark',(-.031,.024,0),extras='visible = false')
                for bit in range(j+1):
                    t.mesh(token,'Bit'+str(bit),'Rivet',(-.062+.026*(bit%4),.023,-.019+.037*(bit//4)))
            t.light(room,'Torch',(0,1.,-3.028),'1, 0.485, 0.23',1.8,4.98)
    for key in ('MoonStone','DeepStone','Wall'):
        for j in range(5 if key=='Wall' else 4):
            t.mesh('Counters',key+str(j),key,extras='visible = false')

def contract(t,room):
    # Both half tickets have an independent pivot. All inserts are physical stamps.
    cr=t.node(room,'Contract')
    for s,label in ((-1,'Original'),(1,'Carbon')):
        t.mesh(cr,'Tray'+str(s),'Tray',(s*1.31,.118,.635))
        tone='\ninstance_shader_parameters/finish_tint = Vector4(0.269, 0.826, 1.566, 0.067)' if s==1 else ''
        card=t.mesh(cr,label,label,(s*1.31,.156,.635),extras='visible = false'+tone)
        for key in ('Bun','Archive','Claim','Swap','Remove','Home'):
            t.mesh(card,key,'Sign'+key,(0,.009,-.073),extras='visible = false',shadow=False)
    t.mesh(cr,'Writ','Keeper',extras='visible = false')
    t.mesh(cr,'Upper','KeeperSleeve',extras='visible = false')
    t.mesh(cr,'Sleeve','KeeperSleeve',extras='visible = false')
    fl=t.node(cr,'Fibre',extras='visible = false')
    for i in range(16):
        t.mesh(fl,'Rag'+str(i),'Fibre',shadow=False)

def printing(t):
    for i,actor,deco in [(11,'Broker','PromiseBackdrop'),(12,'Clock','Tower'),(13,'Reader','Library'),(14,'Printer','Impression')]:
        room=t.node('',f'Room{i}',extras='visible = false')
        t.mesh(room,'World',deco,shadow=False)
        t.actor(room,'Visitor',actor,'Coat')
        if i==11:
            for s in (-1,1):
                t.mesh(room,f'Cup{s}','WagerCup')
                t.mesh(room,f'Coin{s}','Coin')
                t.mesh(room,f'Note{s}','SealNotice',(s*1.31,.099,.118))
                t.light(room,f'Lustre{s}',(s*2.124,.923,-2.514),'1, 0.489, 0.251',1.32,3.49)
        elif i==12:
            for s in (-1,1):
                x=s*1.941
                t.mesh(room,f'Hand{s}','Hand',(x,1.501,-3.631))
                t.mesh(room,f'Bob{s}','Bob',(x,.812,-3.461))
                t.mesh(room,f'Gear{s}','Gear',(s*3,1.291,-3.281))
                t.mesh(room,f'Figure{s}','Stopper' if s==-1 else 'Runner')
                t.light(room,f'Lamp{s}',(s*1.936,1.522,-2.74),'0.43, 0.79, 1',1.56,3.89)
            t.mesh(room,'Catch','Bob',(0,1.165,-.961),extras='visible = false')
        elif i==13:
            t.mesh(room,'PageA','ManualPage')
            t.mesh(room,'PageB','ManualPage')
            t.mesh(room,'PageC','ManualPage')
            t.mesh(room,'Pencil','Graphite',extras='visible = false')
            for s in (-1,1):
                t.light(room,f'Lamp{s}',(s*1.866,1.453,-1.852),'1, 0.619, 0.259',.618,3.429)
        elif i==14:
            for s in (-1,1):
                tray=t.mesh(room,f'Cage{s}','Chase',(s*1.308,.102,-.322))
                for j in range(12):
                    t.mesh(tray,f'Lead{j}','Type',((-1)**j*.046,.148,-.463+j*.084))
                t.light(room,f'Lamp{s}',(s*1.926,1.129,-2.25),'0.291, 0.581, 1',1.406,3.847)
            t.light(room,'Desk',(-.857,1.561,-.71),'1, 0.896, 0.72',.739,2.196)
            contract(t,room)


def gate(t,room):
    t.mesh(room,'World','Gate',shadow=False)
    for s in (-1,1):
        t.mesh(room,'Door'+str(s),'Door',(s*1.683,0,-3.21))
        t.light(room,'Ember'+str(s),(s*2.02,1.41,-2.13),'1, 0.56, 0.26',.857,3.188)
    t.light(room,'Sky',(0,1.07,-3.521),'0.43, 0.73, 1',1.29,4.411)

def portico(t):
    for i in (15,16,17):
        room=t.node('',f'Room{i}',extras='visible = false')
        if i==15:
            t.mesh(room,'World','School',shadow=False)
            t.actor(room,'Visitor','Child','Coat',pos=(0,.069,-1.623),scale=.756)
            for s in (-1,1):
                t.mesh(room,'Boot'+str(s),'GuardBoot',(s*1.31,.106,-.366))
                t.light(room,'Soft'+str(s),(s*1.817,1.39,-2.573),'1, 0.77, 0.441',1.188,3.978)
            primer=t.node(room,'Primer')
            for s in (-1,1): t.mesh(primer,'Cover'+str(s),'PrimerBoard')
            page=t.mesh(primer,'Leaf','PrimerLeaf')
            t.mesh(page,'Indent','Indent',shadow=False)
        elif i==16:
            gate(t,room)
            t.actor(room,'Visitor','Elder','Coat')
            t.mesh(room,'Banner','WatchFlag')
            t.mesh(room,'Paper','Warrant',(-1.302,.096,-.244))
        else:
            t.mesh(room,'World','Chamber',shadow=False)
            for s in (-1,1):
                t.mesh(room,'Tome'+str(s),'Ledger')
                t.light(room,'Lamp'+str(s),(s*2.147,1.612,-1.972),'1, 0.68, 0.293',1.228,3.913)
            t.mesh(room,'Seal','Stamp')
            t.mesh(room,'Addendum','Warrant')
            t.mesh(room,'Wax','Wax',shadow=False)
            for j in range(15):
                t.mesh(room,'Slip'+str(j),'Warrant')
        contract(t,room)
    room=t.node('','Dinner',extras='visible = false')
    gate(t,room)
    t.mesh(room,'Throne','Throne',(0,0,-1.917))
    t.mesh(room,'Linen','GiltLinen')
    t.mesh(room,'Reserve','ReservedCup',(-.572,.114,-.339))
    t.mesh(room,'Cup','OwnerCup',(.572,.114,.339))
    t.mesh(room,'Dinner','Meal')
    t.mesh(room,'Invitation','NameTag',(0,.121,-.122))
    t.mesh(room,'Seal','DampSeal',(-.572,.12,-.339))
    t.mesh(room,'Salt','SaltDish',(.548,.122,-.394))
    soup=t.mesh(room,'Soup','Soup',(0,.144,-.794))
    t.steam(soup,(0,.135,0),(.329,.514,1.))
    for s in (-1,1):
        t.light(room,f'Flame{s}',(.91*s,.69,-.441),'1, 0.636, 0.29',.27,1.322)
    book=t.node(room,'Book',pos=(.0,.115,-.081),extras='scale = Vector3(0.803, 1.0, 0.92)')
    t.mesh(book,'Last','FlipPage',(0,.086,0))
    t.mesh(book,'Today','LeafPress',(-.246,.006,0))
    t.mesh(book,'Tomorrow','LeafPress',(.247,.006,0))
    t.mesh(book,'Ink','Wax',(.363,.076,.107))
    t.mesh(book,'Stamp','Stamp')
    t.mesh(book,'Watermark','DampSeal',(.096,.071,-.091))


def signers(t,parent,copy=False):
    group=t.node(parent,'Identical' if copy else 'Hands')
    for j in range(8):
        idx='8' if copy else str(j)
        t.mesh(group,f'Arm{j}','Cuff'+idx)
        t.mesh(group,f'Tip{j}','Signer'+idx)

def banquet(t):
    for i in (18,19,20,21):
        room=t.node('',f'Room{i}',extras='visible = false')
        if i in (18,19): contract(t,room)
        if i==18:
            t.mesh(room,'World','Fanfare',shadow=False)
            t.actor(room,'Visitor','King','Coat')
            t.mesh(room,'Throne','Throne',(0,.047,-2.211),extras='scale = Vector3(1.32,1.25,1.2)')
            t.mesh(room,'Coronet','Coronet',(-1.321,.123,-.277))
            t.mesh(room,'Stamp','Stamp',(1.31,.093,-.341))
            for s in (-1,1):
                t.light(room,f'Star{s}',(s*1.572,1.618,-2.178),'1, 0.503, 0.24',1.128,3.681)
        elif i==19:
            t.mesh(room,'World','Garrison',shadow=False)
            signers(t,room)
            for j in range(8):
                t.mesh(room,f'Notice{j}','Token')
            for s in (-1,1):
                t.light(room,f'Lantern{s}',(s*1.551,1.48,-1.735),'1, 0.594, 0.328',1.247,3.527)
        elif i==20:
            t.mesh(room,'World','PaleHall',shadow=False)
            t.actor(room,'Visitor','Guest','Coat')
            t.mesh(room,'Cup','ReservedCup',(-1.308,.092,-.612))
            bowl=t.mesh(room,'Bowl','Soup',(1.313,.093,-.498))
            t.steam(bowl,(0,.154,0),(.211,.436,1.))
            for s in (-1,1):
                t.mesh(room,'Glove'+str(s),'Glove',(s*1.324,.111,.473))
                t.light(room,f'Coast{s}',(s*1.612,1.26,-2.348),'0.411, 0.639, 1',.713,2.806)
            t.mesh(room,'Page','PrimerLeaf')
            t.mesh(room,'Mark','KingIndent',extras='visible = false',shadow=False)
            t.mesh(room,'Stub','Ticket',extras='visible = false')
        elif i==21:
            gate(t,room)
            t.actor(room,'Visitor','Witness','Coat')
            t.mesh(room,'Guard','GuardBoot',(-1.32,.114,-.253))
            t.mesh(room,'Seal','Stamp',(1.311,.12,-.121))
            t.mesh(room,'Oath','Warrant',(1.311,.093,-.114))
    tab=t.mesh('','HeldInvitation','InviteSlip',extras='visible = false')
    t.mesh(tab,'Ink','Signature',extras='visible = false')
    # The four possible suppers keep 05's candle pivots and two independent cups.
    room='Dinner'
    guest=t.node(room,'Welcome',extras='visible = false')
    t.actor(guest,'Visitor','Guest','Coat')
    t.mesh(guest,'Glove','Glove',(-.935,.135,-.933))
    for j in range(5):t.mesh(guest,'Drop'+str(j),'Drip',shadow=False)
    t.mesh(guest,'Signature','Signature',(-.142,.129,-.156))
    mirror=t.node(room,'Signing',extras='visible = false')
    t.mesh(mirror,'Rota','Rota',(0,.142,-.032),extras='scale = Vector3(0.76,1.0,0.76)')
    t.mesh(mirror,'Bed','Rest',(0,.173,-.034))
    signers(t,mirror)
    signers(t,mirror,True)
    for j in range(8):t.mesh(mirror,'Print'+str(j),'PalmInk',shadow=False)
    heir=t.node(room,'Successor',extras='visible = false')
    t.mesh(heir,'Face','PaleHall',(0,0,0),extras='rotation = Vector3(0,3.141593,0)',shadow=False)
    t.mesh(heir,'Wall','Gate',(-5.34,0,0),extras='rotation = Vector3(0,1.570796,0)',shadow=False)
    t.actor(heir,'Visitor','Printer','Coat',pos=(0,0,1.931))
    t.mesh(heir,'Chair','Throne',(0,0,2.116),extras='rotation = Vector3(0,3.141593,0)')
    t.mesh(heir,'Writ','Warrant',(0,.139,-.132))
    t.mesh(heir,'Coronet','Coronet',(0,.129,-.074))
    t.mesh(heir,'Boot','GuardBoot',(-1.113,.112,.157))
    t.light(heir,'Lantern',(.1,1.712,.91),'1, 0.624, 0.325',.84,3.117)
    t.mesh(room,'Pawn','FirstPawn',extras='visible = false')
    t.mesh(room,'OtherSeat','Throne',(0,0,2.03),extras='rotation = Vector3(0,3.141593,0)\nvisible = false')
    step=t.node(room,'Steps',pos=(0,7.,0),extras='visible = false')
    t.mesh(step,'Floor','Threshold',shadow=False)
    for key in ('Child','Guardian'):
        pair=t.node(step,key)
        for s in [-1,1]:
            foot=t.node(pair,'Foot'+str(s))
            t.mesh(foot,'Shoe','ChildShoe' if key=='Child' else 'GuardBoot')
            t.mesh(foot,'Leg','Trouser' if key=='Child' else 'Fatigues')
            t.mesh(pair,'Shadow'+str(s),'ShadeStep',shadow=False)
    t.light(step,'Lamp',(.19,1.03,.461),'1, 0.712, 0.447',1.173,3.979)
    t.lines.append('shadow_enabled = true\nshadow_blur = 2.2')
    t.light(step,'Street',(-.496,.677,-1.706),'0.35, 0.71, 1',1.068,4.729)
