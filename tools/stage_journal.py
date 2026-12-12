"""Bind verified, local footage, projected game positions and stills into one offline journal."""
from pathlib import Path
import base64, hashlib, json, subprocess, argparse, re
ROOT=Path(__file__).resolve().parents[1]
DOC=ROOT/'docs'
OUT=ROOT/'tests/output'
ART=DOC/'evidence/v07/art'
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def data(p):return json.loads(p.read_text(encoding='utf8'))
def enc(p):return base64.b64encode(p.read_bytes()).decode('ascii')
parser=argparse.ArgumentParser(description=__doc__)
parser.add_argument('stage',help="Release suffix, e.g. RC1")
parser.add_argument('--write',action='store_true',help="Write the documentation and review copy")
a=parser.parse_args()
assert re.fullmatch('[A-Za-z0-9_-]+',a.stage)
name='v07_'+a.stage.lower()
def group(key):return OUT/(name+'_'+key)
pack=ROOT/('builds/A-Simple-Chess-Maybe-0.7.0-Stagecraft'+a.stage+'-Windows')
digest=sha(pack/'A-Simple-Chess-Maybe.exe')
assert digest==data(pack/'build.json')['exe_sha256']
label='0.7.0 · Stagecraft '+a.stage
baseline='864b255cd57f67cc568219de7b205ab6794b9b2b04c3d2c8ac2deef1719a2601'
cache=group('journal')
cache.mkdir(exist_ok=True)
files={}
names={}
media={}
streams=[]
def insert(mime,path):
    key='m'+str(len(streams))
    streams.append(f'<script id="{key}" type="{mime}">'+enc(path)+'</script>')
    return key
def confirm(tag):
    stamp=data(group(tag)/'source.json')
    assert stamp["exe_sha256"]==(baseline if tag=='base' else digest)
    if (group(tag)/'report.json').is_file():assert not data(group(tag)/'report.json')['failures']
    return stamp
def use(tag,shots):
    if tag.startswith('art_'):
        folder=ART/tag[4:]
        note='造型试验 · 9fb320c 开发副本 · Godot 4.7.2 · 姿势采样'
    else:
        stamp=confirm(tag)
        folder=group(tag)
        context={'album':'封册副本','keys':'键盘首册','mouse':'鼠标首册','objects':'独立场景排练',
                 'ends':'结局分段','alone':'处决分支 · 减弱动态','pair':'旧局面同机位 · 隐藏界面','base':'旧局面同机位 · 隐藏界面'}
        note=('0.6.0 · LastSeat RC5' if tag=='base' else label)+' · '+('导出资源 / '+context[tag] if stamp["engine"] else 'EXE / 实局采样')
    for shot in shots.split():
        key=tag+'/'+shot
        p=folder/(shot+'.png')
        assert p.is_file(),p
        h=sha(p)
        if tag.startswith('art_'):assert data(folder/'shots.json')['frames'][shot]['sha256']==h
        files[key]=[p,h]
        names[key]=note+' · '+shot
use('base','pair_06 pair_14 pair_20')
use('pair','pair_06 pair_14 pair_20')
assert data(group('base')/'report.json')['shots']==data(group('pair')/'report.json')['shots']
for actor in ('cook','binder','caller'):
    use('art_'+actor,'silhouette front side hand table look understand shift prop withdraw')
use('view720','bread_1 bread_3 bread_4 bread_5 bread_7 bread_return press_before press_3 press_5 copy_3 copy_5 copy_return guest_0 guest_2 guest_4 guest_7 guest_9 guest_return help1 help2 help3')
use('album',' '.join(f'{k}_{n:02}' for n in [6,9,13,14,17,18] for k in ('page','play','draft')))
use('keys','01_title 03_map 04_cannon 05_mate 07_book 08_study 12_hint 14_reply 15_dinner')
use('objects','meal_split_in at_gate at_press typecase boot_name boot_eldest lesson door crown note_6 note_18')
use('alone','courtesy_3')
for end in ('welcome','ordinary','forever','joint','successor','courtesy'):
    use('ends',' '.join(f'{end}_{i}' for i in range(1,4 if end=='welcome' else 5)))
# Re-encode the PNGs for the page only. Group by size. Never resize or relight
# an individual detail crop and pass it off as a player view.
for tag in set(k.split('/')[0] for k in files):
    missing=[]
    for key,(p,h) in files.items():
        if not key.startswith(tag+'/') or (cache/(h+'.jpg')).is_file(): continue
        missing.append((p,h))
    if not missing: continue
    seq=cache/'frames.ffconcat'
    seq.write_text("ffconcat version 1.0\n"+"".join("file '"+p.as_posix()+"'\nduration 0.040\n" for p,h in missing),encoding='utf8')
    subprocess.run(['ffmpeg','-hide_banner','-loglevel','error','-y','-f','concat','-safe','0','-i',str(seq),
        '-vf','setpts=N,scale=1280:720:flags=lanczos','-fps_mode','passthrough','-q:v','3','-threads','3',str(cache/'tmp_%03d.jpg')],check=True)
    for i,(p,h) in enumerate(missing,1):
        (cache/f'tmp_{i:03}.jpg').replace(cache/(h+'.jpg'))
for key,(p,h) in files.items():
    media[key]=[insert('image/jpeg',cache/(h+'.jpg')),names[key],h]
movies={}
for tag in ('film','read','quick'):
    origin=confirm(tag)
    bundle=data(group(tag)/'films.json')
    assert origin==bundle['source'] and not origin["engine"]
    for key,clip in bundle['clips'].items():
        movie=group(tag)/(key+'.mp4')
        assert sha(movie)==clip["sha256"] and clip["fps"]==24
        movies[key]=dict(clip,stream=insert('video/mp4',movie))
assert len(movies)==15
confirm('spectator')
traces=data(group('spectator')/'boards.json')
assert not traces['failures'] and len(traces['games'])==traces['verified']
perf=data(group('1080')/'summary.json')
assert perf['run']['exe_sha256']==digest and all(r['verified'] for r in perf['observations'].values())
metrics=[]
for n,b in perf['observations'].items():
    for p in b['segments']:
        if p['label'] in ('cook','print','guest'):
            metrics.append(['冷' if n=='cold' else '热',{'cook':'厨房','print':'印坊','guest':'落座'}[p['label']],
              *[f'{p[k]["p95"]:.2f}' for k in ('root_cpu_ms','root_gpu_ms','interval_ms')],p['interval_over_50_ms']])
metadata={'title':label,'digest':digest,'old':baseline,'pics':media,'clips':movies,'scores':traces,'rows':metrics}
template=(ROOT/'tools/templates/stage_journal.html').read_text(encoding='utf8')
html=template.replace('@@BOOK@@',json.dumps(metadata,ensure_ascii=False,separators=(',',':')).replace('</','<\\/')).replace('@@MEDIA@@','\n'.join(streams))
target=(DOC if a.write else cache)/'Chess_v07_Visual_Review.html'
target.write_text(html,encoding='utf8',newline='\n')
print(target, target.stat().st_size,len(media),'stills and',len(movies),'films')
if a.write:
    dest=DOC/'evidence/v07/final'
    dest.mkdir(exist_ok=True,parents=True)
    manifest={"sha256":sha(target),"exe":digest,"reference":baseline,
        "stills":{k:dict(file=p.relative_to(ROOT).as_posix(),source=names[k],sha256=h) for k,(p,h) in files.items()},
        "films":{k:{field:v for field,v in cut.items() if field!='stream'} for k,cut in movies.items()}}
    (dest/'media.json').write_text(json.dumps(manifest,ensure_ascii=False,indent=2)+'\n',encoding='utf8')
