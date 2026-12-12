"""Inspect the actual release renderer and gameplay, with isolated QA saves."""
from pathlib import Path
import argparse, ctypes, hashlib, json, os, subprocess, time

root=Path(__file__).resolve().parents[1]
version=json.loads((root/'tools/build-lock.json').read_text())['version']
parser=argparse.ArgumentParser()
parser.add_argument('--exe',type=Path,default=root/f'builds/A-Simple-Chess-Maybe-{version}-Windows/A-Simple-Chess-Maybe.exe')
parser.add_argument('--out',type=Path,default=root/'docs/evidence/v03/final_gpu')
parser.add_argument('--offscreen',action='store_true')
parser.add_argument('--route',choices=['watch','seat','final','profiles','story',''],default='')
parser.add_argument('--resolution',default='1920x1080')
parser.add_argument('--timeout',type=int,default=1200)
parser.add_argument('--line',nargs='*',default=[],choices=['city','book','reduced','forever','successor','joint','courtesy','ordinary','witness'])
args=parser.parse_args()
exe=args.exe.resolve()
destination=args.out.resolve()
assert destination.is_relative_to(root), 'Evidence must stay inside this project'
destination.mkdir(parents=True,exist_ok=True)
(destination/'release_acceptance.json').unlink(missing_ok=True)
env=os.environ.copy()
env.pop('OPENAI_API_KEY',None)
env['APPDATA']=str(root/'tests/runtime/capture/appdata')
env['LOCALAPPDATA']=str(root/'tests/runtime/capture/local')
startup=None
if args.offscreen and os.name=='nt':
    startup=subprocess.STARTUPINFO()
    startup.dwFlags |= subprocess.STARTF_USESHOWWINDOW
    startup.wShowWindow=subprocess.SW_HIDE
position = ['--position','-32000,-32000'] if args.offscreen else []
route = ['--'+args.route] if args.route else []
route.extend('--'+s for s in args.line)
process=subprocess.Popen([str(exe),'--windowed',*position,'--resolution',args.resolution,'--','--qa','--capture',*route,
                        '--evidence='+str(destination),'--report='+str(destination/'release_acceptance.json')],
                       cwd=str(exe.parent),startupinfo=startup,env=env,stdout=subprocess.PIPE,stderr=subprocess.PIPE,text=True,encoding='utf-8',errors='replace',
                       creationflags=subprocess.CREATE_NO_WINDOW if os.name=='nt' else 0)
window_metadata=[]
if os.name=='nt':
    # Inspect only this game's window; no display setting or input is changed.
    from ctypes import wintypes
    user32=ctypes.windll.user32
    user32.SetThreadDpiAwarenessContext.argtypes=[ctypes.c_void_p]
    user32.SetThreadDpiAwarenessContext(ctypes.c_void_p(-4))
    user32.GetDpiForWindow.argtypes=[wintypes.HWND]
    user32.GetClientRect.argtypes=[wintypes.HWND,ctypes.POINTER(wintypes.RECT)]
    callback_type=ctypes.WINFUNCTYPE(wintypes.BOOL,wintypes.HWND,wintypes.LPARAM)
    @callback_type
    def inspect_window(hwnd,_):
        pid=wintypes.DWORD()
        user32.GetWindowThreadProcessId(hwnd,ctypes.byref(pid))
        if pid.value==process.pid and user32.IsWindowVisible(hwnd):
            rect=wintypes.RECT()
            user32.GetClientRect(hwnd,ctypes.byref(rect))
            window_metadata.append({'dpi':user32.GetDpiForWindow(hwnd),'client_pixels':[rect.right-rect.left,rect.bottom-rect.top]})
        return True
    for _ in range(20):
        user32.EnumWindows(inspect_window,0)
        if window_metadata or process.poll() is not None: break
        time.sleep(.1)
try:
    stdout,stderr=process.communicate(timeout=args.timeout)
except subprocess.TimeoutExpired:
    process.kill()
    stdout,stderr=process.communicate()
    (destination/'release_capture.log').write_text(stdout+stderr,encoding='utf-8')
    raise
log=stdout+stderr
(destination/'release_capture.log').write_text(log,encoding='utf-8')
report=json.loads((destination/'release_acceptance.json').read_text(encoding='utf-8'))
report['exe_sha256']=hashlib.sha256(exe.read_bytes()).hexdigest()
report['window_metadata']=window_metadata
report['requested_resolution']=args.resolution
report['driver']='Production scene through the exported acceptance script; native mouse/keyboard evidence is separate.'
(destination/'release_acceptance.json').write_text(json.dumps(report,ensure_ascii=False,indent=2),encoding='utf-8')
print(json.dumps({k: report.get(k) for k in ['completed','checks','failures','exe_sha256','requested_resolution','window_metadata']},ensure_ascii=False))
raise SystemExit(process.returncode or bool(report['failures']) or ('ERROR:' in log))
