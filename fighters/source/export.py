"""writes the game file and the numbers the engine check compares with. usage: export.py who TEXSIZE out.glb [form|-] [clip,clip]
names: a clip that repeats is called Name-loop, the engine's own mark: on import Godot sets the loop flag and drops the ending"""
import sys, importlib, json, time, os, numpy as np
from PIL import Image
from glb import Writer
from skel import C2G
Image.MAX_IMAGE_PIXELS = None
Q = dict(col=93, orm=88, nrm=93, emi=90)


def compact(M, J, W, tri):
    u, inv = np.unique(M['T'][tri], return_inverse=True); return M['V'][u], M['N'][u], M['TG'][u], M['UV'][u], inv.reshape(-1, 3), J[u], W[u]


def title(F, n, loop): n = F.get('rename', {}).get(n, n); return n + '-loop' if loop else n


def build(who, size, out, form='', only=None):
    t0 = time.time(); am = importlib.import_module(who + '_asm'); an = importlib.import_module(who + '_anim'); F = am.FILE; G = F.get('forms', {}).get(form, {}); nm = G.get('name', F['name']); fps = getattr(an, 'FPS', 30); M = am.assemble(); d = np.load(f'out/{F.get("dir", who)}/rig.npz'); J, W = d['J'], d['W']; w = Writer(); k = F['scale']; w.skeleton(an.SK, k, nm); tex = {}; mt = np.array([p[2] for p in M['pieces']])[M['piece']]; img = F.get('tex', f'out/{who}'); cache = {}
    def pic(A, q, name):
        f = f'{img}/{A}_{q}_{size}.png'
        if not os.path.exists(f) and form and A.endswith(form): f = f'{img}/{A[:-len(form)]}_{q}_{size}.png'
        im = np.asarray(Image.open(f).convert('RGB')); return None if q == 'emi' and im.max() < 8 else w.image(im, name, Q[q])
    for node, ms in F['nodes'].items():
        s = F['mats'][node]; A = s['atlas'] + form
        if A not in tex: tex[A] = {q: pic(A, q, f'{nm}_{s["atlas"]}_{dict(col="color", nrm="normal", orm="orm", emi="glow")[q]}') for q in ('col', 'nrm', 'orm') + (('emi',) if form or F.get('emi') else ()) if not (q != 'col' and s.get('flat'))}
        x = tex[A]; e = s.get('emis'); g = x.get('emi'); m = w.material(f'{nm}_{node}', x['col'], x.get('nrm'), x.get('orm'), emis=x['col'] if e else g, strength=e or G.get('glow', 1.), two=s.get('two', False)); w.mesh(f'{nm}_{node}', [(*compact(M, J, W, np.isin(mt, ms)), m)])
    clips = [(title(F, n, b['loop']), b) for n, b in ((n, an.bake(n)) for n in (only or an.CLIPS))]; w.clips([(n, b['S'], b['loop']) for n, b in clips], fps); size_ = w.save(out); ref = dict(bones=an.SK.names, fps=fps, clips={})
    for n, b in clips:
        S = b['S']; fr = sorted({0, S.F // 4, S.F // 2, 3 * S.F // 4, S.F - 1}); ref['clips'][n] = dict(loop=bool(b['loop']), frames=S.F, sample=fr, pos=[(S.X[f] @ C2G.T * k).round(5).tolist() for f in fr])
    json.dump(ref, open(out.replace('.glb', '_ref.json'), 'w')); print(out, round(size_ / 1e6, 1), 'MB,', len(clips), 'clips,', len(M['T']), 'triangles,', round(time.time() - t0, 1), 's'); return w


if __name__ == '__main__': a = sys.argv; build(a[1], int(a[2]), a[3], (a[4] if len(a) > 4 else '-').replace('-', ''), a[5].split(',') if len(a) > 5 else None)
