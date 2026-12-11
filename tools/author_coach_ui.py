"""Author the optional coaching controls; no UI is constructed by the game."""
from pathlib import Path
import json

ROOT = Path(__file__).resolve().parents[1]

def author():
    lines = ['[gd_scene format=3]', '', '[node name="CoachTable" type="Control"]',
             'layout_mode = 3', 'anchors_preset = 15', 'anchor_right = 1.0',
             'anchor_bottom = 1.0', 'grow_horizontal = 2', 'grow_vertical = 2', 'mouse_filter = 2']
    def node(name, kind, parent, **props):
        lines.extend(['', f'[node name="{name}" type="{kind}" parent="{parent}"]'])
        lines.extend(f'{key} = {value}' for key, value in props.items())
    def text(value): return json.dumps(value, ensure_ascii=False)
    def button(name, parent, value):
        node(name, 'Button', parent, text=text(value), custom_minimum_size='Vector2(0, 46)', alignment=0)
    node('Tools', 'HBoxContainer', '.', anchor_left=1.0, anchor_right=1.0,
         anchor_top=1.0, anchor_bottom=1.0, offset_left=-310.0, offset_right=-30.0,
         offset_top=-86.0, offset_bottom=-35.0)
    button('Trial', 'Tools', '试摆')
    button('Box', 'Tools', '棋盒')
    node('Recovery', 'VBoxContainer', '.', visible='false', offset_left=44.0,
         offset_top=170.0, offset_right=310.0, offset_bottom=355.0)
    node('Reason', 'Label', 'Recovery', text=text('有一处可以重新想想。'), autowrap_mode=3,
         custom_minimum_size='Vector2(240, 50)', mouse_filter=2)
    button('Review', 'Recovery', '看看刚才那一步')
    button('Dismiss', 'Recovery', '我想继续下')
    node('Preview', 'VBoxContainer', '.', visible='false', offset_left=44.0,
         offset_top=200.0, offset_right=310.0, offset_bottom=500.0)
    node('Title', 'Label', 'Preview', text=text('试摆 · 不计入棋谱'), mouse_filter=2)
    node('Reason', 'Label', 'Preview', text=text('棋影还没落定。'), autowrap_mode=3,
         custom_minimum_size='Vector2(245, 86)', mouse_filter=2)
    button('Reply', 'Preview', '看看一种应手')
    button('Commit', 'Preview', '就走这一手')
    button('Cancel', 'Preview', '拿回手里')
    node('Hint', 'VBoxContainer', '.', visible='false', offset_left=44.0,
         offset_top=160.0, offset_right=310.0, offset_bottom=360.0)
    node('Level', 'Label', 'Hint', text=text('提示 · 1 / 3'), mouse_filter=2)
    node('Reason', 'Label', 'Hint', text=text('先看清眼前这条线。'), autowrap_mode=3,
         custom_minimum_size='Vector2(245, 70)', mouse_filter=2)
    button('More', 'Hint', '再给一点线索')
    button('Direct', 'Hint', '直接指给我看')
    button('Recover', 'Hint', '回看有办法的那一手')
    button('Free', 'Hint', '继续下，给个走法')
    node('Replay', 'HBoxContainer', '.', visible='false', anchor_left=.5, anchor_right=.5,
         anchor_top=1.0, anchor_bottom=1.0, offset_left=-290.0, offset_right=290.0,
         offset_top=-90.0, offset_bottom=-30.0)
    for name, label in [('Back','上一手'),('Forward','下一手'),('Trial','从这里试摆'),('Close','回到原局')]:
        button(name,'Replay',label)
    node('Loading', 'ColorRect', '.', visible='false', z_index=100,
         anchors_preset=15, anchor_right=1.0, anchor_bottom=1.0,
         grow_horizontal=2, grow_vertical=2, color='Color(0.949, 0.92, 0.82, 1)', mouse_filter=0)
    node('Center', 'CenterContainer', 'Loading', anchors_preset=15,
         anchor_right=1.0, anchor_bottom=1.0, grow_horizontal=2, grow_vertical=2)
    node('Title', 'Label', 'Loading/Center', text=text('入席'),
         **{'theme_override_colors/font_color':'Color(0.16, 0.15, 0.115, 1)',
            'theme_override_font_sizes/font_size':32})
    path = ROOT/'scenes/ui/coach_table.tscn'
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text('\n'.join(lines)+'\n', encoding='utf-8')
    choice = '''[gd_scene format=3]

[ext_resource type="FontVariation" path="res://assets/fonts/Reading.tres" id="1"]

[node name="RookChoice" type="Node3D"]
visible = false

[node name="Rook" type="Node3D" parent="."]
position = Vector3(-0.28, 0, 0)

[node name="Label" type="Label3D" parent="Rook"]
position = Vector3(0, 0.52, 0)
billboard = 1
font = ExtResource("1")
font_size = 32
pixel_size = 0.003
text = "车"
modulate = Color(0.8, 0.85, 0.65, 1)
outline_size = 5

[node name="Man" type="Node3D" parent="Rook"]

[node name="Cannon" type="Node3D" parent="."]
position = Vector3(0.28, 0, 0)

[node name="Label" type="Label3D" parent="Cannon"]
position = Vector3(0, 0.52, 0)
billboard = 1
font = ExtResource("1")
font_size = 32
pixel_size = 0.003
text = "炮"
modulate = Color(1, 0.72, 0.37, 1)
outline_size = 5

[node name="Man" type="Node3D" parent="Cannon"]
'''
    (ROOT/'scenes/effects/rook_choice.tscn').write_text(choice, encoding='utf-8')

def attach(scene, root):
    author()
    packed = scene.external('scenes/ui/coach_table.tscn', 'PackedScene')
    # Below the modal/scrim, above the room.
    scene.node('CoachTable', None, root, instance=packed)
    item = scene.nodes.pop()
    index = next(i for i, item in enumerate(scene.nodes) if item[0] == 'Scrim')
    scene.nodes.insert(index, item)

if __name__ == '__main__':
    author()
