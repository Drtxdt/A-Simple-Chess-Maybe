"""Capture the source scene on the GPU in a hidden, isolated test process."""
from pathlib import Path
import os
import subprocess
import time
import argparse

ROOT = Path(__file__).resolve().parents[1]
if __name__ == '__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('--out',type=Path,default=ROOT/'tests/output/v04_visual')
    args=parser.parse_args()
    env = os.environ.copy()
    env.pop('OPENAI_API_KEY', None)
    env['APPDATA'] = str(ROOT/'tests/runtime/v04_visual/appdata')
    env['LOCALAPPDATA'] = str(ROOT/'tests/runtime/v04_visual/local')
    output=args.out.resolve()
    assert output.is_relative_to(ROOT)
    output.mkdir(parents=True,exist_ok=True)
    startup=subprocess.STARTUPINFO()
    startup.dwFlags |= subprocess.STARTF_USESHOWWINDOW
    startup.wShowWindow=subprocess.SW_HIDE
    command=['D:/Godot_v4.7.2/Godot_v4.7.2-stable_win64_console.exe','--path',str(ROOT),'--position','-32000,-32000','--resolution','1280x720','--script','tests/v04_visual_probe.gd','--','--qa','--out='+str(output)]
    with (output/'run.log').open('w',encoding='utf-8') as stream:
        result=subprocess.run(command,env=env,cwd=ROOT,stdout=stream,stderr=subprocess.STDOUT,timeout=120,startupinfo=startup,creationflags=subprocess.CREATE_NO_WINDOW)
    log=(output/'run.log').read_text(encoding='utf-8')
    print(log)
    raise SystemExit(0 if result.returncode==0 and 'visual probe complete' in log and 'SCRIPT ERROR' not in log else 1)
