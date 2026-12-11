"""Build an offline KBN versus K distance table from public Syzygy computed data.

Development-only: Fathom probes the source tables. The game reads only our
fixed-width, symmetry-reduced distance data, never Python or a network service.
"""
from pathlib import Path
import hashlib, json, subprocess, urllib.request

ROOT = Path(__file__).resolve().parents[1]
CACHE = ROOT / 'tools' / 'tablebase_cache'
CACHE.mkdir(exist_ok=True)
SOURCES = {}
for name in ('KBNvK.rtbw', 'KBNvK.rtbz', 'KBvK.rtbw', 'KNvK.rtbw'):
    path = CACHE / name
    url = 'https://tablebase.lichess.ovh/tables/standard/3-4-5-' + ('wdl/' if name.endswith('w') else 'dtz/') + name
    if not path.exists():
        request = urllib.request.Request(url, headers={'User-Agent': 'TheLastCourtesy-development/0.1'})
        with urllib.request.urlopen(request, timeout=45) as response:
            data = response.read(2_000_000)
        path.write_bytes(data)
    SOURCES[name] = {'url': url, 'sha256': hashlib.sha256(path.read_bytes()).hexdigest(), 'bytes': path.stat().st_size}

dest = ROOT / 'assets' / 'data'
dest.mkdir(exist_ok=True)
commit = 'c9c6fef0dddc05d2e242c183acf5833149ab676d'
fathom = ROOT / 'tools' / 'fathom'
if not fathom.exists():
    subprocess.run(['git', 'clone', 'https://github.com/jdart1/Fathom.git', str(fathom)], check=True)
subprocess.run(['git', '-C', str(fathom), 'checkout', commit], check=True)
subprocess.run(['gcc', '-O3', '-std=c11', '-DTB_NO_THREADS', '-static', '-I'+str(fathom/'src'),
                str(ROOT/'tools/make_endgame.c'), '-o', str(CACHE/'extract.exe')], check=True)
subprocess.run([str(CACHE/'extract.exe'), str(CACHE), str(dest/'kbnk.bin')], check=True)
result = (dest/'kbnk.bin').read_bytes()
manifest = {'format': 'KBNK-v1, turn(black0/white1), weak triangle, black king, bishop, knight; 0 draw, 255 invalid, distance+1 otherwise',
            'weak_squares': [0,1,2,3,9,10,11,18,19,27], 'positions': len(result)-result.count(255), 'bytes': len(result),
            'sha256': hashlib.sha256(result).hexdigest(), 'sources': SOURCES,
            'generator': {'name':'Fathom','license':'MIT','commit':commit,'url':'https://github.com/jdart1/Fathom'}}
(dest / 'kbnk_provenance.json').write_text(json.dumps(manifest, indent=2), encoding='utf-8')
(dest / 'FATHOM-LICENSE.txt').write_bytes((fathom/'LICENSE').read_bytes())
print(json.dumps(manifest), flush=True)
