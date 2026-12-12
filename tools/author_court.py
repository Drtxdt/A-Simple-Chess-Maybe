"""Rebuild after author_scene.py and v05_art.py. Does not require Blender."""
from pathlib import Path
import re
ROOT=Path(__file__).resolve().parents[1]
def save(path,text): (ROOT/path).write_text(text.rstrip()+'\n',encoding='utf8',newline='\n')
ink='Color(0.18,0.093,0.058,1)'
red='Color(0.51,0.097,0.047,1)'
tan='Color(0.36,0.205,0.108,1)'
lines=['''[gd_scene format=3]

[sub_resource type="StyleBoxEmpty" id="Blank"]

[sub_resource type="StyleBoxFlat" id="Sel"]
bg_color = Color(0.46,0.087,0.042,0.078)
border_color = Color(0.55,0.095,0.046,0.83)
border_width_left = 4
content_margin_left = 12.0
content_margin_right = 0.0
content_margin_top = 0.0
content_margin_bottom = 0.0

[sub_resource type="StyleBoxFlat" id="Focus"]
draw_center = false
border_width_bottom = 2
border_color = Color(0.52,0.13,0.05,0.61)
content_margin_left = 0.0

[node name="Scorebook" type="Control"]
visible = false
anchors_preset = 15
anchor_right = 1.0
anchor_bottom = 1.0''']
def node(name,x,y,w,h,size,color=ink,button=False,center=False,toggle=False):
 kind='Button' if button else 'Label'
 lines.append(f'''
[node name="{name}" type="{kind}" parent="."]
offset_left = {x}.0
offset_top = {y}.0
offset_right = {x+w}.0
offset_bottom = {y+h}.0
theme_override_font_sizes/font_size = {size}
theme_override_colors/font_color = {color}''')
 if not button:
  lines.append('vertical_alignment = 1\nhorizontal_alignment = '+str(int(center)))
  if name=='Note':lines.append('autowrap_mode = 3')
  return
 for state in ['hover','pressed','focus','hover_pressed','disabled']:
  lines.append(f'theme_override_colors/font_{state}_color = '+(tan if state=='disabled' else red))
 for state,box in [('focus','Focus'),('normal','Blank'),('pressed','Sel'),('hover_pressed','Sel'),('hover','Sel'),('disabled','Blank')]:
  lines.append(f'theme_override_styles/{state} = SubResource("{box}")')
 lines.append('alignment = '+str(int(center))+'\ntoggle_mode = '+str(toggle).lower())
node('Caption',292,173,391,42,18,tan)
node('Title',285,217,440,82,54)
for i in range(5):node(f'Index{i}',287,318+i*61,416,52,25,button=True,toggle=True)
node('Note',285,631,422,62,19,tan)
node('Close',284,698,223,42,20,red,True)
node('Folio',908,175,424,58,28,red)
node('Blurb',908,235,446,50,19,tan)
for i in range(6):node(f'Entry{i}',905,300+i*60,435,54,22,button=True)
node('Count',1046,692,141,41,20,tan,center=True)
node('Prev',902,692,121,41,20,red,True,True)
node('Next',1206,692,121,41,20,red,True,True)
save('scenes/scorebook.tscn','\n'.join(lines))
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
