"""does the cane go through the coat, the legs or the body? its axis and four lines on its surface against the real mesh. usage: canecoat.py clips|all [step]"""
import sys, numpy as np, rast, apo_anim as an, apo_asm as am
from numba import njit
from multiprocessing import Pool
from skel import *
L = list(an.CLIPS) if sys.argv[1] == 'all' else sys.argv[1].split(','); st = int(sys.argv[2]) if len(sys.argv) > 2 else 2
M = am.assemble(); d = np.load(f'out/{getattr(am, "DIR", "apo")}/rig.npz'); J, W = d['J'], d['W']; lab = np.array([str(x) for x in M['label']]); T = M['T']; T = T[np.isin(lab[T[:, 0]], ('panels', 'coat', 'trouser', 'boot_L', 'boot_R', 'vest', 'belt', 'sleeve_L', 'sleeve_R', 'mantle', 'scarf', 'arm_L', 'arm_R'))]
cv = np.where(np.isin(lab, ('cane',)))[0]; print('cane points', len(cv), 'from', M['V'][cv].min(0).round(3), 'to', M['V'][cv].max(0).round(3)) if __name__ == '__main__' else None


@njit(cache=True)
def hit(A, B, V, T, out, pos):
    for i in range(len(A)):
        d = B[i] - A[i]; n = 0
        for k in range(len(T)):
            p = V[T[k, 0]]; q = V[T[k, 1]]; r = V[T[k, 2]]; ok = True
            for c in range(3):
                if min(p[c], q[c], r[c]) > max(A[i, c], B[i, c]) or max(p[c], q[c], r[c]) < min(A[i, c], B[i, c]): ok = False; break
            if not ok: continue
            e1 = q - p; e2 = r - p; h = np.cross(d, e2); a = (e1 * h).sum()
            if abs(a) < 1e-14: continue
            s = A[i] - p; u = (s * h).sum() / a
            if u < 0 or u > 1: continue
            g = np.cross(s, e1); v = (d * g).sum() / a
            if v < 0 or u + v > 1: continue
            t = (e2 * g).sum() / a
            if 0 <= t <= 1:
                if n < 40: out[i, n] = k; pos[i, n] = t
                n += 1
        out[i, 40] = n


def one(cl):
    S = an.bake(cl)['S']; K = S.skin(); V, N, G4 = np.empty_like(M['V']), np.empty_like(M['N']), np.empty((len(M['V']), 4)); o = []
    P = M['V'][cv]; ax = np.linalg.svd(P - P.mean(0), full_matrices=False)[2][0]; t = (P - P.mean(0)) @ ax; lo, hi = t.min(), t.max(); n = 24; jj = J[cv]; ww = W[cv]
    seg = [(P.mean(0) + ax * (lo + (hi - lo) * k / n)) for k in range(n + 1)]; b = np.argmax(np.bincount(jj[:, 0], weights=ww[:, 0]))
    for f in range(0, S.F, st):
        rast.skin(M['V'], M['N'], M['TG'], J, W, K[f], V, N, G4); X = np.array([K[f][b][:3, :3] @ q + K[f][b][:3, 3] for q in seg]); out = np.zeros((n, 41), np.int64); pos = np.zeros((n, 40)); hit(X[:-1].astype(float), X[1:].astype(float), V.astype(float), T, out, pos); m = out[:, 40].sum()
        if m: o.append((m, f, sorted({f'{lab[T[out[i, j], 0]]}@{(i + pos[i, j]) / n:.2f}' for i in range(n) for j in range(min(out[i, 40], 40))})[:5]))
    return f'{cl:12s} {S.F:4d} frames, cane inside something in {len(o) * st:3d}: ' + '  '.join(f'{f}:{" ".join(w)}' for m, f, w in o[:10])


if __name__ == '__main__':
    an.POSES.load()
    with Pool(4) as p:
        for r in p.imap(one, L): print(r[:900], flush=True)
