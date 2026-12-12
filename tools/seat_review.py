"""Offline, isolated Windows x64 acceptance against a single named export."""
from pathlib import Path
import argparse
import concurrent.futures
import hashlib
import json
import os
from fractions import Fraction
import subprocess
import time

ROOT = Path(__file__).resolve().parents[1]
p = argparse.ArgumentParser(description=__doc__)
p.add_argument('--exe',type=Path,required=True)
p.add_argument('--out',type=Path,required=True)
p.add_argument('--mode',choices=['film','art','routes','frames'],required=True)
p.add_argument('--resolution',default='1280x720')
p.add_argument('--jobs',type=int,default=2,choices=range(1,5))
p.add_argument('--reduced',action='store_true')
p.add_argument('--cache-session',help='Reuse the renderer cache in a named, isolated frame test directory')
p.add_argument('--line',default='ordinary',choices=['ordinary','successor','joint','courtesy','forever','counter'])
opts=p.parse_args()
if opts.line == "counter" and (opts.mode != "frames" or opts.reduced):
    p.error("counter requires --mode frames with normal motion")
exe=opts.exe.resolve()
out=opts.out.resolve()
lock=json.loads((ROOT/'tools/build-lock.json').read_text())
engine=Path(os.environ.get('GODOT_EXE',lock['engine']))
def sha(f):
    return hashlib.sha256(f.read_bytes()).hexdigest()
assert sha(engine)==lock['engine_console_sha256']
assert exe.is_relative_to(ROOT/'builds') and out.is_relative_to(ROOT/'tests/output')
manifest=json.loads((exe.parent/'build.json').read_text())
digest=sha(exe)
assert digest==manifest['exe_sha256']
out.mkdir(exist_ok=False, parents=True)
startup=None
if os.name=='nt':
    startup=subprocess.STARTUPINFO()
    startup.dwFlags|=subprocess.STARTF_USESHOWWINDOW
    startup.wShowWindow=subprocess.SW_HIDE

def record(dest,data):
    dest.write_text(json.dumps(data,ensure_ascii=False,indent=2),encoding='utf8')

def percentile(arr,p):
    return sorted(arr)[min(len(arr)-1,int(len(arr)*p))] if arr else None

def run(name,extra=()):
    dst=out/name
    dst.mkdir()
    env=os.environ.copy()
    env.pop('OPENAI_API_KEY',None)
    runtime=ROOT/'tests/runtime/review'/out.name/name
    if opts.cache_session and opts.mode=='frames':
        assert opts.cache_session.isidentifier()
        runtime=ROOT/'tests/runtime/review'/'frames'/opts.cache_session
    warm=any(runtime.rglob('pipelines.*.cache')) if runtime.exists() else False
    env.update(APPDATA=str(runtime/'appdata'),LOCALAPPDATA=str(runtime/'local'))
    video=['--windowed','--position','-32000,-32000','--resolution',opts.resolution]
    target=dst/'release_acceptance.json'
    if opts.mode in ['art','film']:
        cmd=[str(engine),'--main-pack',str(exe),*video,'--script','res://scripts/qa/seat_art_review.gd','--','--qa','--compare','--evidence='+str(dst)]
        if opts.mode=='film': cmd.append('--film')
        target=dst/'seat_art_review.json'
    else:
        flags=['--headless'] if opts.mode=='routes' else video
        cmd=[str(exe),*flags,'--quit-after','1000000','--','--qa','--acceptance','--seat',*extra,'--report='+str(target),'--evidence='+str(dst)]
        if opts.mode=='frames':
            if opts.line == 'counter':
                cmd.remove('--seat')
                cmd.extend(['--perf-only','--before-reveal'])
            else:
                cmd.extend(['--perf-only','--'+opts.line,'--city','--book'])
            if opts.reduced: cmd.append('--reduced')
    begin=time.monotonic()
    proc=subprocess.run(cmd,cwd=exe.parent,env=env,startupinfo=startup,creationflags=getattr(subprocess,'CREATE_NO_WINDOW',0),
        stdout=subprocess.PIPE,stderr=subprocess.STDOUT,timeout=780,encoding='utf8',errors='replace')
    elapsed=time.monotonic()-begin
    (dst/'renderer.log').write_text(proc.stdout,encoding='utf8')
    data=json.loads(target.read_text(encoding='utf8')) if target.exists() else {}
    passed=proc.returncode==0 and data.get('completed') and data.get('failures')==[] and 'ERROR:' not in proc.stdout
    result=dict(passed=bool(passed),seconds=round(elapsed,3),exit_code=proc.returncode,checks=data.get('checks'),exe_sha256=digest)
    if opts.mode=='routes':
        traces=data.get('chapter2',{})
        expected='courtesy' if name=='witness' else name
        seal=traces.get(expected,{}).get('seal',{})
        result.update(seal=seal.get('name'),count=len(seal.get('roster',{})))
        result['passed'] &= seal.get('name')==expected and result['count']==15
        if expected!='ordinary':
            parent=traces.get('ordinary',{}).get('seal',{})
            child=traces.get(expected,{}).get('mother',{})
            result['passed'] &= bool(child and parent) and parent.get('hash')==child.get('seal')
    if opts.mode=='frames' and passed:
        result['existing_pipeline_cache']=warm
        summary=data['performance']
        numbers=[x['first_draw_ms'] for x in data['operations'] if 'first_draw_ms' in x]
        result['reloads']=[x for x in data['operations'] if 'load_ms' in x]
        slow=[a for a in data['frame_outliers'] if a['ms']>50.]
        count=sum(x['frames'] for x in summary.values())
        seconds=sum(x['sample_seconds'] for x in summary.values())
        result.update(fps=round(count/seconds,2),frames=count,over50=len(slow),input_to_first_draw_ms={'p50':percentile(numbers,.5),'p95':percentile(numbers,.95),'max':max(numbers,default=None)},
            adapter=data['adapter'],window=data['window'],render_target=data['render_target'],native_dpi=data.get('native_dpi'),quality=data.get('render_method'),
            reduced=opts.reduced,mode=opts.line,phase_samples=summary,startup=data['startup'],frame_totals=data.get('frame_totals',{}))
        for row in slow:
            row['interval']='transition' if row['from_phase']!=row['to_phase'] else 'overlaps_save' if row['pending_save'] else 'same_phase'
        record(dst/'over_50ms.json',slow)
    record(dst/'summary.json',result)
    print(name,result['passed'],result.get('checks'),round(elapsed,1),flush=True)
    if not passed: print(proc.stdout[-800:])
    return result

if opts.mode=='routes':
    routes={'ordinary':[],'forever':['--forever','--city'],'successor':['--successor','--book'],'joint':['--joint','--book','--city'],
            'courtesy':['--courtesy'],'witness':['--courtesy','--witness','--city']}
    with concurrent.futures.ThreadPoolExecutor(max_workers=opts.jobs) as pool:
        jobs={k:pool.submit(run,k,args) for k,args in routes.items()}
        results={k:job.result() for k,job in jobs.items()}
else:
    results={opts.mode:run(opts.mode)}
record(out/'summary.json',results)
if any(not job['passed'] for job in results.values()): raise SystemExit(1)
if opts.mode=='film':
    import av
    src=out/'film'
    dest=out/'The-Last-Seat-30s.mp4'
    with av.open(str(dest),'w',options={'movflags':'+faststart'}) as encoder:
        stream=encoder.add_stream('libx264',rate=24)
        stream.width,stream.height=map(int,opts.resolution.split('x'))
        stream.pix_fmt='yuv420p'
        stream.options={'crf':'15','preset':'medium'}
        for n in range(720):
            with av.open(str(src/f'film_{n:04}.jpg')) as decoder:
                frame=next(decoder.decode(video=0))
                assert frame.width==stream.width and frame.height==stream.height
                frame.pts=n
                frame.time_base=stream.codec_context.time_base or Fraction(1,24)
                for packet in stream.encode(frame): encoder.mux(packet)
        for packet in stream.encode(): encoder.mux(packet)
    with av.open(str(dest)) as movie:
        assert len(movie.streams.audio)==0 and movie.duration==30_000_000
        assert sum(1 for _ in movie.decode(video=0))==720
    print(dest.name,sha(dest))
