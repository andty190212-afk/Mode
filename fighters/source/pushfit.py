"""which push keeps the coat best out of the legs, clip by clip (solver alone, without the laying step). usage: pushfit.py who clips|all "k=v,k=v" ..."""
import sys, os, importlib, numpy as np
os.environ['NOCOVER'] = '1'
from multiprocessing import Pool
import cover as CV


def deep(S, f, d, sk):
    V, J, W = d['V'], d['J'], d['W']; NT, NA, T0, T1 = CV.NT, CV.NA, CV.T0, CV.T1; q = np.einsum('vi,vir->vr', W, S.X[f][J] + np.einsum('virc,vic->vir', S.D[f][J], V[:, None] - sk.P[J])); z = np.zeros(len(q))
    for g, b in enumerate(d['bone']):
        w = (q - S.X[f, b]) @ S.D[f, b] + sk.P[b] - d['p'][g]; h, x, y = w @ d['e'][g], w @ d['ex'][g], w @ d['ey'][g]; t = (h / d['L'][g] - T0) / (T1 - T0) * (NT - 1); rr = np.hypot(x, y); a = np.arctan2(y, x) / (2 * np.pi) % 1 * NA; m = (t >= 0) & (t < NT - 1) & (rr < .2); r = np.zeros(len(q)); r[m] = d['R'][g][t[m].astype(int), a[m].astype(int) % NA]; z = np.maximum(z, np.where(r > .02, r - rr, 0))
    return z


def one(a):
    who, clip, o = a; an = importlib.import_module(who + '_anim'); d = dict(np.load(f'cover_{who}.npz')); base = an.cloth; kv = eval(f'dict({o})')
    def cl(S, ch, ou, **k):
        if 'Coat' in ch[0][0]: k.update(kv)
        return base(S, ch, ou, **k)
    an.cloth = cl; getattr(an, '_CACHE', {}).clear(); S = an.bake(clip)['S']; sk = an.SK; Z = np.array([deep(S, f, d, sk) for f in range(S.F)]); from skel import mv
    b = [i for i, n in enumerate(sk.names) if n.startswith('Coat')]; X = np.stack([S.X[:, i] + mv(S.D[:, i], sk.tail[i] - sk.P[i]) for i in b], 1); r = X - S.X[:, sk.ix['Hips']][:, None]; A = np.linalg.norm(r[2:] - 2 * r[1:-1] + r[:-2], axis=2) * 1000
    an.cloth = base; return clip, o, np.maximum(Z - .012, 0).sum() * 1000 / S.F, Z.max() * 1000, Z.max(1).argmax(), A.max(), np.sqrt((A ** 2).mean())


if __name__ == '__main__':
    who, cl = sys.argv[1:3]; an = importlib.import_module(who + '_anim'); L = list(an.CLIPS) if cl == 'all' else cl.split(','); O = sys.argv[3:]
    if getattr(an, 'POSES', None): an.POSES.load()
    with Pool(4, maxtasksperchild=4) as p:
        R = p.map(one, [(who, c, o) for c in L for o in O], chunksize=1)
    for i, c in enumerate(L): print(f'{c:18s}', '   '.join(f'[{o}] {s:6.1f} max {m:4.0f}@{f:<3d} pop {a:4.0f}' for _, o, s, m, f, a, _ in R[i * len(O):(i + 1) * len(O)]), flush=True)
