"""Rebuild after author_scene.py and v05_art.py. Does not require Blender."""
from pathlib import Path
import re
ROOT=Path(__file__).resolve().parents[1]
def save(path,text): (ROOT/path).write_text(text.rstrip()+'\n',encoding='utf8',newline='\n')
import runpy
runpy.run_path(str(ROOT/'tools/author_scorebook.py'))
sc=(ROOT/'scenes/main.tscn').read_text(encoding='utf8')
sc=re.sub(r'^.*id="king_\w+"\]\n','',sc,flags=re.M)
sc=sc.split('\n; King desk\n')[0].rstrip()+'\n\n; King desk\n'
refs=''
for name,file in [('Scorebook','scorebook'),('Volume','world/volume'),('Supper','world/supper'),('FieldBox','world/field_box'),('NorthPass','world/north_pass')]:
 refs+=f'[ext_resource type="PackedScene" path="res://scenes/{file}.tscn" id="king_{name}"]\n'
 parent='UI/Root' if name=='Scorebook' else 'World'
 sc+=f'[node name="{name}" parent="{parent}" instance=ExtResource("king_{name}")]\nvisible = false\n'
 if name=='Volume':sc+='scale = Vector3(0.77,1,0.77)\n'
sc=sc.replace('[gd_scene format=3]\n','[gd_scene format=3]\n'+refs)
save('scenes/main.tscn',sc)
for name in ['volume']:
 p=f'scenes/world/{name}.tscn'
 s=(ROOT/p).read_text(encoding='utf8')
 if 'royal_paper' not in s:
  s=s.replace('[gd_scene format=3]','[gd_scene format=3]\n[ext_resource type="Shader" path="res://assets/shaders/royal_paper.gdshader" id="royal_paper"]')
  s=re.sub(r'\[sub_resource type="StandardMaterial3D" id="vellum"\].*?\n\n','[sub_resource type="ShaderMaterial" id="vellum"]\nshader = ExtResource("royal_paper")\n\n',s,flags=re.S)
 save(p,s)

# A complete rebuild may have older literal scene labels. Every authored UI
# node has a stable path, independent of the current translated text.
import json
for path,labels in json.loads((ROOT/'tools/label_keys.json').read_text(encoding='utf8')).items():
 blocks=(ROOT/path).read_text(encoding='utf8').split('[node ')
 found=set()
 for i,block in enumerate(blocks[1:],1):
  match=re.search(r'name="([^"]+)"[^\n]*parent="([^"]+)"',block)
  if not match:continue
  key=match[2]+'/'+match[1]
  if key in labels:
   blocks[i]=re.sub(r'^text = ".*"$','text = "'+labels[key]+'"',block,flags=re.M)
   found.add(key)
 assert found==set(labels),(path,found^set(labels))
 save(path,'[node '.join(blocks))
