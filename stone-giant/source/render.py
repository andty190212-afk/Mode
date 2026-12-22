"""final look: python render.py outprefix view[,view] W H spp [setup]"""
import bpy, sys, numpy as np, time, math
from mathutils import Vector
from view import load, VIEWS
VIEWS.update({
 'hero': ((-0.10, -9.6, 3.80), (0.0, 0, 3.23), 64),
 'figure': ((-1.7, -13.2, 4.0), (0.02, -.1, 2.33), 62.4),
 't_front': ((0, -15, 3.6), (0.0, -.1, 2.42), 72), 't_q1': ((-9.5, -11.6, 4.2), (0.0, -.1, 2.42), 72), 't_q2': ((9.8, -11.4, 4.2), (0.05, -.1, 2.42), 72),
 't_left': ((-15, -.5, 3.8), (0, -.3, 2.42), 72), 't_back': ((1.5, 14.9, 4.4), (0, 0, 2.42), 72), 't_right': ((15, -.5, 3.8), (0, -.3, 2.42), 72),
 'c_face': ((-0.55, -6.2, 3.85), (0.02, -.8, 3.62), 92), 'c_snake': ((-3.6, -5.4, 4.75), (-1.02, -.75, 4.52), 92), 'c_fist': ((-3.4, -5.2, 3.5), (-1.68, -1.5, 3.0), 105), 'c_back': ((1.8, 8.5, 4.0), (0.1, 0.4, 2.9), 72), 'c_side': ((-8.0, 1.6, 3.2), (-.4, .1, 2.7), 85), 'c_hand': ((-1.0, -7.2, 2.7), (0.42, -1.8, 1.9), 100)})


def nodes(m):
    m.use_nodes = True; nt = m.node_tree
    return nt, nt.nodes, nt.links, nt.nodes['Principled BSDF']


def stone_mat(name, rough=.62, spec=.35, bump=.35, scale=70, sheen=0):
    m = bpy.data.materials.new(name); nt, N, L, b = nodes(m)
    col = N.new('ShaderNodeVertexColor'); col.layer_name = 'Col'
    tc = N.new('ShaderNodeNewGeometry')
    n1 = N.new('ShaderNodeTexNoise'); n1.inputs['Scale'].default_value = scale * .55; n1.inputs['Detail'].default_value = 8; n1.inputs['Roughness'].default_value = .65
    n2 = N.new('ShaderNodeTexNoise'); n2.inputs['Scale'].default_value = scale * 2.4; n2.inputs['Detail'].default_value = 4
    for n in (n1, n2): L.new(tc.outputs['Position'], n.inputs['Vector'])
    r = N.new('ShaderNodeMapRange'); r.inputs[1].default_value = .30; r.inputs[2].default_value = .70; r.inputs[3].default_value = .80; r.inputs[4].default_value = 1.16
    L.new(n1.outputs[0], r.inputs[0])
    mx = N.new('ShaderNodeVectorMath'); mx.operation = 'SCALE'; L.new(col.outputs[0], mx.inputs[0]); L.new(r.outputs[0], mx.inputs['Scale'])
    L.new(mx.outputs[0], b.inputs['Base Color'])
    rr = N.new('ShaderNodeMapRange'); rr.inputs[1].default_value = .3; rr.inputs[2].default_value = .7; rr.inputs[3].default_value = rough - .10; rr.inputs[4].default_value = rough + .16
    L.new(n1.outputs[0], rr.inputs[0]); L.new(rr.outputs[0], b.inputs['Roughness'])
    b.inputs['Specular IOR Level'].default_value = spec
    add = N.new('ShaderNodeMath'); add.operation = 'MULTIPLY_ADD'; add.inputs[1].default_value = .45; L.new(n2.outputs[0], add.inputs[0]); L.new(n1.outputs[0], add.inputs[2])
    bp = N.new('ShaderNodeBump'); bp.inputs['Strength'].default_value = bump; bp.inputs['Distance'].default_value = .010
    L.new(add.outputs[0], bp.inputs['Height']); L.new(bp.outputs[0], b.inputs['Normal'])
    if sheen: b.inputs['Sheen Weight'].default_value = sheen
    return m


def plain(name, col, rough, sss=0, coat=0):
    m = bpy.data.materials.new(name); nt, N, L, b = nodes(m)
    b.inputs['Base Color'].default_value = (*col, 1); b.inputs['Roughness'].default_value = rough
    if sss: b.inputs['Subsurface Weight'].default_value = sss; b.inputs['Subsurface Scale'].default_value = .05
    if coat: b.inputs['Coat Weight'].default_value = coat; b.inputs['Coat Roughness'].default_value = .12
    return m


def eye_mat():
    m = bpy.data.materials.new('eyes'); nt, N, L, b = nodes(m)
    lw = N.new('ShaderNodeLayerWeight'); lw.inputs[0].default_value = .45
    cr = N.new('ShaderNodeValToRGB'); e = cr.color_ramp.elements
    e[0].position = .05; e[0].color = (1, .93, .22, 1); e[1].position = .85; e[1].color = (.95, .42, .0, 1)
    L.new(lw.outputs['Facing'], cr.inputs[0]); L.new(cr.outputs[0], b.inputs['Emission Color']); b.inputs['Emission Strength'].default_value = 2.6
    b.inputs['Base Color'].default_value = (.5, .35, .0, 1); b.inputs['Roughness'].default_value = .12
    return m


SETUPS = {
 'hero': dict(key=((-5.0, -6.6, 8.8), 1.3, 1560, (1, .95, .86)), fill=((6.5, -7.5, 2.6), 5, 105, (.70, .86, 1)), rims=[((-6.0, 5.0, 5.5), 2.2, 1500, (1, .60, .25)), ((6.0, 4.4, 6.5), 2.2, 1900, (1, .70, .34))], bounce=((0, -4.5, -.8), 3, 70, (1, .75, .45)), face=((-1.6, -5.6, 4.6), .7, 95, (1, .96, .90), (0, -1.2, 3.5)), world=(.30, .33, .34, .17)),
 'studio': dict(key=((-5.6, -8.2, 9.2), 1.7, 1750, (1, .955, .885)), fill=((8, -7, 3), 6, 210, (.74, .88, 1)), rims=[((-6.5, 6, 6), 2.5, 1150, (1, .66, .34)), ((6.5, 6, 7), 2.5, 1350, (1, .74, .42))], bounce=None, world=(.32, .35, .38, .24)),
}


def scene(setup, parts='hi'):
    bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.preferences.addon_enable(module='cycles')
    sc = bpy.context.scene; sc.render.engine = 'CYCLES'; c = sc.cycles
    c.device = 'CPU'; c.use_adaptive_sampling = True; c.adaptive_threshold = .02; c.use_denoising = True; c.denoiser = 'OPENIMAGEDENOISE'
    c.denoising_input_passes = 'RGB_ALBEDO_NORMAL'; c.max_bounces = 4; c.diffuse_bounces = 3; c.glossy_bounces = 2
    sc.render.film_transparent = True; sc.view_settings.view_transform = 'AgX'
    for lk in ('AgX - Medium High Contrast', 'Medium High Contrast'):
        try: sc.view_settings.look = lk; break
        except TypeError: pass
    S = SETUPS[setup]
    w = bpy.data.worlds.new('w'); sc.world = w; w.use_nodes = True; bg = w.node_tree.nodes['Background']
    bg.inputs[0].default_value = (*S['world'][:3], 1); bg.inputs[1].default_value = S['world'][3]
    mats = {'hi_giant': lambda: stone_mat('stone'), 'hi_snake': lambda: stone_mat('serpent', .56, .42, .30, 80), 'hi_pants': lambda: stone_mat('cloth', .84, .18, .40, 120, .25), 'hi_base': lambda: stone_mat('rock', .78, .22, .55, 45),
            'teeth': lambda: plain('ivory', (.74, .67, .50), .30, .12), 'mouth_tongue': lambda: plain('tongue', (.30, .035, .035), .30, .15, .5), 'eyes': eye_mat}
    obs = {}
    if parts is None: mats = {}
    for k, fn in mats.items():
        o = load(k + '.npz', k); o.data.materials.append(fn()); obs[k] = o
    rig = bpy.data.objects.new('rig', None); sc.collection.objects.link(rig); obs['_rig'] = rig
    def area(loc, size, power, col, tgt=(0, -.2, 2.9)):
        l = bpy.data.lights.new('a', 'AREA'); l.shape = 'DISK'; l.size = size; l.energy = power; l.color = col
        o = bpy.data.objects.new('a', l); o.location = loc; o.rotation_euler = (Vector(tgt) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler(); sc.collection.objects.link(o); o.parent = rig
    area(*S['key']); area(*S['fill'])
    for r in S['rims']: area(*r)
    if S['bounce']: area(*S['bounce'])
    if S.get('face'): area(*S['face'])
    cam = bpy.data.objects.new('cam', bpy.data.cameras.new('cam')); sc.collection.objects.link(cam); sc.camera = cam
    return sc, cam, obs


def shoot(sc, cam, view, out, W, H, spp):
    pos, tgt, lens = VIEWS[view]; cam.location = pos; cam.data.lens = lens; cam.data.sensor_width = 36; cam.data.sensor_height = 36; cam.data.sensor_fit = 'HORIZONTAL' if W >= H else 'VERTICAL'
    cam.rotation_euler = (Vector(tgt) - Vector(pos)).to_track_quat('-Z', 'Y').to_euler()
    r = sc.render; r.resolution_x = W; r.resolution_y = H; r.image_settings.file_format = 'PNG'; r.image_settings.color_mode = 'RGBA'; r.image_settings.color_depth = '16'
    rig = bpy.data.objects.get('rig')
    if rig: rig.rotation_euler = (0, 0, math.atan2(pos[1] - tgt[1], pos[0] - tgt[0]) + math.pi / 2 if view.startswith('t_') or view == 'c_back' else 0)
    sc.cycles.samples = spp; r.use_persistent_data = True; r.filepath = out
    t = time.time(); bpy.ops.render.render(write_still=True); print(f'shot {view} {time.time()-t:.1f}s', flush=True)


def eye_pass(sc, cam, obs, view, out, W, H):
    """clean mask of the visible eyes, used to keep them pure yellow after tone mapping"""
    ho = bpy.data.materials.new('hold'); ho.use_nodes = True; nt = ho.node_tree; h = nt.nodes.new('ShaderNodeHoldout'); nt.links.new(h.outputs[0], nt.nodes['Material Output'].inputs[0])
    old = {k: o.data.materials[0] for k, o in obs.items() if o.data}
    em = bpy.data.materials.new('em'); em.use_nodes = True; nt = em.node_tree; e = nt.nodes.new('ShaderNodeEmission'); lw = nt.nodes.new('ShaderNodeLayerWeight'); lw.inputs[0].default_value = .5
    nt.links.new(lw.outputs['Facing'], e.inputs[0]); nt.links.new(e.outputs[0], nt.nodes['Material Output'].inputs[0])
    for k, o in obs.items():
        if o.data: o.data.materials[0] = em if k == 'eyes' else ho
    vt, lk = sc.view_settings.view_transform, sc.view_settings.look; sc.view_settings.look = 'None'; sc.view_settings.view_transform = 'Standard'
    dn = sc.cycles.use_denoising; sc.cycles.use_denoising = False; shoot(sc, cam, view, out, W, H, 24)
    sc.cycles.use_denoising = dn; sc.view_settings.view_transform = vt; sc.view_settings.look = lk
    for k in old: obs[k].data.materials[0] = old[k]


if __name__ == '__main__':
    a = sys.argv
    sc, cam, obs = scene(a[6] if len(a) > 6 else 'hero')
    import os; NOEYE = os.environ.get('NOEYE')
    if os.environ.get('NOBASE'): obs['hi_base'].hide_render = True
    for v in a[2].split(','):
        shoot(sc, cam, v, f'{a[1]}_{v}.png', int(a[3]), int(a[4]), int(a[5])); NOEYE or eye_pass(sc, cam, obs, v, f'{a[1]}_{v}_eye.png', int(a[3]), int(a[4]))
