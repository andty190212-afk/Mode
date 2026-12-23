"""where links of the chain go right through the cloth, tested against the real mesh of the coat. usage: chaincross.py clips|all [step]"""
import sys, importlib, numpy as np, rast
from numba import njit
from multiprocessing import Pool
import rovan_anim as an, rovan_asm as am
from skel import *
L = list(an.CLIPS) if sys.argv[1] == 'all' else sys.argv[1].split(','); st = int(sys.argv[2]) if len(sys.argv) > 2 else 2
M = am.assemble(); d = np.load('out/rovan/rig.npz'); J, W = d['J'], d['W']; lab = M['label']; TRI = M['F'] if 'F' in M else M['T']; TRI = TRI[np.isin(lab[TRI[:, 0]], ('panels', 'skirt', 'coat', 'sleeve', 'tank', 'torso', 'trouser'))]; cloth = np.isin(lab[TRI[:, 0]], ('panels', 'skirt', 'coat', 'sleeve'))


@njit(cache=True)
def cross(A, B, V, T, out):
    for i in range(len(A)):
        d = B[i] - A[i]; n = 0
        for k in range(len(T)):
            p = V[T[k, 0]]; q = V[T[k, 1]]; r = V[T[k, 2]]
            if min(p[2], q[2], r[2]) > max(A[i, 2], B[i, 2]) or max(p[2], q[2], r[2]) < min(A[i, 2], B[i, 2]): continue
            if min(p[0], q[0], r[0]) > max(A[i, 0], B[i, 0]) or max(p[0], q[0], r[0]) < min(A[i, 0], B[i, 0]): continue
            e1 = q - p; e2 = r - p; h = np.cross(d, e2); a = e1 @ h
            if abs(a) < 1e-12: continue
            s = A[i] - p; u = (s @ h) / a
            if u < 0 or u > 1: continue
            g = np.cross(s, e1); v = (d @ g) / a
            if v < 0 or u + v > 1: continue
            t = (e2 @ g) / a
            if 0 <= t <= 1: n += 1
        out[i] = n


def one(cl):
    S = an.bake(cl)['S']; K = S.skin(); V, N, G4 = np.empty_like(M['V']), np.empty_like(M['N']), np.empty((len(M['V']), 4)); o = []; ch = an.CB
    for f in range(0, S.F, st):
        rast.skin(M['V'], M['N'], M['TG'], J, W, K[f], V, N, G4); s = S.S[f, ch]; vis = s > .3; A = S.X[f, ch]; B = A + mv(S.D[f, ch], (an.SK.tail - an.SK.P)[ch]) * s[:, None]; r = np.zeros(len(ch), np.int64); cross(np.ascontiguousarray(A[vis], float), np.ascontiguousarray(B[vis], float), np.ascontiguousarray(V, float), np.ascontiguousarray(TRI, np.int64), r); o.append(((r > 0).sum(), f))
    o = np.array(o); b = o[o[:, 0] > 0]; i = o[:, 0].argmax(); return f'{cl:18s} frames with a link through the cloth {100 * len(b) / len(o):3.0f} %, at most {o[i, 0]} links at frame {o[i, 1]}   ' + (f'frames {" ".join(str(x) for x in b[:14, 1])}' if len(b) else '')


if __name__ == '__main__':
    an.POSES.load()
    with Pool(4) as p:
        for r in p.imap(one, L): print(r, flush=True)
