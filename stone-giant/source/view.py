"""quick clay previews: python view.py out.png part1.npz,part2.npz view1,view2 [res] [spp]"""
import bpy, sys, numpy as np, time, math
from mathutils import Vector
VIEWS = {  # cam pos, target, lens
 'ref': ((0, -9.5, 3.9), (0, 0, 3.22), 67),
 'full': ((0.6, -12.5, 3.6), (0, 0, 2.6), 60),
 'q1': ((-7.5, -9.0, 4.2), (0, 0, 2.7), 60),
 'q2': ((7.5, -9.0, 4.2), (0, 0, 2.7), 60),
 'left': ((-12, 0, 3.4), (0, 0, 2.7), 60),
 'right': ((12, 0, 3.4), (0, 0, 2.7), 60),
 'back': ((0.5, 12, 4.0), (0, 0, 2.7), 60),
 'top': ((0.0, -4, 12), (0, 0, 2.7), 60),
 'face': ((-0.25, -6.0, 3.75), (0.0, -0.8, 3.75), 95),
 'faceclose': ((-0.2, -5.0, 3.55), (0.0, -0.8, 3.42), 130),
 'face34': ((-3.6, -4.6, 3.7), (0.0, -0.7, 3.6), 95),
 'faceside': ((-5.5, -0.8, 3.7), (0.0, -0.7, 3.6), 95),
 'fist': ((-1.6, -6.0, 3.4), (-1.65, -1.5, 2.95), 110),
 'fist34': ((-4.6, -4.5, 3.8), (-1.65, -1.4, 2.95), 110),
 'fistin': ((1.6, -4.8, 3.6), (-1.65, -1.4, 2.95), 110),
 'hand': ((0.2, -7.0, 2.6), (0.45, -1.8, 1.85), 100),
 'hand34': ((-3.6, -5.5, 2.4), (0.45, -1.8, 1.85), 100),
 'handtop': ((2.6, -5.0, 4.6), (0.45, -1.8, 1.85), 100),
 'snake': ((-1.6, -6.0, 4.6), (-1.05, -0.75, 4.55), 100),
 'snakeside': ((-4.5, -4.6, 4.8), (-1.05, -0.75, 4.55), 100),
 'snakefront': ((-5.5, -1.8, 4.2), (-1.05, -0.75, 4.55), 100),
 'feet': ((-2.0, -7.0, 2.2), (0.0, -0.3, 0.5), 75),
 'full2': ((-1.5, -12.5, 3.9), (0.05, 0, 2.45), 62),
 'low': ((1.5, -9.0, 1.8), (0.0, -0.1, 0.9), 62),
}

def load(path, name):
    d = np.load(path)
    V = d['V'].astype(np.float32); F = d['F'].astype(np.int32)
    me = bpy.data.meshes.new(name)
    nv, nf = len(V), len(F); k = F.shape[1]
    me.vertices.add(nv); me.vertices.foreach_set('co', V.ravel())
    me.loops.add(nf * k); me.loops.foreach_set('vertex_index', F.ravel())
    me.polygons.add(nf); me.polygons.foreach_set('loop_start', np.arange(0, nf * k, k, dtype=np.int32))
    me.update(calc_edges=True)
    me.shade_smooth()
    if 'C' in d:
        a = me.color_attributes.new('Col', 'FLOAT_COLOR', 'POINT')
        c = np.ones((nv, 4), np.float32); c[:, :3] = d['C'][:, :3]; a.data.foreach_set('color', c.ravel())
    ob = bpy.data.objects.new(name, me); bpy.context.scene.collection.objects.link(ob)
    return ob

def main(out, parts, views, res=560, spp=12):
    t0 = time.time()
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.preferences.addon_enable(module='cycles')
    sc = bpy.context.scene
    sc.render.engine = 'CYCLES'; sc.cycles.device = 'CPU'; sc.cycles.samples = spp
    sc.cycles.use_adaptive_sampling = False
    sc.cycles.use_denoising = True; sc.cycles.max_bounces = 2; sc.cycles.diffuse_bounces = 1
    sc.view_settings.view_transform = 'Standard'
    w = bpy.data.worlds.new('w'); sc.world = w; w.use_nodes = True
    w.node_tree.nodes['Background'].inputs[0].default_value = (0.30, 0.33, 0.38, 1); w.node_tree.nodes['Background'].inputs[1].default_value = 0.55
    cols = {'eyes': (0.9, 0.8, 0.05), 'pants': (0.12, 0.10, 0.08), 'mouth': (0.2, 0.05, 0.04), 'teeth': (0.8, 0.75, 0.6), 'base': (0.2, 0.17, 0.14)}
    for p in parts:
        nm = p.split('/')[-1].split('.')[0]
        ob = load(p, nm)
        m = bpy.data.materials.new(nm); m.use_nodes = True
        b = m.node_tree.nodes['Principled BSDF']
        c = next((v for k, v in cols.items() if nm.startswith(k)), (0.42, 0.50, 0.44))
        b.inputs['Base Color'].default_value = (*c, 1); b.inputs['Roughness'].default_value = 0.6
        if ob.data.color_attributes:
            n = m.node_tree.nodes.new('ShaderNodeVertexColor'); n.layer_name = 'Col'
            m.node_tree.links.new(n.outputs[0], b.inputs['Base Color'])
        if nm.startswith('eyes'):
            b.inputs['Emission Color'].default_value = (1, .85, .05, 1); b.inputs['Emission Strength'].default_value = 1.5
        ob.data.materials.append(m)
    def area(loc, tgt, size, power, col=(1, 1, 1)):
        l = bpy.data.lights.new('a', 'AREA'); l.size = size; l.energy = power; l.color = col
        o = bpy.data.objects.new('a', l); o.location = loc
        o.rotation_euler = (Vector(tgt) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler(); sc.collection.objects.link(o)
    area((-5, -7, 9), (0, 0, 2.8), 2.0, 900)
    area((7, -4, 4), (0, 0, 2.8), 4, 160, (.8, .9, 1))
    area((4, 8, 8), (0, 0, 3), 3, 700, (1, .9, .8))
    area((-6, 7, 4), (0, 0, 3), 3, 300, (.9, .95, 1))
    cam = bpy.data.objects.new('c', bpy.data.cameras.new('c')); sc.collection.objects.link(cam); sc.camera = cam
    sc.render.resolution_x = res; sc.render.resolution_y = res
    sc.render.use_persistent_data = True
    from PIL import Image
    ims = []
    for v in views:
        pos, tgt, lens = VIEWS[v]
        cam.location = pos; cam.data.lens = lens; cam.data.sensor_width = 36
        cam.rotation_euler = (Vector(tgt) - Vector(pos)).to_track_quat('-Z', 'Y').to_euler()
        sc.render.filepath = out + f'.{v}.png'
        bpy.ops.render.render(write_still=True)
        ims.append(Image.open(sc.render.filepath).convert('RGB'))
    W = Image.new('RGB', (res * len(ims), res))
    for i, im in enumerate(ims): W.paste(im, (i * res, 0))
    W.save(out); print('view', out, f'{time.time()-t0:.1f}s', flush=True)

if __name__ == '__main__':
    a = sys.argv
    main(a[1], a[2].split(','), a[3].split(','), int(a[4]) if len(a) > 4 else 560, int(a[5]) if len(a) > 5 else 12)
