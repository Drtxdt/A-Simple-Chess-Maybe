"""Run checked-in independent rules fixtures and actual scene/AI acceptance tests."""
from pathlib import Path
import argparse, json, os, subprocess, time

ROOT=Path(__file__).resolve().parents[1]
parser=argparse.ArgumentParser()
parser.add_argument('--packaged',type=Path)
args=parser.parse_args()
lock=json.loads((ROOT/'tools/build-lock.json').read_text())
engine=Path(os.environ.get('GODOT_EXE',lock['engine']))
output=ROOT/'tests/output'
output.mkdir(exist_ok=True)
env=os.environ.copy()
env['APPDATA']=str(ROOT/'tests/runtime/appdata')
env['LOCALAPPDATA']=str(ROOT/'tests/runtime/local')
if not (ROOT/'.godot/global_script_class_cache.cfg').exists():
    imported=subprocess.run([str(engine),'--headless','--path',str(ROOT),'--editor','--import','--quit'],
                            capture_output=True,text=True,encoding='utf-8',errors='replace',env=env,timeout=120)
    (output/'first_import.log').write_text(imported.stdout+imported.stderr,encoding='utf-8')
    if imported.returncode or 'SCRIPT ERROR:' in imported.stderr:
        raise RuntimeError(imported.stdout+imported.stderr)
results=[]
for script in ('rules_test','content_test','endgame_test','flow_test','campaign_test','demo_test','ai_loop_test','ink_reversal_proof','routes_input_test','presentation_test'):
    started=time.monotonic()
    timing=['--fixed-fps','60'] if script == 'presentation_test' else []
    result=subprocess.run([str(engine),'--headless',*timing,'--path',str(ROOT),'--script','tests/'+script+'.gd',
                           '--quit-after','100000','--','--qa'],capture_output=True,text=True,encoding='utf-8',errors='replace',env=env,timeout=120)
    log=result.stdout+result.stderr
    (output/(script+'.log')).write_text(log,encoding='utf-8')
    ok=result.returncode==0 and not any(t in log for t in ('SCRIPT ERROR:','\nERROR:','FAIL:','FAIL '))
    results.append({'test':script,'passed':ok,'seconds':round(time.monotonic()-started,2)})
    print(script, 'PASS' if ok else 'FAIL',flush=True)
    if not ok:print(log[-5000:],flush=True)
if args.packaged:
    executable=args.packaged.resolve()
    report=output/'packaged_campaign.json'
    report.unlink(missing_ok=True)
    result=subprocess.run([str(executable),'--headless','--quit-after','30000','--','--qa','--acceptance',
                           '--report='+str(output/'packaged_campaign.json')],cwd=str(executable.parent),
                          capture_output=True,text=True,encoding='utf-8',errors='replace',env=env,timeout=60)
    log=result.stdout+result.stderr
    (output/'packaged_campaign.log').write_text(log,encoding='utf-8')
    ok=result.returncode==0 and report.exists() and not json.loads(report.read_text()).get('failures') and 'ERROR:' not in log
    results.append({'test':'packaged_campaign','passed':ok})
    print('packaged_campaign','PASS' if ok else 'FAIL',flush=True)
    if not ok:print(log[-5000:],flush=True)
(output/'verification.json').write_text(json.dumps(results,indent=2),encoding='utf-8')
raise SystemExit(0 if all(r['passed'] for r in results) else 1)
