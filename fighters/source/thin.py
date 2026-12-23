"""does the lining of a coat come through the outside? thickness of the cloth in every frame against the rest pose. usage: thin.py who label clips|all [step]"""
import sys, importlib, numpy as np, rast
from numba import njit
from scipy.spatial import cKDTree
from multiprocessing import Pool


@njit(cache=True)
def vnorm(V, T):
    N = np.zeros_like(V)
    for t in range(len(T)):
        a, b, c = T[t]; u = V[b] - V[a]; w = V[c] - V[a]; n = np.array([u[1] * w[2] - u[2] * w[1], u[2] * w[0] - u[0] * w[2], u[0] * w[1] - u[1] * w[0]])
        for k in (a, b, c): N[k] += n
    for i in range(len(V)): N[i] /= np.sqrt((N[i] ** 2).sum()) + 1e-12
    return N


def one(a):
    who, lab, cl, step = a; an = importlib.import_module(who + '_anim'); am = importlib.import_module(who + '_asm'); M = am.assemble(); d = np.load(f'out/{who}/rig.npz'); J, W = d['J'], d['W']; L = M['label'].astype(str); V0, T = M['V'], M['T']
    _, rep, inv = np.unique(np.round(V0, 6), axis=0, return_index=True, return_inverse=True); inv = inv.ravel(); m = np.isin(L, lab.split(',')); tm = m[T].all(1); Tw = inv[T[tm]].astype(np.int64); N0 = vnorm(V0[rep].astype(float), Tw); I = np.unique(Tw); P = V0[rep][I].astype(float); Q = N0[I]; tr = cKDTree(P); A, B = [], []
    for i, q in enumerate(tr.query_ball_point(P, .016)):
        q = [j for j in q if Q[j] @ Q[i] < -.6 and (P[i] - P[j]) @ Q[i] > .001]
        if q: j = q[int(np.argmin([np.linalg.norm(np.cross(P[i] - P[k], Q[i])) for k in q]))]; A.append(i); B.append(j)
    A, B = I[np.array(A)], I[np.array(B)]; t0 = ((V0[rep][A] - V0[rep][B]) * N0[A]).sum(1); S = an.bake(cl)['S']; K = S.skin(); V, N, G4 = np.empty_like(M['V']), np.empty_like(M['N']), np.empty((len(V0), 4)); o = []
    for f in range(0, S.F, step):
        rast.skin(M['V'], M['N'], M['TG'], J, W, K[f], V, N, G4); X = V[rep].astype(float); n = vnorm(X, Tw); r = ((X[A] - X[B]) * n[A]).sum(1) / t0; o.append((f, (r < .1).mean() * 100, (r < -.2).mean() * 100, np.median(r)))
    o = np.array(o); i = o[:, 1].argmax(); w = np.argsort(-o[:, 1])[:4]; return f'{cl:18s} pairs {len(A)}  collapsed: mean {o[:, 1].mean():.2f} % worst {o[i, 1]:.2f} %, crossed worst {o[:, 2].max():.2f} %  frames ' + ' '.join(f'{int(o[k, 0])}:{o[k, 1]:.1f}' for k in w)


if __name__ == '__main__':
    who, lab, cl = sys.argv[1:4]; st = int(sys.argv[4]) if len(sys.argv) > 4 else 3; an = importlib.import_module(who + '_anim'); L = list(an.CLIPS) if cl == 'all' else cl.split(',')
    with Pool(3) as p:
        for r in p.imap(one, [(who, lab, c, st) for c in L]): print(r, flush=True)
