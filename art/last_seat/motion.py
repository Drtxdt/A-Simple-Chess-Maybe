"""Blender action source. Each mesh rides its own keyed transform in a separate lane.
Motion is normalized to the distance between each pair of marks so that the live
stage can apply the curves to either player, any legal target, and both timings."""
from pathlib import Path
import sys
import bpy

HERE = Path(__file__).resolve().parent
SOURCE = HERE / "Gestures.blend"
args = sys.argv[sys.argv.index("--")+1:]
out = Path(args[0]) / 'scripts/view/seat_gestures.gd'

# Each stroke runs from the first mark to the second. Repeated marks hold a pose.
strokes = [
    ('LOWER', 'SchoolAndSupper', 'GuardBoot', 2, -.47, [0, 8, 41, 120]),
    ('PINCH', 'Guesthouse', 'Bite', 0, .437, [0,72,87,120]),
    ('TEAR', 'Imposition', 'Carbon', 0, .316, [0,56,80,120]),
    ('HEIR', 'Threshold', 'Coronet', 2, .851, [0,10,43,73,113,120]),
    ('SLIDE', 'SchoolAndSupper', 'ReservedCup', 1, .711, [0,6,61,120]),
    ('TOAST', 'SchoolAndSupper', 'ReservedCup', 2, .314, [0,57,78,89,114,120]),
]
if '--from-blend' in args:
    bpy.ops.wm.open_mainfile(filepath=str(SOURCE), load_ui=False, use_scripts=False)
else:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.frame_start, scene.frame_end, scene.render.fps = 0, 120, 24
    for i,(track, file, name, axis, distance, marks) in enumerate(strokes):
        with bpy.data.libraries.load(str(HERE/(file+'.blend')), link=False) as (src,dst):
            dst.objects = [name]
        prop = dst.objects[0]
        prop.name = track
        prop.location = (i*1.28-3.2, 0, .47 if track=='LOWER' else 0.)
        scene.collection.objects.link(prop)
        base = prop.location[axis]
        prop['origin'] = base
        prop['span'] = distance
        prop['axis'] = axis
        for frame,amount in zip(marks, [0,0,1,1,0,0]):
            prop.location[axis] = base + amount * distance
            prop.keyframe_insert(data_path='location', index=axis, frame=frame)
        prop.animation_data.action.name = track + ' • ' + name
        scene.timeline_markers.new(track.title(),frame=marks[2])
    bpy.context.preferences.filepaths.save_version = 0
    scene.frame_set(0)
    bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE), compress=True)

scene = bpy.context.scene
samples = {s[0]:[] for s in strokes}
for frame in range(121):
    scene.frame_set(frame)
    for key in samples:
        prop = scene.objects[key]
        amount = (prop.location[prop['axis']]-prop['origin'])/prop['span']
        assert -.0001 <= amount <= 1.0001
        samples[key].append(round(max(0., min(1., amount))*10000))
lines = ['extends RefCounted', '## Baked from Gestures.blend by art/last_seat/motion.py. 120 intervals per action.']
for key, samples_at in samples.items():
    assert max(samples_at)==10000 and samples_at[0]==0
    lines.append('const '+key+' := [')
    lines.extend('\t'+','.join(map(str,samples_at[pos:pos+16]))+',' for pos in range(0,121,16))
    lines.append(']')
lines.extend(['', 'static func pose(track: Array, t: float) -> float:',
    '\tvar v := clampf(t,0.,1.)*120.', '\tvar i := mini(int(v),119)',
    '\treturn lerpf(track[i],track[i+1],v-i)*.0001'])
out.parent.mkdir(parents=True,exist_ok=True)
out.write_text('\n'.join(lines)+'\n',encoding='utf8',newline='\n')
print('Baked six keyed props to',out)
