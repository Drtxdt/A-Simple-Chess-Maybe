"""Compare actual renderer silhouettes, preserving projected size and base alignment.

IoU measures shape overlap, not human recognition or a pass/fail quality score.
"""
from pathlib import Path
import argparse, itertools, json
from PIL import Image

parser=argparse.ArgumentParser(description=__doc__)
parser.add_argument('evidence',type=Path)
args=parser.parse_args()
output=args.evidence.resolve()
gallery=json.loads((output/'gallery.json').read_text(encoding='utf-8'))
groups={}
for record in gallery['masks']:
    side,kind=record['piece'].split('_')
    key=(record['family'],side,record['angle'])
    image=Image.open(output/record['file']).convert('RGB')
    pixels=image.load()
    occupied={(x,y) for y in range(image.height) for x in range(image.width)
              if max(pixels[x,y])<80}
    if not occupied:
        raise SystemExit('Empty silhouette: '+record['file'])
    low_x=min(p[0] for p in occupied)
    high_x=max(p[0] for p in occupied)
    low_y=min(p[1] for p in occupied)
    high_y=max(p[1] for p in occupied)
    centre=(low_x+high_x)//2
    # Preserve actual projected dimensions. Taller kings remain taller than pawns.
    normalized={(x-centre,y-high_y) for x,y in occupied}
    groups.setdefault(key,{})[int(kind)]={'pixels':normalized,'width':high_x-low_x+1,
                                        'height':high_y-low_y+1,'area':len(occupied)}
pairs=[]
dimensions=[]
for (family,side,angle),pieces in groups.items():
    for kind,data in pieces.items():
        dimensions.append({'family':family,'side':side,'angle':angle,'kind':kind,
                           **{k:v for k,v in data.items() if k!='pixels'}})
    for a,b in itertools.combinations(sorted(pieces),2):
        p,q=pieces[a]['pixels'],pieces[b]['pixels']
        pairs.append({'family':family,'side':side,'angle':angle,'a':a,'b':b,
                      'iou':round(len(p&q)/len(p|q),4)})
report={'method':'Renderer silhouettes, glyphs hidden, black/white, threshold <80 in all RGB channels; '
                  'base-centred without scaling. IoU is not a human recognition rate.',
        'groups':len(groups),'silhouettes':len(gallery['masks']),'comparisons':len(pairs),
        'highest_overlap':sorted(pairs,key=lambda row:row['iou'],reverse=True)[:20],
        'dimensions':dimensions,'pairs':pairs}
(output/'silhouette_metrics.json').write_text(json.dumps(report,ensure_ascii=False,indent=2),encoding='utf-8')
print(json.dumps({'groups':report['groups'],'silhouettes':report['silhouettes'],
                  'comparisons':report['comparisons'],'highest_overlap':report['highest_overlap'][:8]},indent=2))
