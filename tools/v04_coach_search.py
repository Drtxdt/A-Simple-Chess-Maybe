"""Build/run the offline no-ticket proposal search; live Godot must verify output."""
from pathlib import Path
import argparse,json,subprocess,hashlib,os
os.environ.pop('OPENAI_API_KEY',None)
ROOT=Path(__file__).resolve().parents[1]
p=argparse.ArgumentParser(description=__doc__)
p.add_argument('--corpus',default='docs/evidence/v032/coach/frozen_256.json')
p.add_argument('--budget',type=int,default=4000)
p.add_argument('--width',type=int,default=48)
p.add_argument('--cap',type=int,default=256)
p.add_argument('--start',type=int,default=0)
p.add_argument('--name',default='v04_coach_proposals')
p.add_argument('--no-build',action='store_true')
a=p.parse_args()
out=ROOT/'tests/output';out.mkdir(exist_ok=True)
def key_state(key):
    cells,rest=key.split(']:',1)
    turn,castle,ep,wr,br=map(int,rest.split(':'))
    return {'cells':json.loads(cells+']'),'turn':turn,'castling':castle,'en_passant':ep,'white_relic':wr,'black_relic':br,'halfmove':0,'fullmove':1}
def state_line(s):
    if s.get('white_ticket',0) or s.get('black_ticket',0):raise ValueError('Native proposal model rejects tickets')
    return ' '.join(map(str,s['cells']+[s['turn'],s['castling'],s['en_passant'],s['white_relic'],s['black_relic'],s['halfmove'],s['fullmove']]))
graph=json.loads((ROOT/'assets/data/coach_graph.json').read_text(encoding='utf-8'))['variants']['first']
cache=ROOT/'assets/data/coach_proofs_v04.json'
if cache.exists():
    book=json.loads(cache.read_text(encoding='utf-8'))
    candidates=book.get('candidates',{})
    if book.get('format')==1:
        for signature,line in book['proofs'].items():
            parts=json.loads(signature)
            if parts[4:8]==['guided','first',0,[]]:candidates.setdefault(parts[1],[]).append(line)
    for position,choices in candidates.items():
        if ':tickets:' in position:continue
        entries=graph['black'].setdefault(position,[])
        for line in choices:
            if not any(e['line']==line for e in entries):entries.append({'line':line})
corpus=json.loads((ROOT/a.corpus).read_text(encoding='utf-8'))
cases=corpus['cases'][a.start:a.start+a.cap]
lines=[str(len(graph['white']))]
for key,move in graph['white'].items():lines.append(state_line(key_state(key))+' '+move)
lines.append(str(sum(len(x) for x in graph['black'].values())))
for key,proofs in graph['black'].items():
    for proof in proofs:lines.append(state_line(key_state(key))+' '+str(len(proof['line']))+' '+' '.join(proof['line']))
lines.append(str(len(cases)))
for case in cases:
    s=case['state'];lines.append(state_line(s));lines.append(str(len(s['repetition'])))
    for key,count in s['repetition'].items():lines.append(state_line(key_state(key))+' '+str(count))
input_file=out/(a.name+'.txt');input_file.write_text('\n'.join(lines)+'\n',encoding='utf-8')
source=ROOT/'tools/v04_coach_search.cpp';exe=out/'v04_coach_search.exe'
if not a.no_build:subprocess.run(['D:/msys2/mingw64/bin/g++.exe','-O3','-std=c++17','-static','-o',str(exe),str(source)],check=True)
result_file=out/(a.name+'.lines')
with (out/(a.name+'.log')).open('w',encoding='utf-8') as log:
    subprocess.run([str(exe),str(input_file),str(result_file),str(a.budget),str(a.width)],stdout=log,stderr=subprocess.STDOUT,check=True)
results=[]
for raw in result_file.read_text().splitlines():
    parts=raw.split();case=cases[int(parts[0])]
    results.append({'id':case.get('id',''),'state':case['state'],'intent':corpus['intent'],'line':parts[1:]})
result={'source_sha256':hashlib.sha256(source.read_bytes()).hexdigest(),'budget_ms':a.budget,'beam_width':a.width,
        'warning':'Untrusted native proposals only; production replay still required','cases':results}
(out/(a.name+'.json')).write_text(json.dumps(result,separators=(',',':')),encoding='utf-8')
print(json.dumps({'cases':len(results),'proposals':sum(bool(r['line']) for r in results)}))
