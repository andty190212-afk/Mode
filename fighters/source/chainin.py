"""how far the chain of the scythe sinks into the coat. usage: chainin.py clips|all [module]"""
import sys, importlib, numpy as np, time
from multiprocessing import Pool


def depth(P, T):
    """P (n, 3), T (m, 3, 3) -> greatest depth behind a triangle"""
    a = T[:, 0]; e1, e2 = T[:, 1] - a, T[:, 2] - a; n = np.cross(e1, e2); z = (n * n).sum(1) + 1e-14; w = P[:, None] - a; u = (w * n).sum(-1) / np.sqrt(z); b = (np.cross(w, e2) * n).sum(-1) / z; g = (np.cross(e1, w) * n).sum(-1) / z; m = (b > 0) & (g > 0) & (b + g < 1) & (u < 0) & (u > -.10); return np.where(m, -u, 0).max(1)


def one(a):
    cl, mod = a; t0 = time.time(); an = importlib.import_module(mod); S = an.bake(cl)['S']; o = []
    if not hasattr(S, 'coat') or len(S.coat) == 0: return cl + ' no coat (cut from a longer performance)'
    for f in range(0, S.F, 2):
        P = S.log_chain[f]; v = np.linalg.norm(P - P[-1], axis=1) > .05; d = depth(P[v], S.coat[f]) if v.any() else np.zeros(1); o.append(((d > .004).sum(), d.max(), f))
    o = np.array(o); i = o[:, 1].argmax(); return f'{cl:18s} links behind the cloth: mean {o[:, 0].mean():.2f} worst {int(o[:, 0].max())}, deepest {o[i, 1]:.3f} at frame {int(o[i, 2])}  ({time.time() - t0:.1f} s)'


if __name__ == '__main__':
    mod = sys.argv[2] if len(sys.argv) > 2 else 'rovan_anim'; an = importlib.import_module(mod)
    with Pool(4) as p:
        for r in p.imap(one, [(c, mod) for c in (an.CLIPS if sys.argv[1] == 'all' else sys.argv[1].split(','))]): print(r, flush=True)
