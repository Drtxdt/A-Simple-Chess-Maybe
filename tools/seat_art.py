"""Rebuild the physical guest stage, no plugins or open editor required.

    python -X utf8 tools/seat_art.py
    python -X utf8 tools/seat_art.py --stage-only
    python -X utf8 tools/seat_art.py --from-blend --section printing

The Blender objects are authored in art/last_seat. The only files consumed
by shipped Godot scenes are the compact ArrayMesh resources and shaders.
"""
from pathlib import Path
import argparse, os, subprocess, shutil, json, sys

ROOT=Path(__file__).resolve().parents[1]
AUTHOR=ROOT/'art/last_seat'
STUDIO=ROOT/'builds/_studio'
TEMP=STUDIO/'work'
PRIVATE=STUDIO/'project'
ENV={k:os.environ[k] for k in os.environ if k.upper()!='OPENAI_API_KEY'}
ENV.update(APPDATA=str(STUDIO/'env'),LOCALAPPDATA=str(STUDIO/'local'))
ENGINE=os.environ.get('GODOT_EXE',json.loads((ROOT/'tools/build-lock.json').read_text())['engine'])
BLENDER=os.environ.get('BLENDER_EXE','D:/Blender/blender.exe')
def call(args):
    print('Running',*args,flush=True)
    result=subprocess.run(list(map(str,args)),cwd=ROOT,capture_output=True,text=True,env=ENV,encoding='utf8',errors='replace',timeout=240)
    print(result.stdout)
    if result.stderr: print(result.stderr,file=sys.stderr)
    if result.returncode or any(word in result.stdout+result.stderr for word in ('SCRIPT ERROR:','ERROR:')):
        raise SystemExit(result.returncode or 1)
def v(x):
    return 'Vector3('+', '.join(f'{c:.6f}' for c in x)+')'
class Scene:
    def __init__(self):
        self.ext={}
        self.cast={}
        self.rubbed=set()
        self.lines=[]
    def extref(self,t,path,key):
        self.ext[key]=f'[ext_resource type="{t}" path="res://{path}" id="{key}"]'
        return f'ExtResource("{key}")'
    def node(self,parent,name,t='Node3D',pos=None,extras=''):
        parent_arg = '' if parent is None else f' parent="{parent or "."}"'
        self.lines.append(f'\n[node name="{name}" type="{t}"{parent_arg}]')
        if pos is not None: self.lines.append('position = '+v(pos))
        if extras: self.lines.append(extras)
        return parent+'/'+name if parent else name
    def mesh(self,parent,name,key,pos=None,extras='',shadow=True):
        if 'Binder' in self.cast.values():
            key={'Original':'Deckle','Carbon':'CarbonBlue','Glove':'TossedGlove'}.get(key,key)
            if key=='PaleHall' and parent=='Room20': key='Mooring'
        if key in self.rubbed: key='Troupe'+key
        asset=self.extref('ArrayMesh','assets/seat_art/mesh/'+key+'.res',key)
        painted = key.startswith(('Cook','Binder','Caller','FerryBone','FerryOnyx','Troupe')) or key in ('Loaf','Steamer','Deckle','CarbonBlue','TossedGlove')
        style = 'workwear' if painted else 'surface'
        mat=self.extref('Material','assets/seat_art/'+style+'.tres',style)
        if key in ('SurveyWall','Foundry','Regiment','PromiseBackdrop','Library','School','Fanfare','Tower','Garrison','Chamber'):
            dyes={
                'Foundry':(.639,.427,.34,.036,.532),
                'Fanfare':(.44,.379,.327,.061,.52),
                'Tower':(.451,.593,.637,.021,.493),
                'Library':(.594,.468,.386,.042,.411),
                'Garrison':(.718,.697,.719,.069,.412),
            }
            red,green,blue,rough,lit=dyes.get(key,(.593,.542,.486,.025,.535))
            extras+=f'\ninstance_shader_parameters/finish_tint = Vector4({red},{green},{blue},{rough})\ninstance_shader_parameters/flame = {lit}'
        elif key=='Impression':
            extras+='\ninstance_shader_parameters/finish_tint = Vector4(0.289,0.243,0.231,0.046)\ninstance_shader_parameters/flame = 0.354'
        elif key=='Mooring':
            extras+='\ninstance_shader_parameters/finish_tint = Vector4(0.338,0.471,0.573,0.075)\ninstance_shader_parameters/flame = 0.411'
        extra=f'mesh = {asset}\nmaterial_override = {mat}'
        if not shadow: extra+='\ncast_shadow = 0'
        if extras: extra+='\n'+extras
        return self.node(parent,name,'MeshInstance3D',pos,extra)
    def steam(self,parent,pos,scl=(.196,.406,1)):
        group=self.node(parent,'Steam',pos=pos)
        geom=self.extref('QuadMesh','assets/seat_art/mist.tres','mist')
        for i in range(4):
            self.node(group,f'Mist{i}','MeshInstance3D',((i-1.5)*scl[0]*.312,scl[1]*.46,i*.006),
                f'mesh = {geom}\ncast_shadow = 0\nscale = '+v(scl)+f'\ninstance_shader_parameters/phase = {i*2.72}')
    def actor(self,parent,name,model,torso='Apron',head=(0,1.655,.015),pos=(0,0,-1.69),scale=1.):
        model=self.cast.get(model,model)
        armature={
            'Cook':((-.049,1.592,.209),.055,.151,.075),
            'Binder':((.031,1.629,.109),.042,.134,.09),
            'Caller':((.0,1.59,.047),.043,.14,.087)
        }
        head,span,knuckle,tip=armature.get(model,(head,.047,.135,.065))
        if model in armature: torso='Coat'
        if model+'Head' in self.rubbed:
            from fitting import NECKS
            head=NECKS[model]
        extra='scale = '+v((scale,)*3)+'\nmetadata/portrait = &"'+model+'"'
        anchor=self.node(parent,name,pos=pos,extras=extra)
        self.mesh(anchor,'Body',model+torso)
        skull=self.mesh(anchor,'Head',model+'Head',head)
        if model in ('Cook','Binder'):
            for k in ('Smile','Hush','Glance','Half','BrowL','BrowR'):
                self.mesh(skull,k,model+k,extras='visible = false' if k in ('Hush','Half') else '',shadow=False)
        if model+'Glance' in self.rubbed:
            self.mesh(skull,'Glance',model+'Glance',shadow=False)
        if model=='Caller':
            self.mesh(skull,'Mask',model+'Mask')
        for sign in (-1,1):
            arm=self.node(anchor,'West' if sign<0 else 'East')
            for key in ('Joint','Upper','Fore'): self.mesh(arm,key,model+key)
            palm=self.mesh(arm,'Palm',model+'Palm')
            self.node(palm,'Grip',pos=(0,-.046,.197))
            for j in range(5):
                pos=((j-1.5)*sign*span,.002,knuckle) if j<4 else (-sign*span*1.42,-.011,.066)
                length=[.991,1.061,.988,.837,.854][j] if model in armature else 1.
                phalanx=self.mesh(palm,f'Finger{j}',model+'Phalanx',pos,extras='scale = '+v((1.,1.,length)) if length!=1. else '',shadow=False)
                self.mesh(phalanx,'Tip',model+('InkTip' if model=='Binder' and j in (0,4) else 'Tip'),(0,.001,tip),shadow=False)
        return anchor
    def light(self,parent,name,pos,color,energy,radius):
        self.node(parent,name,'OmniLight3D',pos, f'light_color = Color({color}, 1)\nlight_energy = {energy}\nomni_range = {radius}')
    def save(self,dest):
        dest.parent.mkdir(parents=True,exist_ok=True)
        dest.write_text('\n'.join(['[gd_scene format=3]','',*self.ext.values(),*self.lines,'']),encoding='utf8')
def scene(output,jobs):
    t=Scene()
    folder=output/'assets/seat_art/mesh'
    t.rubbed={p.stem[6:] for p in folder.glob('Troupe*.res')}
    for old,new in (('Chen','Cook'),('Printer','Binder'),('Guest','Caller')):
        if (folder/(new+'Head.res')).exists(): t.cast[old]=new
    script=t.extref('Script','scripts/view/seat_stage.gd','controller')
    t.node(None,'SeatStage',extras='visible = false\nscript = '+script)
    room=t.node('','Kitchen',extras='visible = false')
    t.mesh(room,'Hearth','Hearth',shadow=False,extras='instance_shader_parameters/finish_tint = Vector4(0.663,0.631,0.691,0.05)\ninstance_shader_parameters/flame = 0.315')
    for j in (-1,1):
        t.light(room,f'Vault{j}',(j*1.66,1.42,-2.198),'1, 0.563, 0.224',.495,3.16)
    t.light(room,'Window',(0,2.05,-3.09),'0.386, 0.714, 1',1.807,3.47)
    t.light(room,'Softbox',(.06,1.804,-.469),'1, 0.821, 0.663',.42,2.981)
    t.actor(room,'Chen','Chen')
    t.mesh(room,'Parcel','Parcel',(-1.319,.093,-.253))
    t.mesh(room,'Wrap','Wrap',(-1.315,.095,.402))
    soup=t.mesh(room,'Soup','Soup',(1.319,.093,.115))
    t.steam(soup,(0,.135,0))
    t.mesh(room,'Cup','Cup',(1.323,.094,-.431))
    separate=(folder/'Loaf.res').exists()
    basket=t.mesh(room,'Basket','Steamer' if separate else 'Basket',extras='visible = false')
    if separate: t.mesh(basket,'Loaf','Loaf',(.221,-.026,.071))
    t.mesh(basket,'Lid','Lid',(0,.562,0))
    t.steam(basket,(.377,.414,.13),(1.1,.86,1))
    t.node(basket,'Grip',pos=(.797,.239,.10))
    t.mesh(room,'Bite','Bite',extras='visible = false')
    dots=t.node(room,'Motes',extras='visible = false')
    for i in range(13):
        t.mesh(dots,'C'+str(i),'Crumb',shadow=False)
    furniture=t.node('','Counters')
    for i in range(8): t.mesh(furniture,'Roll'+str(i),'Bite',extras='visible = false')
    import emit_acts
    if 'estuary' in jobs or (output/'assets/seat_art/mesh/Foundry.res').exists():
        emit_acts.estuary(t)
    if 'printing' in jobs or (output/'assets/seat_art/mesh/Impression.res').exists():
        emit_acts.printing(t)
    if 'portico' in jobs or (output/'assets/seat_art/mesh/School.res').exists():
        emit_acts.portico(t)
    if 'banquet' in jobs or (output/'assets/seat_art/mesh/Fanfare.res').exists():
        emit_acts.banquet(t)
    t.save(output/'scenes/SeatStage.tscn')
def materials(output):
    dst=output/'assets/seat_art'
    dst.mkdir(exist_ok=True,parents=True)
    for key in ('surface','steam','workwear'):
        shutil.copyfile(AUTHOR/(key+'.gdshader'),dst/(key+'.gdshader'))
    (dst/'surface.tres').write_text("""[gd_resource type="ShaderMaterial" format=3]

[ext_resource type="Shader" path="res://assets/seat_art/surface.gdshader" id="shader"]

[resource]
shader = ExtResource("shader")
""")
    (dst/'workwear.tres').write_text((dst/'surface.tres').read_text().replace('surface.gdshader','workwear.gdshader'))
    (dst/'mist.tres').write_text("""[gd_resource type="QuadMesh" format=3]

[ext_resource type="Shader" path="res://assets/seat_art/steam.gdshader" id="shader"]
[sub_resource type="ShaderMaterial" id="mist"]
shader = ExtResource("shader")

[resource]
material = SubResource("mist")
size = Vector2(1,1)
""")
def run():
    cli=argparse.ArgumentParser()
    mode=cli.add_mutually_exclusive_group()
    mode.add_argument('--from-blend',action='store_true',help='Export edited Blender mesh data without rewriting the source files')
    mode.add_argument('--stage-only',action='store_true',help='Only regenerate scene and materials')
    cli.add_argument('--private',action='store_true',help='Author under builds/_studio/project for visual iteration')
    mode.add_argument('--encode-only',action='store_true',help='Use the working vertex streams')
    cli.add_argument('--section',choices=['all','kitchen','ferry','estuary','printing','portico','banquet','workshop','company'],default='all')
    cli.add_argument('--study', help='Offline study in a scratch project only, e.g. bench or cook-A')
    args=cli.parse_args()
    if args.study and (args.section!='workshop' or args.stage_only or args.from_blend or args.encode_only or not (ROOT/'builds/allow-studies').exists()):
        cli.error('Use --study with --section workshop in the isolated art project.')
    if args.encode_only and args.section=='all':
        cli.error('Raw streams have one active section. Supply --section with --encode-only.')
    output=PRIVATE if args.private else ROOT
    PRIVATE.mkdir(exist_ok=True,parents=True)
    ignore=ROOT/'builds/.gdignore'
    if not ignore.exists(): ignore.touch()
    jobs=['kitchen','ferry','estuary','printing','portico','banquet','workshop','company'] if args.section=='all' else [args.section]
    sys.path.insert(0,str(AUTHOR))
    for name in jobs:
        if args.stage_only: break
        if not args.encode_only:
            cmd=[BLENDER,'--background','--factory-startup','--disable-autoexec','--python-exit-code','1','--python',AUTHOR/'carve.py','--',name]
            if args.from_blend: cmd.append('--from-blend')
            if args.study: cmd.extend(['--study',args.study])
            call(cmd)
        if not (PRIVATE/'project.godot').exists():
            (PRIVATE/'project.godot').write_text('[application]\nconfig/name="Atelier"\n')
        shutil.copyfile(AUTHOR/'encode.gd',PRIVATE/'encode.gd')
        call([ENGINE,'--headless','--path',PRIVATE,'--script','res://encode.gd','--',TEMP])
        if not args.private:
            path=Path('assets/seat_art/mesh')
            (ROOT/path).mkdir(exist_ok=True,parents=True)
            for key in json.loads((TEMP/'meshes.json').read_text()):
                file=path/(key+'.res')
                shutil.copyfile(PRIVATE/file,ROOT/file)
    if args.section=='all' and not args.stage_only:
        cmd=[BLENDER,'--background','--factory-startup','--disable-autoexec','--python-exit-code','1','--python',AUTHOR/'motion.py','--',output]
        if args.from_blend: cmd.append('--from-blend')
        call(cmd)
    materials(output)
    if args.study=='bench':
        import bench
        bench.scene(output,Scene)
    elif any(job!='ferry' for job in jobs): scene(output,jobs)
    if 'ferry' in jobs:
        import emit_ferry
        emit_ferry.emit(output,AUTHOR,Scene)
    print('Wrote stage in',output)
if __name__=='__main__':
    run()
