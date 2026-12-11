"""Write an offline contact-sheet index without altering the captured PNG files."""
from pathlib import Path
import html, json, argparse

parser=argparse.ArgumentParser(description=__doc__)
parser.add_argument('evidence',type=Path)
args=parser.parse_args()
output=args.evidence.resolve()
report=json.loads((output/'gallery.json').read_text(encoding='utf-8'))
if (output/'world_gallery.json').exists():
    report['frames']+=json.loads((output/'world_gallery.json').read_text(encoding='utf-8'))['frames']
rows=[]
for frame in report['frames']:
    name=frame['name']
    detail=f"{frame['family']} · {frame['angle']} · {frame['render_target']}"
    if 'elapsed_ms' in frame:
        detail+=f" · {frame['elapsed_ms']} ms · {frame['motion_progress']:.3f}"
    rows.append(f'''<figure data-family="{frame['family']}" data-angle="{frame['angle']}">
      <a href="{name}.png"><img loading="lazy" src="{name}.png" alt="{html.escape(name)}"></a>
      <figcaption>{html.escape(name)}<br>{html.escape(detail)}</figcaption></figure>''')
if (output/'reference_02/gallery.json').exists():
    for frame in report['frames']:
        name=frame['name']
        if frame.get('silhouette') or not (output/'reference_02'/(name+'.png')).exists(): continue
        for folder,label in [('reference_02/','0.2 · 1223710'),('','0.3 · 当前资产')]:
            rows.append(f'''<figure data-family="comparison" data-angle="comparison"><a href="{folder}{name}.png">
              <img loading="lazy" src="{folder}{name}.png" alt="{html.escape(label+' '+name)}"></a>
              <figcaption>{html.escape(label+' · '+name)} · 同一相机/灯光</figcaption></figure>''')
page='''<!doctype html><meta charset="utf-8"><meta name="viewport" content="width=device-width">
<title>0.3 实际 Godot 资产检查</title>
<style>
body{margin:24px;background:#eee9da;color:#252722;font:16px system-ui,sans-serif}
p{max-width:980px;line-height:1.6}nav{position:sticky;top:0;background:#eee9da;padding:12px 0;z-index:1}
button{font:inherit;padding:8px 14px;margin:3px;border:1px solid #88816b;background:#f8f4e9;cursor:pointer}
button:focus,button:hover{outline:2px solid #765128}main{display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:18px}
figure{margin:0;min-width:0}img{width:100%;display:block}figcaption{font-size:13px;padding:8px 2px;overflow-wrap:anywhere}
[hidden]{display:none!important}@media(max-width:900px){main{grid-template-columns:1fr}}
</style><h1>0.3 实际 Godot 资产检查</h1>
<p>原生 Windows Vulkan 渲染，同游戏模型。1920×1080 与 1024×576 两尺寸；三个世界、两阵营、两个游戏机位。
黑白轮廓隐藏字形。人物五个时间点为可定位姿态；连续动作行由实际 Tween 播放，记录原始时间与进度。
这是独立资产检查台，不能代替最终游戏操作验收，也不是玩家识别率。</p>
<nav><button onclick="show('all')">全部</button><button onclick="show('hall')">厅堂</button>
<button onclick="show('ink')">入墨</button><button onclick="show('death')">黑水</button>
<button onclick="show('seated')">入席</button><button onclick="show('overhead')">俯视</button>
<button onclick="show('actor')">记忆动作</button><button onclick="show('continuous_actor')">连续拿放</button></nav>
<nav><button onclick="show('world_seated')">完整世界 · 入席</button><button onclick="show('world_overhead')">完整世界 · 俯视</button>
<button onclick="show('comparison')">0.2 / 0.3 同机位</button></nav>
<main>'''+''.join(rows)+'''</main><script>
function show(value){document.querySelectorAll('figure').forEach(x=>x.hidden=value!=='all'&&x.dataset.family!==value&&x.dataset.angle!==value)}
</script>'''
(output/'index.html').write_text(page,encoding='utf-8')
print('Contact sheet:',len(rows),'unmodified frames')
