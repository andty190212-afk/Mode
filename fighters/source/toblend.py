"""source file for Blender out of the finished game file. usage: toblend.py in.glb out.blend
one armature, named meshes, every clip a named action (kept with a fake user and laid out as its own muted NLA track), pictures packed inside"""
import bpy, sys, json, time, os, mathutils, numpy as np
from numba import njit
t0 = time.time(); src, dst = sys.argv[1:3]; ref = json.load(open(src.replace('.glb', '_ref.json'))); bpy.ops.wm.read_factory_settings(use_empty=True); sc = bpy.context.scene; sc.render.fps = ref['fps']; sc.unit_settings.system = 'METRIC'
bpy.ops.import_scene.gltf(filepath=os.path.abspath(src), import_shading='NORMALS', bone_heuristic='TEMPERANCE', guess_original_bind_pose=False, disable_bone_shape=True)
rig = next(o for o in sc.objects if o.type == 'ARMATURE'); name = os.path.splitext(os.path.basename(dst))[0]; rig.name = name + '_Rig'; rig.data.name = name + '_Skeleton'; rig.show_in_front = True; rig.data.display_type = 'STICK'
for o in list(sc.objects):
    if o.type == 'MESH':
        for p in o.data.polygons: p.use_smooth = True
acts = [a for a in bpy.data.actions]; ends = {}
for a in acts: a.use_fake_user = True; ends[a.name] = int(round(a.frame_range[1]))


@njit(cache=True)
def thin(v, tol):
    """keys that straight lines between their neighbours do not already give"""
    n = len(v); k = np.zeros(n, np.bool_); k[0] = k[-1] = True; st = [(0, n - 1)]
    while st:
        a, b = st.pop(); m = 0.; j = -1
        for i in range(a + 1, b):
            e = abs(v[i] - (v[a] + (v[b] - v[a]) * (i - a) / (b - a)))
            if e > m: m = e; j = i
        if m > tol: k[j] = True; st.append((a, j)); st.append((j, b))
    return k


def curves(a): return [f for l in a.layers for q in l.strips for g in q.channelbags for f in g.fcurves] if hasattr(a, 'layers') else list(a.fcurves)


keys_ = [0, 0]
for a in acts:
    for f in curves(a):
        n = len(f.keyframe_points); co = np.empty(2 * n, np.float32); f.keyframe_points.foreach_get('co', co); co = co.reshape(-1, 2); keys_[0] += n
        if n > 2 and np.allclose(np.diff(co[:, 0]), 1, atol=1e-3):
            k = thin(co[:, 1].astype(float), 2e-5)
            if k.sum() < n: c = co[k]; f.keyframe_points.clear(); f.keyframe_points.add(len(c)); f.keyframe_points.foreach_set('co', c.ravel()); f.keyframe_points.foreach_set('interpolation', np.full(len(c), 1, np.int32)); f.update()
        keys_[1] += len(f.keyframe_points)
print('keys', keys_)
ad = rig.animation_data; ad.action = None
for tr in ad.nla_tracks: tr.mute = True; tr.is_solo = False
idle = next((a for a in acts if a.name.startswith('Idle')), acts[0]); ad.action = idle
if hasattr(ad, 'action_slot') and ad.action_slot is None and len(idle.slots): ad.action_slot = idle.slots[0]
sc.frame_start = 0; sc.frame_end = ends[idle.name]; sc.frame_set(0)
# a camera and three lights so the file opens ready to look at
def lamp(n, kind, loc, energy, size, col): d = bpy.data.lights.new(n, kind); d.energy = energy; d.color = col; d.size = size; o = bpy.data.objects.new(n, d); o.location = loc; o.rotation_euler = (mathutils.Vector((0, 0, H * .55)) - mathutils.Vector(loc)).to_track_quat('-Z', 'Y').to_euler(); sc.collection.objects.link(o)
H = max((o.matrix_world @ mathutils.Vector(c)).z for o in sc.objects if o.type == 'MESH' for c in o.bound_box); lamp('Key', 'AREA', (H * 1.2, -H * 1.6, H * 1.7), 260 * H * H / 3, H, (1, .95, .88)); lamp('Fill', 'AREA', (-H * 1.8, -H * 1.0, H * .9), 90 * H * H / 3, H * 1.4, (.8, .88, 1)); lamp('Rim', 'AREA', (-H * .6, H * 1.9, H * 1.5), 220 * H * H / 3, H * .8, (.85, .92, 1))
cd = bpy.data.cameras.new('Camera'); cd.lens = 60; co = bpy.data.objects.new('Camera', cd); co.location = (H * .9, -H * 3.0, H * .75); co.rotation_euler = (mathutils.Vector((0, 0, H * .5)) - co.location).to_track_quat('-Z', 'Y').to_euler(); sc.collection.objects.link(co); sc.camera = co
w = bpy.data.worlds.new('World'); sc.world = w; w.color = (.05, .05, .055)
for im in bpy.data.images:
    if im.source == 'FILE' and not im.packed_file: im.pack()
# compare with the reference numbers (engine axes)
worst = 0.
for n, c in ref['clips'].items():
    a = bpy.data.actions.get(n)
    if a is None: print('MISSING ACTION', n); continue
    ad.action = a
    if hasattr(ad, 'action_slot') and ad.action_slot is None and len(a.slots): ad.action_slot = a.slots[0]
    for i, f in enumerate(c['sample']):
        sc.frame_set(f); pb = rig.pose.bones
        for j, b in enumerate(ref['bones']):
            if b in pb: p = rig.matrix_world @ pb[b].head; q = c['pos'][i][j]; worst = max(worst, (p - mathutils.Vector((q[0], -q[2], q[1]))).length)
ad.action = idle; sc.frame_set(0)
import zstandard
tmp = os.path.abspath(dst) + '.raw.blend'; bpy.ops.wm.save_as_mainfile(filepath=tmp, compress=False); open(dst, 'wb').write(zstandard.ZstdCompressor(level=int(os.environ.get('ZL', 19)), threads=3, write_content_size=True).compress(open(tmp, 'rb').read())); os.remove(tmp)
N = (len(acts), len(rig.data.bones), len(bpy.data.images)); bpy.ops.wm.open_mainfile(filepath=os.path.abspath(dst)); r = next(o for o in bpy.data.objects if o.type == 'ARMATURE'); assert (len(bpy.data.actions), len(r.data.bones), len(bpy.data.images)) == N, 'file does not open the way it was saved'
print(f'{dst}: {os.path.getsize(dst) / 1e6:.1f} MB, {N[0]} actions, {N[1]} bones, {N[2]} pictures packed {all(bool(i.packed_file) for i in bpy.data.images if i.source == "FILE")}, largest bone error {worst:.6f} m, {time.time() - t0:.0f} s')
