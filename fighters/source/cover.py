"""The outside of the coat is laid, frame by frame, upon the true shape of the legs. The cloth solver knows only round capsules and the bone chains; here the skinned mesh itself is compared with the measured
radius of thigh and shin (by height and angle) and the chains are lifted until nothing of the leg shows through. usage: cover.py who   (writes cover_<who>.npz after the skinning has been made)"""
import sys, os, importlib, numpy as np
from numba import njit
from skel import mv, nrm, T_
NT, NA, T0, T1 = 49, 48, -.12, 1.12


def shell(M, lab, names, axis=(0., .02)):
    """vertices of the outer side of the cloth, every place once"""
    V, T = M['V'], M['T']; t = T[np.isin(lab, names)[T].all(1)]; q = V[t]; n = np.cross(q[:, 1] - q[:, 0], q[:, 2] - q[:, 0]); m = q.mean(1); out = ((m[:, 0] - axis[0]) * n[:, 0] + (m[:, 1] - axis[1]) * n[:, 1]) > .15 * np.linalg.norm(n, axis=1) * np.hypot(m[:, 0] - axis[0], m[:, 1] - axis[1]); t = t[out]; i = np.unique(t); _, k, inv = np.unique(np.round(V[i] * 1e4).astype(np.int64), axis=0, return_index=True, return_inverse=True); num = np.full(len(V), -1); num[i] = np.ravel(inv); t = num[t]
    e = np.sort(np.concatenate([t[:, [0, 1]], t[:, [1, 2]], t[:, [2, 0]]]), 1); e, c = np.unique(e[e[:, 0] != e[:, 1]], axis=0, return_counts=True); rim = np.zeros(len(k), bool); rim[e[c == 1].ravel()] = True; return i[k], e, rim & (V[i[k]][:, 2] < .93), t[(t[:, 0] != t[:, 1]) & (t[:, 1] != t[:, 2]) & (t[:, 2] != t[:, 0])]      # places, neighbours, free edge, triangles


def radii(sk, M, W, J, lab, names, side):
    """largest radius of the leg about the straight line between two joints"""
    out = []; V, T = M['V'], M['T']; s = 1 if side == 'Left' else -1; t = T[np.isin(lab, names)[T].all(1)]; t = t[(V[t][:, :, 0] * s > -.005).all(1)]; u, v = (a.ravel() for a in np.meshgrid(np.linspace(0, 1, 7), np.linspace(0, 1, 7))); k = u + v <= 1.0001; b = np.stack([1 - u[k] - v[k], u[k], v[k]], 1); X = np.einsum('kj,njd->nkd', b, V[t]).reshape(-1, 3)
    Y = X[X[:, 2] < .10]; fx = sk.P[sk.ix[side + 'Foot']][0]; foot = (np.array([fx, np.percentile(Y[:, 1], 99.5) - .035, .045]), np.array([Y[Y[:, 1] < Y[:, 1].min() + .05][:, 0].mean(), np.percentile(Y[:, 1], .5) + .035, .035]))                  # heel and toe
    for a, c in (('UpperLeg', 'LowerLeg'), ('LowerLeg', 'Foot'), ('Foot', '')):
        p, q = foot if not c else (sk.P[sk.ix[side + a]], sk.P[sk.ix[side + c]]); e = q - p; L = np.linalg.norm(e); e = e / L; ex = nrm(np.array([1., 0, 0]) - e * e[0]); ey = np.cross(e, ex); w = X - p; h = w @ e; d = w - np.outer(h, e); r = np.linalg.norm(d, axis=1); an = np.arctan2(d @ ey, d @ ex) / (2 * np.pi) % 1 * NA; f = (h / L - T0) / (T1 - T0) * (NT - 1); R = np.zeros((NT, NA)); m = (f > -.5) & (f < NT - .5) & (r < .16)
        for i, j, z in zip(np.round(f[m]).astype(int), np.round(an[m]).astype(int) % NA, r[m]): R[i, j] = max(R[i, j], z)
        G = R.copy()                                                                                  # the neighbours count too: between two nodes the surface may be higher
        for di in (-1, 0, 1):
            for dj in (-1, 0, 1): G = np.maximum(G, np.roll(np.concatenate([R[:1]] * (di < 0) + [R[max(di, 0):NT + min(di, 0)]] + [R[-1:]] * (di > 0)), dj, 1))
        out.append((sk.ix[side + a], p, e, L, ex, ey, G))
    return out


def samples(sk, M, W, J, lab, legs, L):
    """points of the leg's outside with their weights (the outermost of every cell of the measured shape): the skinning bends hip and knee softly, so their shape changes with the pose"""
    V, T = M['V'], M['T']; B = [sk.ix[a + b] for a in ('Left', 'Right') for b in ('UpperLeg', 'LowerLeg', 'Foot', 'Toes')] + [sk.ix['Hips']]; Wd = np.stack([(W * (J == b)).sum(1) for b in B], 1); Wd /= np.maximum(Wd.sum(1, keepdims=True), 1e-6); u, v = (a.ravel() for a in np.meshgrid(np.linspace(0, 1, 7), np.linspace(0, 1, 7))); k = u + v <= 1.0001; b = np.stack([1 - u[k] - v[k], u[k], v[k]], 1); out = [[], [], []]
    for n, side in enumerate(('Left', 'Right')):
        s = 1 - 2 * n; t = T[np.isin(lab, legs[side])[T].all(1)]; t = t[(V[t][:, :, 0] * s > -.005).all(1)]; X = np.einsum('kj,njd->nkd', b, V[t]).reshape(-1, 3); Q = np.einsum('kj,njd->nkd', b, Wd[t]).reshape(-1, len(B))
        for g in range(3 * n, 3 * n + 3):
            _, p, e, l, ex, ey, _ = L[g]; w = X - p; h = w @ e; d = w - np.outer(h, e); r = np.linalg.norm(d, axis=1); an = np.arctan2(d @ ey, d @ ex) / (2 * np.pi) % 1 * NA; f = (h / l - T0) / (T1 - T0) * (NT - 1); m = np.where((f > -.5) & (f < NT - .5) & (r < .16))[0]; c = np.round(f[m]).astype(int) * NA + np.round(an[m]).astype(int) % NA; o = np.argsort(r[m]); best = np.full(NT * NA, -1); best[c[o]] = m[o]; best = best[best >= 0]; out[0].append(X[best]); out[1].append(Q[best]); out[2].append(np.full(len(best), g))
    return dict(cX=np.concatenate(out[0]), cW=np.concatenate(out[1]), cg=np.concatenate(out[2]), cb=np.array(B))


@njit(cache=True, fastmath=True)
def _shape(D, X, SP, cX, cW, cg, cb, lb, lp, le, lL, lx, ly, R):
    F = D.shape[0]; q = np.zeros(3); w = np.zeros(3)
    for f in range(F):
        for n in range(cX.shape[0]):
            q[:] = 0
            for i in range(cb.shape[0]):
                a = cW[n, i]
                if a < 1e-5: continue
                b = cb[i]
                for r in range(3):
                    s = X[f, b, r]
                    for c in range(3): s += D[f, b, r, c] * (cX[n, c] - SP[b, c])
                    q[r] += a * s
            g = cg[n]; b = lb[g]; h = 0.; x = 0.; y = 0.
            for r in range(3): w[r] = D[f, b, 0, r] * (q[0] - X[f, b, 0]) + D[f, b, 1, r] * (q[1] - X[f, b, 1]) + D[f, b, 2, r] * (q[2] - X[f, b, 2])
            for r in range(3): u = w[r] + SP[b, r] - lp[g, r]; h += u * le[g, r]; x += u * lx[g, r]; y += u * ly[g, r]
            t = (h / lL[g] - T0) / (T1 - T0) * (NT - 1); rr = np.sqrt(x * x + y * y)
            if t < 0 or t > NT - 1 or rr > .16: continue
            a = np.arctan2(y, x) / (2 * np.pi) * NA; a = a + NA if a < 0 else a; i0 = int(round(t)); j0 = int(round(a)) % NA
            for di in (-1, 0, 1):                                                                     # the neighbours count too
                for dj in (-1, 0, 1):
                    i = i0 + di
                    if i < 0 or i >= NT: continue
                    j = (j0 + dj) % NA
                    if rr > R[f, g, i, j]: R[f, g, i, j] = rr


def shapes(S, d):
    """radius of the limbs: one table for all frames, or one per frame if the points of the surface were kept"""
    if 'cX' not in d: return d['R'][None]
    R = np.zeros((S.F,) + d['R'].shape); _shape(S.D, S.X, S.sk.P, d['cX'], d['cW'], d['cg'], d['cb'], d['bone'], d['p'], d['e'], d['L'], d['ex'], d['ey'], R); return R


def tube(sk, M, lab, names, a, c):
    """the same for a sleeve: radius about the line from joint a to joint c, 0 where there is no cloth"""
    V, T = M['V'], M['T']; t = T[np.isin(lab, names)[T].all(1)]; u, v = (q.ravel() for q in np.meshgrid(np.linspace(0, 1, 5), np.linspace(0, 1, 5))); k = u + v <= 1.0001; b = np.stack([1 - u[k] - v[k], u[k], v[k]], 1); X = np.einsum('kj,njd->nkd', b, V[t]).reshape(-1, 3); p, q = sk.P[sk.ix[a]], sk.P[sk.ix[c]]; e = q - p; L = np.linalg.norm(e); e = e / L; ex = nrm(np.array([0., 0, 1.]) - e * e[2]); ey = np.cross(e, ex); w = X - p; h = w @ e; d = w - np.outer(h, e); r = np.linalg.norm(d, axis=1); an = np.arctan2(d @ ey, d @ ex) / (2 * np.pi) % 1 * NA; f = (h / L - T0) / (T1 - T0) * (NT - 1); R = np.zeros((NT, NA)); m = (f > -.5) & (f < NT - .5) & (r < .24)
    for i, j, z in zip(np.round(f[m]).astype(int), np.round(an[m]).astype(int) % NA, r[m]): R[i, j] = max(R[i, j], z)
    return sk.ix[a], p, e, L, ex, ey, R


def prepare(who, cloth, legs, sleeve=None, soft=False):
    am = importlib.import_module(who + '_asm'); M = am.assemble(); d = np.load(f'out/{who}/rig.npz'); lab = np.array([str(x) for x in M['label']]); sk = importlib.import_module(who + '_anim').SK; i, ed, rim, tri = shell(M, lab, cloth); L = [x for s in ('Left', 'Right') for x in radii(sk, M, d['W'], d['J'], lab, legs[s], s)]
    np.savez_compressed(f'cover_{who}.npz', V=M['V'][i].astype(float), N=M['N'][i].astype(float), J=d['J'][i].astype(np.int64), W=d['W'][i].astype(float), bone=np.array([x[0] for x in L]), p=np.array([x[1] for x in L]), e=np.array([x[2] for x in L]), L=np.array([x[3] for x in L]), ex=np.array([x[4] for x in L]), ey=np.array([x[5] for x in L]), R=np.array([x[6] for x in L]), edge=ed, rim=rim, tri=tri, **(samples(sk, M, d['W'], d['J'], lab, legs, L) if soft else {}), **({} if sleeve is None else dict(zip(('sbone', 'sp', 'se', 'sL', 'sex', 'sey', 'sR'), (np.array(v) for v in zip(*[tube(sk, M, lab, *q) for q in sleeve])))))); print(who, len(i), 'places on the outside; radius of thigh, shin, foot', *[x[6].max().round(3) for x in L[:3]])


@njit(cache=True, fastmath=True)
def _lay(P, X0, D, X, SP, V, N, J, W, ch, JB, lb, lp, le, lL, lx, ly, lR, gap, floor, its, on_, deep, wt, own):
    """P: joints (F, C, K, 3). JB[v, i]: joint number (c * K + k, -1 none) with weight ch[v, i]. own[g]: the limb turns freely under the cloth (foot), so the way out is the one of the cloth itself"""
    F, C, K = P.shape[:3]; n = V.shape[0]; m = lb.shape[0]; q = np.zeros((n, 3)); o = np.zeros((n, m, 3)); ww = np.zeros(n)
    for v in range(n):
        for i in range(JB.shape[1]):
            if JB[v, i] >= 0: ww[v] += ch[v, i] ** 2
    dP = np.zeros((C * K, 3)); w = np.zeros(3); z3 = np.zeros(3); sn = np.zeros(3)
    for f in range(F):
        dP[:] = 0; any_ = False
        ff = f if lR.shape[0] > 1 else 0
        if on_[f] <= 0: continue
        for v in range(n):
            q[v] = 0
            for i in range(J.shape[1]):
                a = W[v, i]
                if a == 0: continue
                b = J[v, i]
                for r in range(3):
                    s = X[f, b, r]
                    for c in range(3): s += D[f, b, r, c] * (V[v, c] - SP[b, c])
                    q[v, r] += a * s
            sn[:] = 0
            for i in range(J.shape[1]):
                a = W[v, i]
                if a == 0: continue
                b = J[v, i]
                for r in range(3): sn[r] += a * (D[f, b, r, 0] * N[v, 0] + D[f, b, r, 1] * N[v, 1] + D[f, b, r, 2] * N[v, 2])
            for g in range(m):                                                                        # outward direction in the rest frame of every limb
                b = lb[g]
                for r in range(3): o[v, g, r] = D[f, b, 0, r] * sn[0] + D[f, b, 1, r] * sn[1] + D[f, b, 2, r] * sn[2] if own[g] else N[v, r]
        for it in range(its):
            hit = False
            for v in range(n):
                if ww[v] < .03 or wt[f, v] < .01: continue
                for g in range(m):
                    b = lb[g]
                    for r in range(3):
                        z3[r] = q[v, r] - X[f, b, r]
                        for i in range(JB.shape[1]):
                            if JB[v, i] >= 0: z3[r] += ch[v, i] * dP[JB[v, i], r]
                    h = 0.; x = 0.; y = 0.                                                            # back into the rest frame of the limb
                    for r in range(3):
                        w[r] = D[f, b, 0, r] * z3[0] + D[f, b, 1, r] * z3[1] + D[f, b, 2, r] * z3[2]
                    for r in range(3): u = w[r] + SP[b, r] - lp[g, r]; h += u * le[g, r]; x += u * lx[g, r]; y += u * ly[g, r]
                    t = (h / lL[g] - T0) / (T1 - T0) * (NT - 1)
                    if t < 0 or t >= NT - 1: continue
                    rr = np.sqrt(x * x + y * y)
                    if rr > .16: continue
                    a = np.arctan2(y, x) / (2 * np.pi) * NA
                    if a < 0: a += NA
                    i0 = int(t); j0 = int(a) % NA; ft = t - i0; fa = a - int(a); j1 = (j0 + 1) % NA; R = (lR[ff, g, i0, j0] * (1 - fa) + lR[ff, g, i0, j1] * fa) * (1 - ft) + (lR[ff, g, i0 + 1, j0] * (1 - fa) + lR[ff, g, i0 + 1, j1] * fa) * ft
                    if R <= .02 or rr >= R + gap: continue
                    ox = 0.; oy = 0.                                                                  # outward direction of the cloth, seen along the limb
                    for r in range(3): ox += o[v, g, r] * lx[g, r]; oy += o[v, g, r] * ly[g, r]
                    on = np.sqrt(ox * ox + oy * oy)
                    if on < .3: continue
                    ox /= on; oy /= on
                    if rr > 1e-6 and (x * ox + y * oy) / rr > .5: ox, oy = x / rr, y / rr               # near the surface straight outwards, deep inside along the cloth's own outward direction
                    od = x * ox + y * oy; z = -od + np.sqrt(max(od * od - (rr * rr - (R + gap) ** 2), 0.))
                    if z <= 0: continue
                    z = min(z, deep) / ww[v] * on_[f] * wt[f, v]; hit = True; any_ = True
                    for r in range(3): z3[r] = 0.
                    for r in range(3):
                        u = lx[g, r] * ox + ly[g, r] * oy
                        for c in range(3): z3[c] += D[f, b, c, r] * u
                    for i in range(JB.shape[1]):
                        if JB[v, i] >= 0:
                            for r in range(3): dP[JB[v, i], r] += ch[v, i] * z * z3[r]
            if not hit: break
        if any_:
            for c in range(C):
                for k in range(K):
                    for r in range(3): P[f, c, k, r] += dP[c * K + k, r]
                    if P[f, c, k, 2] < floor: P[f, c, k, 2] = floor



@njit(cache=True)
def _sunk(D, X, SP, V, J, W, lb, lp, le, lL, lx, ly, lR, E, rim, lo, hi, mend, out):
    """share of the correction: parts of the cloth that have gone into the leg with their free edge look like a flap behind the leg and stay (unless shallow); a hole in the middle of the cloth is closed, a deep one only if mend is set"""
    F = D.shape[0]; n = V.shape[0]; dep = np.zeros(n); q = np.zeros(3); w = np.zeros(3); root = np.zeros(n, np.int64); big = np.zeros(n); fr = np.zeros(n, np.bool_)
    for f in range(F):
        for v in range(n):
            q[:] = 0; dep[v] = 0
            for i in range(J.shape[1]):
                a = W[v, i]
                if a == 0: continue
                b = J[v, i]
                for r in range(3):
                    s = X[f, b, r]
                    for c in range(3): s += D[f, b, r, c] * (V[v, c] - SP[b, c])
                    q[r] += a * s
            for g in range(lb.shape[0]):
                b = lb[g]; h = 0.; x = 0.; y = 0.
                for r in range(3): w[r] = D[f, b, 0, r] * (q[0] - X[f, b, 0]) + D[f, b, 1, r] * (q[1] - X[f, b, 1]) + D[f, b, 2, r] * (q[2] - X[f, b, 2])
                for r in range(3): u = w[r] + SP[b, r] - lp[g, r]; h += u * le[g, r]; x += u * lx[g, r]; y += u * ly[g, r]
                t = (h / lL[g] - T0) / (T1 - T0) * (NT - 1); rr = np.sqrt(x * x + y * y)
                if t < 0 or t >= NT - 1 or rr > .16: continue
                a = np.arctan2(y, x) / (2 * np.pi) * NA; a = a + NA if a < 0 else a; dep[v] = max(dep[v], lR[f if lR.shape[0] > 1 else 0, g, int(t), int(a) % NA] - rr)
            root[v] = v
        ch = True
        while ch:                                                                                     # what hangs together
            ch = False
            for k in range(E.shape[0]):
                a, b = E[k]
                if dep[a] > .001 and dep[b] > .001 and root[a] != root[b]: m = min(root[a], root[b]); root[a] = m; root[b] = m; ch = True
        big[:] = 0; fr[:] = False
        for v in range(n):
            if dep[v] > .001: big[root[v]] = max(big[root[v]], dep[v]); fr[root[v]] |= rim[v]
        for v in range(n):
            if dep[v] > .001 and (fr[root[v]] or not mend): u = min(1., max(0., (big[root[v]] - lo) / (hi - lo))); out[f, v] = 1 - u * u * (3 - 2 * u)
            else: out[f, v] = 1.


_D = {}


def cover(S, I, P, pose, loop, who, gap=.006, rounds=(2.6, 2.4, 2.2, 2., 1.8, 1.6, 1.4, 1.4), its=12, cap=.075, floor=.02, on=1., shallow=(.022, .045), mend=False):
    """I: bone numbers of the chains; pose(P) hangs the bones along the joints P (and returns nothing)"""
    from cloth import blur
    if who not in _D:
        p = os.path.join(os.path.dirname(os.path.abspath(__file__)), f'cover_{who}.npz'); _D[who] = dict(np.load(p)) if os.path.exists(p) else None
    d = _D[who]
    if d is None: return P
    sk = S.sk; C, K = len(I), len(I[0]); lR = shapes(S, d)
    if np.max(on) <= 0 or os.environ.get("NOCOVER"): return P
    num = {b: c * K + k for c, q in enumerate(I) for k, b in enumerate(q)}; mine = np.array([[b in num for b in r] for r in d['J']]) & (d['W'] > 0); use = np.where((d['W'] * mine).sum(1) > .3)[0]; V, N, J, W = d['V'][use], d['N'][use].copy(), d['J'][use], d['W'][use]; n = len(use); JB = np.full((n, 8), -1); ch = np.zeros((n, 8)); N[:, 2] = 0; N = nrm(N)
    for v in range(n):
        for i in range(J.shape[1]):
            b = J[v, i]
            if W[v, i] <= 0 or b not in num: continue
            u = sk.tail[b] - sk.P[b]; h = np.clip((V[v] - sk.P[b]) @ u / (u @ u), 0, 1); j = num[b]; JB[v, 2 * i] = j; ch[v, 2 * i] = W[v, i] * h
            if j % K: JB[v, 2 * i + 1] = j - 1; ch[v, 2 * i + 1] = W[v, i] * (1 - h)
    X0 = np.stack([S.X[:, q[0]] for q in I], 1); L = np.array([[np.linalg.norm(sk.tail[b] - sk.P[b]) for b in q] for q in I]); o = np.broadcast_to(np.asarray(on, float), (S.F,)).copy(); mp = np.full(len(d['V']), -1); mp[use] = np.arange(n); E = mp[d['edge']]; E = E[(E >= 0).all(1)]; wt = np.ones((S.F, n)); _sunk(S.D, S.X, sk.P, V, J, W, d['bone'], d['p'], d['e'], d['L'], d['ex'], d['ey'], lR, E, d['rim'][use], shallow[0], shallow[1], bool(mend), wt); wt = np.clip(blur(wt, 1.5, loop), 0, 1)
    own = np.array([sk.names[b].endswith('Foot') for b in d['bone']]); first = P.copy(); T = np.zeros_like(P); on = o[:, None, None, None]
    for s in rounds:                                                                              # the lift is one smooth curve over time (T); every round adds what is still missing
        Q = P.copy(); _lay(Q, X0, S.D, S.X, sk.P, V, N, J, W, ch, JB, d['bone'], d['p'], d['e'], d['L'], d['ex'], d['ey'], lR, gap, floor, its, (o > 0) * 1., .02, wt, own); dl = Q - P
        if np.abs(dl).max() < 5e-4: break
        T = blur(T + 1.35 * dl, s, loop) * on; a = np.linalg.norm(T, axis=-1, keepdims=True); T = T * np.minimum(1, (cap if not mend else 1.8 * cap) / (a + 1e-9)); P = first + T; q = X0.copy()
        for j in range(K): u = P[:, :, j] - (X0 if j == 0 else o_); o_ = P[:, :, j].copy(); q = q + u * (L[:, j] / np.linalg.norm(u, axis=-1))[..., None]; P[:, :, j] = q
        T = P - first; pose(P)
    return P


def again(S, sk, chains, who, on, loop=False, **k):
    """the same for a clip whose ends were bent to meet its neighbours. chains: names of the bones of one piece of cloth; on: share per frame (0: left as it is)"""
    from skel import between
    I = [[sk.ix[b] for b in q] for q in chains]; par = sk.par; P = np.stack([np.stack([S.X[:, b] + mv(S.D[:, b], sk.tail[b] - sk.P[b]) for b in q], 1) for q in I], 1); D0 = {b: S.D[:, b].copy() for q in I for b in q}

    def pose(P):                                                                                  # every bone turns by the shortest way, so untouched frames stay exactly as they were
        for i, q in enumerate(I):
            for j, b in enumerate(q): p = par[b]; x = S.X[:, p] + mv(S.D[:, p], sk.P[b] - sk.P[p]); S.D[:, b] = between(mv(D0[b], sk.tail[b] - sk.P[b]), P[:, i, j] - x) @ D0[b]; S.X[:, b] = x
    return cover(S, I, P, pose, loop, who, on=on, **k)


def outside(S, who):
    """the outer side of the coat as it really is in every frame (F, n, 3), and its triangles"""
    if who not in _D: _D[who] = dict(np.load(os.path.join(os.path.dirname(os.path.abspath(__file__)), f'cover_{who}.npz')))
    d = _D[who]; V, J, W = d['V'], d['J'], d['W']; B = np.unique(J[W > 0]); n = np.zeros(S.sk.n, np.int64); n[B] = np.arange(len(B)); q = np.zeros((len(V), len(B), 4)); v = np.arange(len(V))
    for i in range(J.shape[1]): w = W[:, i] * (W[:, i] > 0); b = n[J[:, i]]; np.add.at(q, (v, b, 0), w * (V - S.sk.P[J[:, i]])[:, 0]); np.add.at(q, (v, b, 1), w * (V - S.sk.P[J[:, i]])[:, 1]); np.add.at(q, (v, b, 2), w * (V - S.sk.P[J[:, i]])[:, 2]); np.add.at(q, (v, b, 3), w)
    G = np.concatenate([S.D[:, B], S.X[:, B][..., None]], 3); return np.einsum('vbc,fbrc->fvr', q, G, optimize=True), d['tri'].astype(np.int64)


@njit(cache=True, fastmath=True)
def _press(P, A, m, rest, seg, V, T, r, deep, its, on, floor, D, X, SP, lb, lp, le, lL, lx, ly, lR):
    """chains lying on cloth: joints P (F, n, 3), joint 0 and the end A stay. every link is pushed to the outer side of the cloth and keeps its length"""
    F = P.shape[0]; U = np.array([0., .25, .5, .75]); d = np.zeros(3); a = np.zeros(3); e1 = np.zeros(3); e2 = np.zeros(3); w = np.zeros(3); nn = np.zeros(3); best = np.zeros(3); nt = T.shape[0]; box = np.zeros((nt, 6)); N = np.zeros((nt, 3)); mark = np.zeros(nt, np.int64)
    for f in range(F):
        if on[f] <= 0 or m[f] < 1: continue
        x = P[f]; M = m[f]; lo = np.array([1e9] * 3); hi = -lo
        for j in range(M + 1):
            for i in range(3): lo[i] = min(lo[i], x[j, i]); hi[i] = max(hi[i], x[j, i])
        for i in range(3): lo[i] = min(lo[i], A[f, i]) - deep - .04; hi[i] = max(hi[i], A[f, i]) + deep + .04
        nk = 0
        for k in range(nt):                                                                           # the triangles near the chain
            ok = True
            for i in range(3):
                p, q, z = V[f, T[k, 0], i], V[f, T[k, 1], i], V[f, T[k, 2], i]; box[nk, i] = min(p, q, z); box[nk, 3 + i] = max(p, q, z)
                if box[nk, i] > hi[i] or box[nk, 3 + i] < lo[i]: ok = False; break
            if not ok: continue
            for i in range(3): e1[i] = V[f, T[k, 1], i] - V[f, T[k, 0], i]; e2[i] = V[f, T[k, 2], i] - V[f, T[k, 0], i]
            nn[0] = e1[1] * e2[2] - e1[2] * e2[1]; nn[1] = e1[2] * e2[0] - e1[0] * e2[2]; nn[2] = e1[0] * e2[1] - e1[1] * e2[0]; z = np.sqrt(nn[0] ** 2 + nn[1] ** 2 + nn[2] ** 2)
            if z < 1e-9: continue
            for i in range(3): N[nk, i] = nn[i] / z
            mark[nk] = k; nk += 1
        za = 1e9; skip = 0.                                                                           # the cuff itself is behind the edge of the coat: the chain next to it hangs as it is
        for q in range(nk):
            if A[f, 0] < box[q, 0] - deep or A[f, 0] > box[q, 3] + deep or A[f, 1] < box[q, 1] - deep or A[f, 1] > box[q, 4] + deep or A[f, 2] < box[q, 2] - deep or A[f, 2] > box[q, 5] + deep: continue
            k = mark[q]; s = 0.
            for i in range(3): w[i] = A[f, i] - V[f, T[k, 0], i]; s += w[i] * N[q, i]
            if s >= 0 or s < -deep or s >= za: continue
            for i in range(3): e1[i] = V[f, T[k, 1], i] - V[f, T[k, 0], i]; e2[i] = V[f, T[k, 2], i] - V[f, T[k, 0], i]; w[i] -= s * N[q, i]
            g11 = e1[0] ** 2 + e1[1] ** 2 + e1[2] ** 2; g22 = e2[0] ** 2 + e2[1] ** 2 + e2[2] ** 2; g12 = e1[0] * e2[0] + e1[1] * e2[1] + e1[2] * e2[2]; b1 = w[0] * e1[0] + w[1] * e1[1] + w[2] * e1[2]; b2 = w[0] * e2[0] + w[1] * e2[1] + w[2] * e2[2]; dt = g11 * g22 - g12 * g12
            if dt < 1e-16: continue
            c1 = (g22 * b1 - g12 * b2) / dt; c2 = (g11 * b2 - g12 * b1) / dt
            if c1 < -.02 or c2 < -.02 or c1 + c2 > 1.02: continue
            za = s; skip = .30
        for it in range(its):
            hit = False
            for j in range(M + 1):
                last = j == M; ln = rest[f] if last else seg
                if ln < .004: continue
                for h in range(4):
                    u = U[h]
                    if j == 0 and h == 0: continue
                    for i in range(3): a[i] = x[j, i] * (1 - u) + (A[f, i] if last else x[j + 1, i]) * u
                    if skip > 0 and (a[0] - A[f, 0]) ** 2 + (a[1] - A[f, 1]) ** 2 + (a[2] - A[f, 2]) ** 2 < skip * skip: continue
                    z = 1e9
                    for q in range(nk):
                        if a[0] < box[q, 0] - deep or a[0] > box[q, 3] + deep or a[1] < box[q, 1] - deep or a[1] > box[q, 4] + deep or a[2] < box[q, 2] - deep or a[2] > box[q, 5] + deep: continue
                        k = mark[q]; s = 0.
                        for i in range(3): w[i] = a[i] - V[f, T[k, 0], i]; s += w[i] * N[q, i]
                        if s >= r or s < -deep or s >= z: continue
                        for i in range(3): e1[i] = V[f, T[k, 1], i] - V[f, T[k, 0], i]; e2[i] = V[f, T[k, 2], i] - V[f, T[k, 0], i]; w[i] -= s * N[q, i]
                        g11 = e1[0] ** 2 + e1[1] ** 2 + e1[2] ** 2; g22 = e2[0] ** 2 + e2[1] ** 2 + e2[2] ** 2; g12 = e1[0] * e2[0] + e1[1] * e2[1] + e1[2] * e2[2]; b1 = w[0] * e1[0] + w[1] * e1[1] + w[2] * e1[2]; b2 = w[0] * e2[0] + w[1] * e2[1] + w[2] * e2[2]; dt = g11 * g22 - g12 * g12
                        if dt < 1e-16: continue
                        c1 = (g22 * b1 - g12 * b2) / dt; c2 = (g11 * b2 - g12 * b1) / dt
                        if c1 < -.12 or c2 < -.12 or c1 + c2 > 1.12: continue
                        z = s
                        for i in range(3): best[i] = N[q, i]
                    if z > 1e8:                                                                       # legs and sleeve: measured radius by height and angle
                        z = r
                        for q in range(lb.shape[0]):
                            b = lb[q]; hh = 0.; ax = 0.; ay = 0.
                            for i in range(3): w[i] = D[f, b, 0, i] * (a[0] - X[f, b, 0]) + D[f, b, 1, i] * (a[1] - X[f, b, 1]) + D[f, b, 2, i] * (a[2] - X[f, b, 2]) + SP[b, i] - lp[q, i]
                            for i in range(3): hh += w[i] * le[q, i]; ax += w[i] * lx[q, i]; ay += w[i] * ly[q, i]
                            t = (hh / lL[q] - T0) / (T1 - T0) * (NT - 1)
                            if t < 0 or t >= NT - 1: continue
                            s = np.sqrt(ax * ax + ay * ay)
                            if s > .27 or s < 1e-5: continue
                            c1 = np.arctan2(ay, ax) / (2 * np.pi) * NA; c1 = c1 + NA if c1 < 0 else c1; k = int(t); n1 = int(c1) % NA; c2 = c1 - int(c1); t -= k; R = (lR[q, k, n1] * (1 - c2) + lR[q, k, (n1 + 1) % NA] * c2) * (1 - t) + (lR[q, k + 1, n1] * (1 - c2) + lR[q, k + 1, (n1 + 1) % NA] * c2) * t
                            if R < .025 or s - R >= z: continue
                            z = s - R
                            for i in range(3): best[i] = 0.
                            for i in range(3):
                                c1 = (lx[q, i] * ax + ly[q, i] * ay) / s
                                for c in range(3): best[c] += D[f, b, c, i] * c1
                        if z >= r: continue
                    hit = True; g = min(r - z, .015); wa = 0. if j == 0 else (1 - u); wb = 0. if last else u; t = wa * wa + wb * wb
                    if t < 1e-6: continue
                    for i in range(3):
                        x[j, i] += best[i] * g * wa / t
                        if not last: x[j + 1, i] += best[i] * g * wb / t
            for _ in range(6):
                for v in range(2):
                    for q in range(M + 1):
                        j = q if v == 0 else M - q; last = j == M; ln = rest[f] if last else seg; z = 0.
                        for i in range(3): d[i] = (A[f, i] if last else x[j + 1, i]) - x[j, i]; z += d[i] * d[i]
                        z = np.sqrt(z) + 1e-12; e = (z - ln) / z; wa = 0. if j == 0 else 1.; wb = 0. if last else 1.; t = wa + wb
                        if t == 0: continue
                        for i in range(3):
                            x[j, i] += d[i] * e * wa / t
                            if not last: x[j + 1, i] -= d[i] * e * wb / t
                for j in range(1, M + 1): x[j, 2] = max(x[j, 2], floor)
            if not hit: break


def drape(S, who, P, A, L, seg, on=1., loop=False, r=.021, deep=.12, its=14, rounds=(2.6, 2.4, 2.2, 2., 1.8, 1.5, 1.2, 1.), floor=.018, cap=.14):
    """a chain hangs in front of the coat, not through it. P: joints (F, n, 3) from the far end to the sleeve A, L: length that is out, on: share per frame. returns the joints; the way out is one smooth curve over time"""
    from cloth import blur
    V, T = outside(S, who); d = _D[who]; tb = [np.ascontiguousarray(np.concatenate([d[a], d[b]]) if b in d else d[a]) for a, b in zip(('bone', 'p', 'e', 'L', 'ex', 'ey', 'R'), ('sbone', 'sp', 'se', 'sL', 'sex', 'sey', 'sR'))]; geo = (np.ascontiguousarray(S.D, float), np.ascontiguousarray(S.X, float), np.ascontiguousarray(S.sk.P, float), *tb); F = S.F; m = (np.asarray(L) / seg).astype(np.int64); rest = L - m * seg; on = np.broadcast_to(np.asarray(on, float), (F,)).copy(); D = np.zeros_like(P); see = (np.arange(P.shape[1])[None] <= m[:, None]) & (np.arange(P.shape[1])[None] > 0)
    calm = loop and np.where(see[..., None], P.max(0) - P.min(0), 0).max() < .12
    for s in ((99, 99, 99) if calm else ()) + rounds:                                             # in a quiet loop the chain lies the same way all the time: the largest offset is taken for every frame, then only the rest is added
        if calm and s < 90: s = max(s, F / 24)
        Q = np.ascontiguousarray(P + D); _press(Q, np.ascontiguousarray(A, float), m, np.ascontiguousarray(rest, float), seg, V, T, r, deep, its, (on > 0) * 1., floor, *geo); d = np.where(see[..., None], Q - P - D, 0)
        if np.abs(d).max() < 8e-4: break
        if s > 90: D = np.where(see[..., None], (D + d)[np.linalg.norm(d, axis=2).sum(1).argmax()][None], 0); continue
        D = blur(D + 1.25 * d, s, loop) * on[:, None, None]; a = np.linalg.norm(D, axis=-1, keepdims=True); D = D * np.minimum(1, cap / (a + 1e-9))
    return P + np.where(see[..., None], D, 0)


def ward(S, who, P, r, h=6, reach=.17, cap=.16, loop=False):
    """how far (F, 3) the points P (F, n, 3) have to move so that they lie in front of the coat and not behind it. r: distance they must keep; h: the way there and back takes about this many frames"""
    from scipy.spatial import cKDTree
    from scipy.ndimage import maximum_filter1d
    from cloth import blur
    if who not in _D: _D[who] = dict(np.load(os.path.join(os.path.dirname(os.path.abspath(__file__)), f'cover_{who}.npz')))
    d = _D[who]; V, N, J, W = d['V'], d['N'], d['J'], d['W']; F = S.F; o = np.zeros((F, 3)); sk = S.sk; r = np.broadcast_to(np.asarray(r, float), P.shape[1:2])
    for f in range(F):
        X = np.einsum('vi,vir->vr', W, S.X[f][J] + np.einsum('virc,vic->vir', S.D[f][J], V[:, None] - sk.P[J])); n = nrm(np.einsum('vi,virc,vc->vr', W, S.D[f][J], N)); t = cKDTree(X)
        for _ in range(8):
            q = P[f] + o[f]; e, i = t.query(q, distance_upper_bound=reach); k = np.where(np.isfinite(e))[0]
            if not len(k): break
            w = q[k] - X[i[k]]; z = (w * n[i[k]]).sum(1); lat = np.linalg.norm(w - z[:, None] * n[i[k]], axis=1); v = np.where(lat < .035, r[k] - z, 0); j = v.argmax()
            if v[j] < .002: break
            o[f] += n[i[k[j]]] * v[j] * .8
    m = np.linalg.norm(o, axis=1)
    if m.max() < .004: return np.zeros((F, 3))
    g = blur(maximum_filter1d(np.minimum(m, cap), 2 * h + 1, mode='wrap' if loop else 'nearest'), .55 * h, loop); u = blur(o, .8 * h, loop); return u / (np.linalg.norm(u, axis=1, keepdims=True) + 1e-6) * g[:, None]


if __name__ == '__main__':
    A = dict(rovan=(('panels',), dict(Left=('trouser', 'boot_L'), Right=('trouser', 'boot_R')), [(('sleeve',), 'LeftLowerArm', 'LeftHand')] + [(('coat', 'torso', 'tank', 'sash'), a, b) for a, b in (('Hips', 'Spine'), ('Spine', 'Chest'), ('Chest', 'UpperChest'), ('UpperChest', 'Neck'))]),
             apo=(('panels',), dict(Left=('trouser', 'boot_L'), Right=('trouser', 'boot_R')), None, True))
    prepare(sys.argv[1], *A[sys.argv[1]])
