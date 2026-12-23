"""experiments with the cloth solver: how deep the outside of the coat lies inside the legs, frame by frame. usage: pierce.py who clip f0 f1 "k=v,k=v" ..."""
import sys, os, importlib, numpy as np
os.environ['NOCOVER'] = os.environ.get('NOCOVER', '1')
from cover import NT, NA, T0, T1
np.set_printoptions(precision=0, suppress=True, linewidth=250)
who, clip, f0, f1 = sys.argv[1], sys.argv[2], int(sys.argv[3]), int(sys.argv[4]); an = importlib.import_module(who + '_anim'); sk = an.SK; d = dict(np.load(f'cover_{who}.npz')); V, J, W = d['V'], d['J'], d['W']; base = an.cloth


def deep(S, f):
    q = np.einsum('vi,vir->vr', W, S.X[f][J] + np.einsum('virc,vic->vir', S.D[f][J], V[:, None] - sk.P[J])); z = np.zeros(len(q))
    for g, b in enumerate(d['bone']):
        w = (q - S.X[f, b]) @ S.D[f, b] + sk.P[b] - d['p'][g]; h, x, y = w @ d['e'][g], w @ d['ex'][g], w @ d['ey'][g]; t = (h / d['L'][g] - T0) / (T1 - T0) * (NT - 1); rr = np.hypot(x, y); a = np.arctan2(y, x) / (2 * np.pi) % 1 * NA; m = (t >= 0) & (t < NT - 1) & (rr < .2); r = np.zeros(len(q)); r[m] = d['R'][g][t[m].astype(int), a[m].astype(int) % NA]; z = np.maximum(z, r - rr)
    return z


for o in sys.argv[5:] or ['']:
    kv = {}
    for a in filter(None, o.split(',')): k, v = a.split('='); kv[k] = eval(v)
    def cl(S, ch, ou, **k):
        if 'CoatA' in ch[0][0] or 'CoatB' in ch[0][0]: k.update(kv)
        return base(S, ch, ou, **k)
    an.cloth = cl; getattr(an, '_CACHE', {}).clear(); S = an.bake(clip)['S']; Z = np.array([deep(S, f) for f in range(f0, f1 + 1)]); print(f'{o or "as it is":60s} places inside:', (Z > .003).sum(1), ' deepest mm:', Z.max(1) * 1000)
