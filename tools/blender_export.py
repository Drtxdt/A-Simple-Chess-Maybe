"""Export the editable Blender source into the original Godot mesh slots.

Run Blender with -b art/NorthPass.blend --disable-autoexec --python tools/blender_export.py
or use blender_workshop.py to build and export from scratch.
"""
import bpy
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT/'art'/'last_seat'))
from retouch import finish


def export(scene):
    deps = bpy.context.evaluated_depsgraph_get()
    count = 0
    total = 0
    paths = set()
    for source in sorted(scene.objects, key=lambda o: o.name):
        if 'game_slot' not in source:
            continue
        obj = source.evaluated_get(deps)
        local = obj.to_mesh()
        contact = finish(source['game_slot'],local)
        local.calc_loop_triangles()
        # Only the geometry in edit mode is exported. Object transforms
        # arrange the contact sheet, Godot supplies local animated pivots.
        mesh = source['game_slot']
        assert mesh.isidentifier() and mesh not in paths
        paths.add(mesh)
        lines = [f'o {mesh}']
        for v in local.vertices:
            x, y, z = v.co
            lines.append(f'v {x:.6f} {z:.6f} {-y:.6f}')
        for u,v in contact:
            lines.append(f'vt {u:.5f} {v:.5f}')
        indices = {}
        for f in local.loop_triangles:
            # Explicit normals preserve sculpt facets and the bevel profiles.
            corners = []
            for i, loop in zip(f.vertices, f.loops):
                n = local.corner_normals[loop].vector
                normal = f'vn {n.x:.6f} {n.z:.6f} {-n.y:.6f}'
                if normal not in indices:
                    indices[normal] = len(indices)+1
                    lines.append(normal)
                uv = i+1 if contact else ''
                corners.append(f'{i+1}/{uv}/{indices[normal]}')
            lines.append('f ' + ' '.join(corners))
        path = (ROOT/'art'/'hands'/f'{mesh}.obj' if mesh.startswith('gauntlet_')
                else ROOT/'assets'/'models'/f'v05_{mesh}.obj')
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text('\n'.join(lines)+'\n', encoding='ascii', newline='\n')
        count += 1
        total += len(local.loop_triangles)
        obj.to_mesh_clear()
    data = json.loads(bpy.data.texts['Godot slots.json'].as_string())
    data['statistics'] = {'triangles': total, 'meshes': count}
    (ROOT/'art'/'bindings.json').write_text(json.dumps(data, ensure_ascii=False, indent=1, sort_keys=True)+'\n',
                                           encoding='utf8', newline='\n')
    print(f'North Pass · {count} meshes · {total} triangles')


if __name__ == '__main__':
    export(bpy.context.scene)
