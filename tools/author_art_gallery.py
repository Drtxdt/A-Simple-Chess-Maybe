"""Authored diagnostic stage; never part of the playable export."""
import json
import math
from copy import deepcopy


def save_static_board(source):
    board=deepcopy(source)
    board.ext[0]=('tests/art/empty_node.gd','Script')
    board.save('tests/art/static_board.tscn')


def save_world_stage(source, v, c):
    """Copy the actual authored world before HUD authoring; no director or core."""
    world=deepcopy(source)
    world.ext[0]=('tests/art/world_capture.gd','Script')
    world.ext=[('tests/art/static_board.tscn' if p=='scenes/world/board.tscn' else p,t)
               for p,t in world.ext]
    world.node('InspectionUI','CanvasLayer')
    font=world.external('assets/fonts/Reading.tres','FontVariation')
    world.node('Label','Label','InspectionUI',{'text':'"世界资产检查台 · 不含游戏导演与 UI"',
        'offset_left':40.,'offset_top':32.,'offset_right':1800.,'offset_bottom':85.,
        'theme_override_fonts/font':font,'theme_override_font_sizes/font_size':26,
        'theme_override_colors/font_color':c(.91,.88,.77)})
    world.save('tests/art/world.tscn')


def build_gallery(Scene, mat, v, c, box):
    s=Scene('ArtGallery','Node3D','tests/art/gallery_capture.gd')
    env=s.resource('Environment',{'background_mode':1,'background_color':c(.045,.054,.068),
        'ambient_light_source':3,'ambient_light_color':c(.62,.65,.7),'ambient_light_energy':.6,
        'tonemap_mode':2,'ssao_enabled':'true','ssao_radius':.25,'ssao_intensity':.8})
    s.node('Environment','WorldEnvironment','.',{'environment':env})
    s.node('Camera','Camera3D','.',{'position':v(0,5.65,7.25),'rotation':v(-.62,0,0),
        'current':'true','fov':44.0,'near':.08,'far':80.})
    s.node('Key','OmniLight3D','.',{'position':v(-2.3,3.5,1.3),'light_color':c(1,.79,.57),
        'light_energy':3.2,'omni_range':10.,'shadow_enabled':'true'})
    s.node('Fill','OmniLight3D','.',{'position':v(2.7,3.0,-.5),'light_color':c(.64,.75,.86),
        'light_energy':2.1,'omni_range':9.})
    s.node('Board','Node3D')
    box(s,'Frame','Board',(4.67,.18,4.67),(0,.12,0),mat(s,'wood'))
    for rank in range(8):
        for file in range(8):
            box(s,f'Square_{file}_{rank}','Board',(.533,.035,.533),
                ((3.5-file)*.54,.25,(rank-3.5)*.54),mat(s,'light' if (file+rank)%2 else 'dark'))
    s.node('Families','Node3D')
    for family in ('hall','ink','death'):
        s.node(family,'Node3D','Families',{'visible':'true' if family=='hall' else 'false'})
        folder='' if family=='hall' else family+'/'
        for side,z in [('black',-1.35),('white',1.35)]:
            for kind in range(1,8):
                s.node(f'{side}_{kind}',None,'Families/'+family,
                    {'position':v((kind-4)*.54,.27,z),'scale':v(.72,.72,.72)},
                    instance=s.external(f'scenes/pieces/{folder}{side}_{kind}.tscn'))
    s.node('Opponent',None,'.',{'position':v(0,-.05,-3.3),'visible':'false'},
           instance=s.external('scenes/world/listener.tscn'))
    s.node('UI','CanvasLayer')
    font=s.external('assets/fonts/Reading.tres','FontVariation')
    for name,text,y,size in [('Title','棋具检查台',35,30),('Legend','兵   马   象   车   后   王   炮',82,22),
                              ('Note','真实 Godot 模型渲染 · 非玩家识别率',1010,18)]:
        s.node(name,'Label','UI',{'text':json.dumps(text,ensure_ascii=False),'offset_left':50.,
            'offset_top':float(y),'offset_right':1850.,'offset_bottom':float(y+50),
            'theme_override_fonts/font':font,'theme_override_font_sizes/font_size':size,
            'theme_override_colors/font_color':c(.88,.84,.75)})
    s.save('tests/art/gallery.tscn')
