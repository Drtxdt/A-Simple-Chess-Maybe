"""Idempotently attach independently authored Last Seat scenes after author_court.py."""
from pathlib import Path
import re

root = Path(__file__).resolve().parents[1]
path = root/'scenes/main.tscn'
scene = re.sub(r'^.* id="seat_\w+"\]\n', '', path.read_text(encoding='utf8'), flags=re.M)
scene = scene.split('\n; Last Seat\n')[0].rstrip() + '\n\n; Last Seat\n'
refs = ''
for name, parent, asset in [
    ('Coverage','World/Board','effects/coverage'),
    ('Tactics','UI/Root','ui/tactics'),
    ('SeatStage','World','SeatStage'),
    ('Afterword','World','world/afterword'),
    ('FirstShoes','World','effects/first_shoes'),
    ('Shoal','World/Water','../assets/seat_art/ferry/shoal'),
    ('SeatDesk','UI/Root','ui/seat_desk'),
    ('Slip','UI/Root','ui/slip'),
]:
    refs += f'[ext_resource type="PackedScene" path="res://scenes/{asset}.tscn" id="seat_{name}"]\n'
    scene += f'[node name="{name}" parent="{parent}" instance=ExtResource("seat_{name}")]\n'
scene = scene.replace('[gd_scene format=3]\n','[gd_scene format=3]\n'+refs)
path.write_text(scene, encoding='utf8', newline='\n')

coach=root/'scenes/ui/coach_table.tscn'
text=coach.read_text(encoding='utf8')
if 'name="Details"' not in text:
    text=text.replace('[node name="Reply" type="Button" parent="Preview"]', """[node name="Details" type="Button" parent="Preview"]
text = "~tactics.details"
custom_minimum_size = Vector2(0, 42)
theme_override_font_sizes/font_size = 18
alignment = 0

[node name="Reply" type="Button" parent="Preview"]""")
    coach.write_text(text, encoding='utf8', newline='\n')

# Typeset a low-contrast, keyboard-accessible gutter on each side of the board.
desk = """[gd_scene format=3]

[sub_resource type="StyleBoxFlat" id="on"]
bg_color = Color(0.18,0.12,0.06,0.66)
border_width_left = 2
border_color = Color(0.87,0.65,0.36,0.95)
content_margin_left = 10.0
content_margin_right = 6.0

[sub_resource type="StyleBoxEmpty" id="still"]
content_margin_left = 10.0
content_margin_right = 6.0

[sub_resource type="Gradient" id="shade"]
offsets = PackedFloat32Array(0,0.64,1)
colors = PackedColorArray(0.011,0.009,0.014,0.7,0.011,0.009,0.014,0.49,0.011,0.009,0.014,0)

[sub_resource type="GradientTexture1D" id="edge"]
gradient = SubResource("shade")

[node name="SeatDesk" type="Control"]
layout_mode = 3
anchors_preset = 15
anchor_right = 1.0
anchor_bottom = 1.0
mouse_filter = 2
visible = false

[node name="ShadeLeft" type="TextureRect" parent="."]
offset_right = 434.0
anchor_bottom = 1.0
texture = SubResource("edge")
expand_mode = 1
mouse_filter = 2
z_index = -1

[node name="ShadeRight" type="TextureRect" parent="."]
anchor_left = 1.0
anchor_right = 1.0
anchor_bottom = 1.0
offset_left = -407.0
texture = SubResource("edge")
expand_mode = 1
flip_h = true
mouse_filter = 2
z_index = -1

[node name="Left" type="VBoxContainer" parent="."]
offset_left = 39.0
offset_top = 143.0
offset_right = 333.0
offset_bottom = 468.0
mouse_filter = 2
theme_override_constants/separation = 11

[node name="Right" type="VBoxContainer" parent="."]
anchor_left = 1.0
anchor_right = 1.0
offset_left = -304.0
offset_right = -29.0
offset_top = 201.0
offset_bottom = 703.0
mouse_filter = 2
theme_override_constants/separation = 4
"""
for parent,node,size in [('Left','Stake',19),('Left','Story',22),('Left','Note',18),('Right','Turn',22),('Right','Rule',18)]:
    desk+=f"""
[node name="{node}" type="Label" parent="{parent}"]
autowrap_mode = 3
mouse_filter = 2
theme_override_colors/font_color = Color{('(0.88,0.69,0.44,1)' if size<20 else '(0.985,0.92,0.81,1)')}
theme_override_font_sizes/font_size = {size}
theme_override_constants/outline_size = 5
theme_override_colors/font_outline_color = Color(0.035,0.023,0.012,0.76)
theme_override_constants/line_spacing = 5
"""
for parent,key,count in [('Left','Paper',4),('Right','Act',10)]:
    for i in range(count):
        desk+=f"""
[node name="{key}{i}" type="Button" parent="{parent}"]
custom_minimum_size = Vector2(0, 42)
visible = false
alignment = 0
theme_override_font_sizes/font_size = 20
theme_override_colors/font_hover_color = Color(1,0.87,0.57,1)
theme_override_styles/normal = SubResource("still")
theme_override_styles/hover = SubResource("on")
theme_override_styles/focus = SubResource("on")
theme_override_styles/pressed = SubResource("on")
"""
(root/'scenes/ui/seat_desk.tscn').write_text(desk,encoding='utf8',newline='\n')
