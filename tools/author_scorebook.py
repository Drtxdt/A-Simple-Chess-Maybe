"""Author the fixed control tree for the two-page timeline, without an editor."""
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
lines = ['''[gd_scene format=3]

[ext_resource type="Script" path="res://scripts/view/scorebook_ink.gd" id="ink"]

[sub_resource type="StyleBoxEmpty" id="Blank"]

[sub_resource type="StyleBoxFlat" id="Focus"]
draw_center = false
border_width_bottom = 2
border_color = Color(0.55,0.18,0.08,0.74)

[sub_resource type="StyleBoxFlat" id="Hover"]
bg_color = Color(0.52,0.15,0.045,0.07)

[node name="Scorebook" type="Control"]
visible = false
layout_mode = 3
anchors_preset = 15
anchor_right = 1.0
anchor_bottom = 1.0
grow_horizontal = 2
grow_vertical = 2

[node name="Leaf" type="Control" parent="."]
offset_right = 1600.0
offset_bottom = 900.0
mouse_filter = 1
script = ExtResource("ink")''']
INK='Color(0.20,0.103,0.055,1)'
RUST='Color(0.56,0.108,0.053,1)'
MUTED='Color(0.40,0.247,0.14,1)'
LIGHT='Color(1,0.943,0.797,1)'


def node(name,x,y,w,h,size,color=INK,button=False,align=1,plain=False):
    cls='Button' if button else 'Label'
    lines.append(f'''
[node name="{name}" type="{cls}" parent="Leaf"]
offset_left = {x}.0
offset_top = {y}.0
offset_right = {x+w}.0
offset_bottom = {y+h}.0
theme_override_font_sizes/font_size = {size}
theme_override_colors/font_color = {color}''')
    if not button:
        lines.extend(['mouse_filter = 1' if name=='Keys' else 'mouse_filter = 2',
                      'vertical_alignment = 1',f'horizontal_alignment = {align}'])
        return
    lines.extend(['mouse_default_cursor_shape = 2',f'alignment = {align}','clip_text = true'])
    for state in ['hover','pressed','focus','hover_pressed','disabled']:
        active = MUTED if state=='disabled' else (LIGHT if name=='Play' else RUST)
        lines.append(f'theme_override_colors/font_{state}_color = {active}')
    for state in ['focus','normal','pressed','hover_pressed','hover','disabled']:
        box = 'Blank'
        if state=='focus' and not plain: box = 'Focus'
        elif state in ('hover','pressed','hover_pressed') and not plain: box = 'Hover'
        lines.append(f'theme_override_styles/{state} = SubResource("{box}")')


node('Title',247,155,215,60,42,INK,align=0)
node('BookPrev',494,164,48,44,29,RUST,True)
node('Volume',542,164,125,44,21,MUTED)
node('BookNext',667,164,48,44,29,RUST,True)
for i,tab in enumerate([0,2,3,4]):
    node(f'Tab{tab}',239+i*121,227,113,44,23,INK,True,plain=True)
for i in range(6):
    node(f'Entry{i}',236,285+i*59,481,56,22,INK,True,plain=True)
node('Prev',233,646,53,45,32,RUST,True)
node('Rail',293,646,368,45,20,INK,True,plain=True)
node('Next',669,646,53,45,32,RUST,True)
node('Close',237,700,133,42,20,RUST,True)
node('Keys',395,700,314,42,18,MUTED,align=2)
node('Kicker',891,154,376,35,18,MUTED,align=0)
node('Folio',889,188,470,56,32,INK,align=0)
node('Stamp',1276,153,70,83,22,RUST)
node('Blurb',875,552,486,40,20,MUTED)
node('Begin',900,554,76,38,18,MUTED,True)
node('Back',981,554,45,38,30,RUST,True)
node('Step',1026,554,185,38,19,INK)
node('Forward',1211,554,45,38,30,RUST,True)
node('End',1261,554,76,38,18,MUTED,True)
node('Move',881,592,475,35,19,MUTED)
node('Play',900,638,205,55,25,LIGHT,True,plain=True)
node('Read',1131,638,205,55,23,RUST,True)
node('Draft',1049,638,138,55,22,RUST,True)
node('Note',882,702,472,39,18,MUTED)
(ROOT/'scenes/scorebook.tscn').write_text('\n'.join(lines)+'\n',encoding='utf8',newline='\n')
