"""hi-res sculpt -> light mesh + UV + baked maps -> GLB.  python export.py part tris texsize"""
import bpy, sys, time, numpy as np
import fast_simplification as fs
from view import load
t0 = time.time()
def log(*a): print(f'[{time.time()-t0:5.1f}s]', *a, flush=True)


def lowpoly(path, tris):
    d = np.load(path); V = d['V'].astype(np.float32); F = d['F']
    T = np.concatenate([F[:, [0, 1, 2]], F[:, [0, 2, 3]]]).astype(np.int32)
    v, t = fs.simplify(V, T, target_reduction=max(0.0, 1 - tris / len(T)), agg=4)
    k = np.sort(t, 1); _, inv, c = np.unique(k, axis=0, return_inverse=True, return_counts=True); t = t[c[inv.ravel()] == 1]    # collapsed two-sided fins
    u, i = np.unique(t, return_inverse=True); return v[u], i.reshape(-1, 3).astype(np.int32)


def add_mesh(name, v, t, repair=True):
    me = bpy.data.meshes.new(name); me.vertices.add(len(v)); me.vertices.foreach_set('co', v.astype(np.float32).ravel())
    me.loops.add(len(t) * 3); me.loops.foreach_set('vertex_index', t.astype(np.int32).ravel())
    me.polygons.add(len(t)); me.polygons.foreach_set('loop_start', np.arange(0, len(t) * 3, 3, dtype=np.int32))
    me.update(calc_edges=True)
    if repair: _repair(name, me)
    me.shade_smooth()
    ob = bpy.data.objects.new(name, me); bpy.context.scene.collection.objects.link(ob); return ob


def _repair(name, me):
    """close pin-holes, drop degenerate bits"""
    import bmesh
    me.validate(); bm = bmesh.new(); bm.from_mesh(me); b = [e for e in bm.edges if len(e.link_faces) == 1]
    if b:
        bmesh.ops.holes_fill(bm, edges=b, sides=24); bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 3])
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    left = sum(len(e.link_faces) == 1 for e in bm.edges); print(name, 'open edges', len(b), '->', left, flush=True); bm.to_mesh(me); bm.free()


def bake(part, tris, tex, out):
    bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.preferences.addon_enable(module='cycles')
    sc = bpy.context.scene; sc.render.engine = 'CYCLES'; sc.cycles.device = 'CPU'; sc.cycles.samples = 4
    hi = load(part + '.npz', 'hi'); m = bpy.data.materials.new('hi'); m.use_nodes = True
    n = m.node_tree.nodes.new('ShaderNodeVertexColor'); n.layer_name = 'Col'; m.node_tree.links.new(n.outputs[0], m.node_tree.nodes['Principled BSDF'].inputs['Base Color']); hi.data.materials.append(m)
    v, t = lowpoly(part + '.npz', tris); lo = add_mesh(part, v, t); log(part, 'low', len(v), len(t))
    bpy.context.view_layer.objects.active = lo; lo.select_set(True); hi.select_set(False)
    bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.uv.smart_project(angle_limit=np.radians(62), island_margin=.0016, area_weight=.2, correct_aspect=True, scale_to_bounds=False); bpy.ops.object.mode_set(mode='OBJECT'); log('uv')
    lm = bpy.data.materials.new(part + '_low'); lm.use_nodes = True; nt = lm.node_tree; lo.data.materials.append(lm)
    sc.render.bake.use_selected_to_active = True; sc.render.bake.cage_extrusion = .035; sc.render.bake.max_ray_distance = .09; sc.render.bake.margin = 8
    hi.select_set(True); lo.select_set(True); bpy.context.view_layer.objects.active = lo
    for kind in ('NORMAL', 'DIFFUSE'):
        img = bpy.data.images.new(f'{part}_{kind}', tex, tex, float_buffer=False); img.colorspace_settings.name = 'Non-Color' if kind == 'NORMAL' else 'sRGB'
        nd = nt.nodes.new('ShaderNodeTexImage'); nd.image = img; nt.nodes.active = nd
        if kind == 'DIFFUSE': sc.render.bake.use_pass_direct = False; sc.render.bake.use_pass_indirect = False; sc.render.bake.use_pass_color = True
        bpy.ops.object.bake(type=kind); img.filepath_raw = f'{out}/{part}_{kind.lower()}.png'; img.file_format = 'PNG'; img.save(); log('baked', kind)
    uv = np.empty(len(lo.data.loops) * 2, np.float32); lo.data.uv_layers.active.data.foreach_get('uv', uv)
    li = np.empty(len(lo.data.loops), np.int32); lo.data.loops.foreach_get('vertex_index', li)
    co = np.empty(len(lo.data.vertices) * 3, np.float32); lo.data.vertices.foreach_get('co', co)
    np.savez(f'{out}/{part}_low.npz', V=co.reshape(-1, 3), F=li.reshape(-1, 3), UV=uv.reshape(-1, 2)); log('done', part)


def bake_ao(part, tex, out, strength=.62):
    """soft contact shadows from the whole figure, multiplied into the colour map"""
    from PIL import Image
    from scipy.ndimage import gaussian_filter
    bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.preferences.addon_enable(module='cycles')
    sc = bpy.context.scene; sc.render.engine = 'CYCLES'; sc.cycles.device = 'CPU'; sc.cycles.samples = 40
    sc.world = bpy.data.worlds.new('w'); sc.world.light_settings.distance = 1.1
    hi = load(part + '.npz', 'hi')
    for k in ('hi_giant', 'hi_snake', 'hi_pants', 'hi_base'):
        if k != part: d = np.load(f'{out}/{k}_low.npz'); add_mesh(k, d['V'], d['F'], repair=False)
    d = np.load(f'{out}/{part}_low.npz'); lo = add_mesh('low', d['V'], d['F'], repair=False)
    lo.data.uv_layers.new(name='UVMap').data.foreach_set('uv', d['UV'].ravel())
    m = bpy.data.materials.new('low'); m.use_nodes = True; lo.data.materials.append(m); im = bpy.data.images.new('ao', tex, tex); im.colorspace_settings.name = 'Non-Color'
    nd = m.node_tree.nodes.new('ShaderNodeTexImage'); nd.image = im; m.node_tree.nodes.active = nd
    b = sc.render.bake; b.use_selected_to_active = True; b.cage_extrusion = .035; b.max_ray_distance = .09; b.margin = 8
    for o in sc.objects: o.select_set(o in (hi, lo))
    bpy.context.view_layer.objects.active = lo; bpy.ops.object.bake(type='AO')
    a = np.empty(tex * tex * 4, np.float32); im.pixels.foreach_get(a); a = a.reshape(tex, tex, 4)[::-1, :, 0]; a = gaussian_filter(a, .7); log('ao', part, a.mean().round(3))
    c = Image.open(f'{out}/{part}_diffuse.png').convert('RGB'); a = np.asarray(Image.fromarray((np.clip(a, 0, 1) * 65535).astype(np.uint16)).resize(c.size, Image.BICUBIC)).astype(np.float32) / 65535
    f = (1 - strength + strength * np.clip(a * 1.12, 0, 1)) ** (1 / 2.2); Image.fromarray((np.asarray(c) * f[..., None] + .5).clip(0, 255).astype(np.uint8)).save(f'{out}/{part}_color.png'); log('color', part)


if __name__ == '__main__':
    import os
    os.makedirs('bake', exist_ok=True)
    if sys.argv[1] == 'ao': bake_ao(sys.argv[2], int(sys.argv[3]), 'bake')
    else: bake(sys.argv[1], int(sys.argv[2]), int(sys.argv[3]), 'bake')
