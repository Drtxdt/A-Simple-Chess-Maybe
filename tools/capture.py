"""Inspect the actual release renderer and gameplay, with isolated QA saves."""
from pathlib import Path
import hashlib, json, os, subprocess

root=Path(__file__).resolve().parents[1]
exe=root/'builds/A-Simple-Chess-Maybe-0.2.0-Windows/A-Simple-Chess-Maybe.exe'
destination=root/'docs/evidence/v02_windows'
destination.mkdir(exist_ok=True)
(destination/'release_acceptance.json').unlink(missing_ok=True)
env=os.environ.copy()
env['APPDATA']=str(root/'tests/runtime/appdata')
env['LOCALAPPDATA']=str(root/'tests/runtime/local')
process=subprocess.run([str(exe),'--windowed','--resolution','1920x1080','--','--qa','--capture',
                        '--evidence='+str(destination),'--report='+str(destination/'release_acceptance.json')],
                       cwd=str(exe.parent),env=env,capture_output=True,text=True,encoding='utf-8',errors='replace',
                       creationflags=subprocess.CREATE_NO_WINDOW,timeout=90)
log=process.stdout+process.stderr
(destination/'release_capture.log').write_text(log,encoding='utf-8')
report=json.loads((destination/'release_acceptance.json').read_text(encoding='utf-8'))
report['exe_sha256']=hashlib.sha256(exe.read_bytes()).hexdigest()
(destination/'release_acceptance.json').write_text(json.dumps(report,ensure_ascii=False,indent=2),encoding='utf-8')
print(json.dumps(report,ensure_ascii=False))
raise SystemExit(process.returncode or bool(report['failures']) or ('ERROR:' in log))
