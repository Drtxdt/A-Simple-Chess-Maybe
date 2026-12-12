"""Freeze held-out cohorts, then evaluate unchanged production code and replay traces."""
from pathlib import Path
from concurrent.futures import ThreadPoolExecutor
import argparse,hashlib,json,os,subprocess,time

ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'docs/evidence/v04/coach'
p=argparse.ArgumentParser(description=__doc__)
p.add_argument('--generate',action='store_true',help='Freeze all three cohorts without evaluating rescue')
p.add_argument('--evaluate',action='store_true',help='Evaluate fixed corpus and the already frozen cohorts')
p.add_argument('--jobs',type=int,choices=(1,2,3,4),default=3)
p.add_argument('--budget',type=int,default=500)
p.add_argument('--label',default='',help='Separate output label for an explicitly documented later implementation')
p.add_argument('--allow-source-change',action='store_true',help='Preserve frozen cohorts but document a later implementation; never regenerate them')
a=p.parse_args()
engine=os.environ.get('GODOT_EXE','D:/Godot_v4.7.2/Godot_v4.7.2-stable_win64_console.exe')
plan=json.loads((OUT/'cohort_plan.json').read_text(encoding='utf-8'))
tracked=['scripts/core/'+s+'.gd' for s in ('board_state','rules','chess_ai','opponent_policy','coach_solver','coach_session','coach_history','opening_freedom','endgame_guide','rook_guide')]
tracked+=['assets/data/coach_graph.json','assets/data/coach_proofs_v04.json','assets/data/krk.bin']
def digest(path):return hashlib.sha256(path.read_bytes()).hexdigest()
def fingerprints():return {name:digest(ROOT/name) for name in tracked}
def run(name,script,arguments):
    env=os.environ.copy();env.pop('OPENAI_API_KEY',None)
    env['APPDATA']=str(ROOT/'tests/runtime/v04_coach'/name/'appdata')
    env['LOCALAPPDATA']=str(ROOT/'tests/runtime/v04_coach'/name/'local')
    start=time.monotonic()
    result=subprocess.run([engine,'--headless','--path',str(ROOT),'--script',script,'--','--qa',*arguments],cwd=ROOT,env=env,capture_output=True,text=True,encoding='utf-8',errors='replace',timeout=3600)
    log=result.stdout+result.stderr
    (OUT/(name+'.log')).write_text(log,encoding='utf-8')
    passed=result.returncode==0 and not any(x in log for x in ('SCRIPT ERROR:','\nERROR:','FAIL '))
    report={'name':name,'passed':passed,'seconds':round(time.monotonic()-start,3),'returncode':result.returncode}
    print(json.dumps(report),flush=True)
    return report
before=fingerprints()
started=time.time()
reports=[]
if a.generate:
    if (OUT/'cohort_freeze.json').exists():
        raise SystemExit('The original pre-evaluation manifest is immutable. Use --evaluate.')
    def generate(seed):
        target=OUT/f'cohort_{seed}.json'
        if target.exists():return {'name':f'generate_{seed}','passed':True,'existing_frozen_file':True}
        return run(f'generate_{seed}','tests/v04_coach_cohorts.gd',[f'--seed={seed}'])
    with ThreadPoolExecutor(max_workers=a.jobs) as pool:reports=list(pool.map(generate,plan['seeds']))
    if all(r['passed'] for r in reports) and before==fingerprints():
        freeze={'plan_sha256':digest(OUT/'cohort_plan.json'),'frozen_epoch':time.time(),'production_sha256':before,
                'rescue_evaluated':False,'cohorts':{str(seed):digest(OUT/f'cohort_{seed}.json') for seed in plan['seeds']},'generation':reports}
        (OUT/'cohort_freeze.json').write_text(json.dumps(freeze,indent=2),encoding='utf-8')
    else:raise SystemExit('Cohort generation failed or source changed; no valid freeze manifest written')
if a.evaluate:
    freeze=json.loads((OUT/'cohort_freeze.json').read_text(encoding='utf-8'))
    fixed=ROOT/'docs/evidence/v032/coach/frozen_256.json'
    if digest(fixed)!='c6ec0de2baee1998a084e83b1e2b419a5508fbe68d24c517a95eb3dda0eb6785':
        raise SystemExit('Historical positions changed')
    if digest(OUT/'cohort_plan.json')!=freeze['plan_sha256']:
        raise SystemExit('Predeclared cohort contract changed')
    harness=[ROOT/'tests/v04_coach_frozen.gd',ROOT/'tests/v04_coach_replay.gd',Path(__file__).resolve()]
    harness_sha={str(path.relative_to(ROOT).as_posix()):digest(path) for path in harness}
    if before!=freeze['production_sha256'] and not a.allow_source_change:raise SystemExit('Production differs from the pre-evaluation freeze; review and document before continuing')
    for seed in plan['seeds']:
        if digest(OUT/f'cohort_{seed}.json')!=freeze['cohorts'][str(seed)]:raise SystemExit('Frozen cohort changed')
    jobs=[('fixed','res://docs/evidence/v032/coach/frozen_256.json')]
    jobs += [(str(seed),f'res://docs/evidence/v04/coach/cohort_{seed}.json') for seed in plan['seeds']]
    def evaluate(job):
        name,source=job;name=(a.label+'_'+name) if a.label else name;output=f'res://docs/evidence/v04/coach/result_{name}.json'
        report=run('evaluate_'+name,'tests/v04_coach_frozen.gd',[f'--budget={a.budget}',f'--input={source}',f'--output={output}'])
        replay=run('replay_'+name,'tests/v04_coach_replay.gd',[f'--input={output}'])
        data=json.loads((OUT/f'result_{name}.json').read_text(encoding='utf-8'))
        report.update(in_place=data['in_place'],cases=data['cases'],failures=data['failures'],replay_passed=replay['passed'])
        return report
    with ThreadPoolExecutor(max_workers=a.jobs) as pool:reports=list(pool.map(evaluate,jobs))
    unchanged=before==fingerprints() and all(digest(ROOT/path)==sha for path,sha in harness_sha.items())
    result={'started_epoch':started,'completed_epoch':time.time(),'budget_ms':a.budget,'jobs':a.jobs,'source_sha256':before,'source_unchanged':unchanged,
            'evaluation_sha256':harness_sha,'fixtures_sha256':{'fixed':digest(fixed),**freeze['cohorts']},
            'generation_source_sha256':freeze['production_sha256'],'changed_since_freeze':[key for key in before if before[key]!=freeze['production_sha256'][key]],
            'training_resource_unchanged':before['assets/data/coach_proofs_v04.json']==freeze['production_sha256']['assets/data/coach_proofs_v04.json'],'results':reports}
    (OUT/(('verification_'+a.label) if a.label else 'verification')).with_suffix('.json').write_text(json.dumps(result,indent=2),encoding='utf-8')
    print(json.dumps(result,indent=2))
    raise SystemExit(0 if unchanged and all(r['passed'] and r['replay_passed'] for r in reports) else 1)
if not a.generate and not a.evaluate:p.error('Select --generate or --evaluate')
