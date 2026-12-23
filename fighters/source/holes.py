"""where legs show through the cloth of the coat, seen from twelve sides. usage: holes.py who clips|all [step] [cloth,labels leg,labels]"""
import sys, importlib, numpy as np, rast, time
from numba import njit
from multiprocessing import Pool
RES = 160                                                                                             # pixels per metre
SETS = dict(rovan=(('panels',), ('trouser', 'boot_L', 'boot_R')), apo=(('skirt', 'panels', 'robe', 'coat'), ('trouser', 'boot_L', 'boot_R', 'legs')))


@njit(cache=True)
def scan(kind, dep, piece, reach, lo, hi, out):
    """leg pixels that stand a little (lo..hi) before the cloth to their left and right, or above and below"""
    H, W = kind.shape; n = 0
    for y in range(H):
        for x in range(W):
            if kind[y, x] != 2: continue
            for ax in range(2):
                a = b = 0; za = zb = 0.; pa = pb = -1
                for s in range(1, reach):
                    if a == 0:
                        i, j = (y, x - s) if ax == 0 else (y - s, x)
                        if i < 0 or j < 0: break
                        if kind[i, j] == 1: a = s; za = dep[i, j]; pa = piece[i, j]
                        elif kind[i, j] == 0: break
                    if b == 0:
                        i, j = (y, x + s) if ax == 0 else (y + s, x)
                        if i >= H or j >= W: break
                        if kind[i, j] == 1: b = s; zb = dep[i, j]; pb = piece[i, j]
                        elif kind[i, j] == 0: break
                    if a and b: break
                if a and b and pa == pb:                                                              # both sides belong to one and the same piece of cloth
                    z = (za * b + zb * a) / (a + b) - dep[y, x]                                       # how far the leg stands before the cloth
                    if lo < z < hi: out[n, 0] = y; out[n, 1] = x; out[n, 2] = z; n += 1; break
    return n


def pieces(T, V):
    from scipy.sparse import coo_matrix
    from scipy.sparse.csgraph import connected_components
    n = len(V); w = np.unique(np.round(V * 1e5).astype(np.int64), axis=0, return_inverse=True)[1].ravel(); T = w[T]; e = np.concatenate([T[:, [0, 1]], T[:, [1, 2]]]); return connected_components(coo_matrix((np.ones(len(e)), (e[:, 0], e[:, 1])), (n, n)), directed=False)[1][w]      # vertices split by the unwrap count as one


def one(a):
    who, clip, step = a; an = importlib.import_module(who + '_anim'); am = importlib.import_module(who + '_asm'); M = am.assemble(); d = np.load(f'out/{who}/rig.npz'); lab = np.array([str(x) for x in M['label']]); C, L = SETS[who]; ic, il = np.isin(lab, C), np.isin(lab, L); io = np.isin(lab, ('sash', 'sashends', 'coat', 'torso', 'tank', 'hand_L', 'hand_R', 'belt')) & ~ic & ~il; use = np.where(ic | il | io)[0]; new = np.full(len(lab), -1); new[use] = np.arange(len(use)); T = M['T']; T = new[T[(ic | il | io)[T].all(1)]].astype(np.int32); kc = np.where(ic, 1, np.where(il, 2, 0))[use][T[:, 0]]; R0 = M['V'][use][T]; nr = np.cross(R0[:, 1] - R0[:, 0], R0[:, 2] - R0[:, 0]); mid = R0.mean(1) - (0, .02, 0); kc[(kc == 1) & ((nr * mid)[:, :2].sum(1) <= 0)] = 0; pc = pieces(T, M['V'][use])[T[:, 0]]; V0, N0, G0, J, W = (np.ascontiguousarray(q[use]) for q in (M['V'], M['N'], M['TG'], d['J'], d['W'])); V, N, G = np.empty_like(V0), np.empty_like(N0), np.empty_like(G0); S = an.bake(clip)['S']; K = S.skin(); R = []; SK = an.SK; w, h = int(1.9 * RES), int(1.5 * RES); cull = np.zeros(len(T), bool); out = np.zeros((w * h, 3))
    for f in range(0, S.F, step):
        rast.skin(V0, N0, G0, J, W, K[f], V, N, G); hip = S.X[f, SK.ix['Hips']]; top = hip[2] - .02
        for az in range(0, 360, 30):
            z = np.radians(az); e = np.array([np.sin(z), -np.cos(z), .12]); e /= np.linalg.norm(e); r = np.array([np.cos(z), np.sin(z), 0]); u = np.cross(e, r); u = u if u[2] > 0 else -u; P = V - hip; S2 = np.stack([(P @ r) * RES + w / 2, -(P @ u) * RES + .22 * RES, (P @ e) + 6.], 1); zb = np.zeros((h, w)); tid = np.full((h, w), -1, np.int32); b0, b1 = np.zeros((h, w)), np.zeros((h, w)); rast.raster(S2, T, cull, w, h, 1, zb, tid, b0, b1)
            kind = np.where(tid < 0, 0, kc[tid]).astype(np.int8); n = scan(kind, -zb, np.where(tid < 0, -1, pc[tid]), int(.16 * RES), .0005, .035, out)
            if n: i = out[:n, 2].argmax(); y, x = int(out[i, 0]), int(out[i, 1]); t = T[tid[y, x]]; q = V[t].mean(0); R.append((n / RES ** 2 * 1e4, f, az, out[i, 2], str(lab[use][t[0]]), M['V'][use][t].mean(0).round(2).tolist()))
    F = len(range(0, S.F, step)); A = np.zeros(F)
    for q in R: A[q[1] // step] = max(A[q[1] // step], q[0])
    if not R: return clip, 0., 0., ''
    b = max(R, key=lambda q: q[0]); return clip, A.mean(), A.max(), f'worst {b[0]:5.1f} cm2 at frame {b[1]} from {b[2]:3d} deg, {b[3] * 1000:.0f} mm out, {b[4]} at rest {b[5]}; frames with more than 2 cm2: {(A > 2).sum()} of {F}'


if __name__ == '__main__':
    who, cl = sys.argv[1:3]; step = int(sys.argv[3]) if len(sys.argv) > 3 else 3; an = importlib.import_module(who + '_anim'); t0 = time.time(); L = list(an.CLIPS) if cl == 'all' else cl.split(',')
    getattr(an, 'POSES', None) and an.POSES.load()
    with Pool(4) as p:
        for c, m, w, s in p.imap(one, [(who, c, step) for c in L]): print(f'{c:18s} mean {m:5.1f} cm2  {s}', flush=True)
    print(f'{time.time() - t0:.0f} s')
