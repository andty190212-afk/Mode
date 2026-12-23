"""where the shaft of the scythe goes through the cloth of the coat. usage: shaftcoat.py clips|all"""
import sys, importlib, numpy as np, time
from multiprocessing import Pool


def cross(a, b, T):
    """crossings of the segment a-b with triangles T (m, 3, 3): parameter 0..1 of each"""
    d = b - a; e1, e2 = T[:, 1] - T[:, 0], T[:, 2] - T[:, 0]; h = np.cross(d, e2); q = (e1 * h).sum(1); ok = np.abs(q) > 1e-12; f = 1 / np.where(ok, q, 1); s = a - T[:, 0]; u = f * (s * h).sum(1); g = np.cross(s, e1); v = f * (g @ d); t = f * (e2 * g).sum(1); m = ok & (u >= 0) & (v >= 0) & (u + v <= 1) & (t >= 0) & (t <= 1); return t[m]


def one(cl):
    an = importlib.import_module('rovan_anim'); G = an.G; b = an.bake(cl); S = b['S']
    if not hasattr(S, 'coat') or len(S.coat) == 0: return cl + ' -'
    X = S.X[:, an.IX['Scythe']]; w = S.D[:, an.IX['Scythe']] @ (G.SCYTHE_AXIS if hasattr(G, 'SCYTHE_AXIS') else np.array([0, 0, 1.])); o = []
    for f in range(S.F):
        t = cross(X[f] - w[f] * abs(G.BUTT), X[f] + w[f] * G.TOP, S.coat[f]); o.append(len(t))
    o = np.array(o); fr = np.where(o)[0]; r = ''
    if len(fr): p = np.split(fr, np.where(np.diff(fr) > 2)[0] + 1); r = ' '.join(f'{q[0] / 60:.2f}-{q[-1] / 60:.2f}' for q in p)
    return f'{cl:18s} {len(fr) / S.F * 100:4.0f} % of the frames  {r}'


if __name__ == '__main__':
    an = importlib.import_module('rovan_anim'); print('BUTT', an.G.BUTT, 'TOP', an.G.TOP)
    with Pool(4) as p:
        for r in p.imap(one, an.CLIPS if sys.argv[1] == 'all' else sys.argv[1].split(',')): print(r, flush=True)
