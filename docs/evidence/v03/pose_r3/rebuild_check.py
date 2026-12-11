"""Regenerate authored resources in an empty isolated directory and compare bytes."""
from pathlib import Path
import datetime, hashlib, json, shutil, subprocess, sys

ROOT = Path(__file__).resolve().parents[4]
OUT = Path(__file__).resolve().parent
stage = ROOT / 'tests/runtime/pose_r3' / ('rebuild_' + datetime.datetime.now().strftime('%Y%m%d_%H%M%S'))
(stage / 'tools').mkdir(parents=True)
for name in ('author_scene.py', 'carving.py', 'author_art_gallery.py', 'author_coach_ui.py'):
    shutil.copy2(ROOT / 'tools' / name, stage / 'tools' / name)
result = subprocess.run([sys.executable, '-X', 'utf8', str(stage / 'tools/author_scene.py')],
                        cwd=stage, capture_output=True, text=True, encoding='utf-8', check=True)
rows = []
for source in sorted(stage.rglob('*')):
    if source.suffix not in ('.obj', '.tres', '.tscn'):
        continue
    relative = source.relative_to(stage).as_posix()
    target = ROOT / relative
    digest = hashlib.sha256(source.read_bytes()).hexdigest()
    current = hashlib.sha256(target.read_bytes()).hexdigest() if target.exists() else None
    rows.append({'resource': relative, 'generated_sha256': digest, 'production_sha256': current, 'identical': digest == current})
report = {'scope': 'Full static scene/model/material generation in empty temporary directory; no production writes',
          'stage': str(stage), 'checked': len(rows), 'mismatches': [row for row in rows if not row['identical']], 'resources': rows}
(OUT / 'rebuild.json').write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding='utf-8')
(OUT / 'rebuild.log').write_text(result.stdout + result.stderr, encoding='utf-8')
print(json.dumps({'checked': len(rows), 'mismatches': report['mismatches']}, ensure_ascii=False))
raise SystemExit(1 if report['mismatches'] else 0)
