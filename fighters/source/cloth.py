"""coat, sash and long hair: chains of nodes with real lengths, air drag, bending limits and shear links; the surface BETWEEN the chains is tested against the legs too, so limbs cannot poke through"""
import numpy as np
from numba import njit
from skel import *


@njit(cache=True, fastmath=True)
def _cloth(X0, U0, Tg, O, OM, L, ks, cs, g, wind, drag, A, B, ra, rb, md, push, link, smp, near, floor, inner, bend, clim, sub, reps, loop, dt, its, fling, grip, still, ins, firm, roof, thk, rise, P):
    F, C, K = Tg.shape[:3]; x = Tg[0].copy(); v = np.zeros((C, K, 3)); xn = x.copy(); M = A.shape[1]; q = np.zeros(3); r_ = np.zeros((C, 3)); o = np.zeros((C, 3)); u0 = np.zeros((C, K, 3)); un = np.zeros(3); a_ = np.zeros((M, 3)); b_ = np.zeros((M, 3)); p_ = np.zeros(3); d_ = np.zeros(3); oo = np.zeros(3); w4 = np.zeros(4); sl = np.sqrt(1 - clim * clim); pu = np.zeros((C, K, 3)); gr = np.zeros((C, K))
    for rep in range(reps):
        for f0 in range(F):
            f = f0 if (loop or rep == reps - 1) else 0; P[f0] = x; f1 = (f + 1) % F if loop else (min(f + 1, F - 1) if rep == reps - 1 else 0)
            for s in range(sub):
                h = (s + 1) / sub; psh = push[f] * (1 - h) + push[f1] * h
                for i in range(3):
                    for c in range(C): r_[c, i] = X0[f, c, i] * (1 - h) + X0[f1, c, i] * h; o[c, i] = O[f, c, i] * (1 - h) + O[f1, c, i] * h
                    for c in range(C):
                        for k in range(K): u0[c, k, i] = U0[f, c, k, i] * (1 - h) + U0[f1, c, k, i] * h
                    for m in range(M): a_[m, i] = A[f, m, i] * (1 - h) + A[f1, m, i] * h; b_[m, i] = B[f, m, i] * (1 - h) + B[f1, m, i] * h
                for c in range(C):
                    for k in range(K):
                        for i in range(3): tg = Tg[f, c, k, i] * (1 - h) + Tg[f1, c, k, i] * h; w = wind[f, i] * (1 - h) + wind[f1, i] * h; ac = (ks[k] + firm[f] * (1 - h) + firm[f1] * h) * (tg - x[c, k, i]) - (cs[k] + still[f] * (1 - h) + still[f1] * h) * v[c, k, i] + drag[k] * (w - v[c, k, i]) - (g if i == 2 else 0.0) - ((rise[f] * (1 - h) + rise[f1] * h) * v[c, k, 2] if i == 2 and v[c, k, 2] > 0.0 else 0.0); xn[c, k, i] = x[c, k, i] + (v[c, k, i] + ac * dt) * dt
                pu[:] = 0.0; gr[:] = 0.0
                for it in range(its):
                    for c in range(C):
                        for k in range(K):                                                                  # bending: never sharper than the limit, and slowly back to straight
                            pl = 0.0; dl = 0.0; dp = 0.0
                            for i in range(3):
                                up = r_[c, i] if k == 0 else xn[c, k - 1, i]
                                if k > 0: p_[i] = up - (r_[c, i] if k == 1 else xn[c, k - 2, i])
                                d_[i] = xn[c, k, i] - up; dl += d_[i] * d_[i]; pl += p_[i] * p_[i]
                            dl = np.sqrt(dl) + 1e-12; pl = np.sqrt(pl) + 1e-12
                            for i in range(3): d_[i] /= dl
                            if k == 0:
                                for i in range(3): p_[i] = u0[c, 0, i]
                            else:                                                                       # the bend of the rest shape is carried along with the bone above
                                cc = 0.0; ca = 0.0
                                for i in range(3): p_[i] /= pl; cc += p_[i] * u0[c, k - 1, i]
                                un[0] = u0[c, k - 1, 1] * p_[2] - u0[c, k - 1, 2] * p_[1]; un[1] = u0[c, k - 1, 2] * p_[0] - u0[c, k - 1, 0] * p_[2]; un[2] = u0[c, k - 1, 0] * p_[1] - u0[c, k - 1, 1] * p_[0]
                                for i in range(3): ca += un[i] * u0[c, k, i]
                                z = 1.0 / max(1.0 + cc, .05); q[0] = un[1] * u0[c, k, 2] - un[2] * u0[c, k, 1]; q[1] = un[2] * u0[c, k, 0] - un[0] * u0[c, k, 2]; q[2] = un[0] * u0[c, k, 1] - un[1] * u0[c, k, 0]; pl = 0.0
                                for i in range(3): p_[i] = u0[c, k, i] * cc + q[i] + un[i] * ca * z; pl += p_[i] * p_[i]
                                pl = np.sqrt(pl) + 1e-12
                                for i in range(3): p_[i] /= pl
                            z = 0.0
                            for i in range(3): d_[i] += bend[k] * (p_[i] - d_[i]); z += d_[i] * d_[i]
                            z = np.sqrt(z) + 1e-12; dp = 0.0
                            for i in range(3): d_[i] /= z; dp += p_[i] * d_[i]
                            if dp < clim[k]:
                                z = 0.0
                                for i in range(3): q[i] = d_[i] - p_[i] * dp; z += q[i] * q[i]
                                z = np.sqrt(z) + 1e-9
                                for i in range(3): d_[i] = p_[i] * clim[k] + q[i] / z * sl[k]
                            for i in range(3): xn[c, k, i] = (r_[c, i] if k == 0 else xn[c, k - 1, i]) + d_[i] * L[c, k]
                    for e in range(link.shape[0]):                                                          # weave: neighbours and diagonals
                        c, d, k, j = int(link[e, 0]), int(link[e, 1]), int(link[e, 2]), int(link[e, 3]); l = 0.0
                        for i in range(3): q[i] = xn[d, j, i] - xn[c, k, i]; l += q[i] * q[i]
                        l = np.sqrt(l) + 1e-12; lo, hi = link[e, 4], link[e, 5]; t = lo if l < lo else (hi if l > hi else l)
                        if t != l:
                            for i in range(3): z = q[i] * (1 - t / l) * .5; xn[c, k, i] += z; xn[d, j, i] -= z
                    for e in range(smp.shape[0]):                                                           # points of the surface against the limbs
                        c, d, k = int(smp[e, 0]), int(smp[e, 1]), int(smp[e, 2]); a, b = smp[e, 3], smp[e, 4]; w4[0] = (1 - a) * (1 - b); w4[1] = (1 - a) * b; w4[2] = a * (1 - b); w4[3] = a * b; ww = w4[1] ** 2 + w4[3] ** 2 + (w4[0] ** 2 + w4[2] ** 2 if k > 0 else 0.0)
                        for i in range(3): q[i] = w4[1] * xn[c, k, i] + w4[3] * xn[d, k, i] + (w4[0] * xn[c, k - 1, i] + w4[2] * xn[d, k - 1, i] if k > 0 else w4[0] * r_[c, i] + w4[2] * r_[d, i])
                        for m in range(M):
                            ab = 0.0; ap = 0.0; on = 0.0
                            for i in range(3): oo[i] = (OM[f, c, m, i] * (1 - a) + OM[f, d, m, i] * a) * (1 - h) + (OM[f1, c, m, i] * (1 - a) + OM[f1, d, m, i] * a) * h; on += oo[i] * oo[i]      # the side of the limb on which the cloth lies turns with the limb
                            on = np.sqrt(on) + 1e-12
                            for i in range(3): oo[i] /= on
                            for i in range(3): z = b_[m, i] - a_[m, i]; ab += z * z; ap += z * (q[i] - a_[m, i])
                            t = min(1.0, max(0.0, ap / (ab + 1e-12))); r = ra[m] * (1 - t) + rb[m] * t + thk[e]; dd = 0.0; od = 0.0
                            r = min(r, near[e, m])
                            if grip > 0.0 and oo[2] < -.35 and a_[m, 2] + (b_[m, 2] - a_[m, 2]) * t - r < floor[c] + .05: continue       # a limb that lies on the cloth: no room below it, nothing to push
                            for i in range(3): d_[i] = q[i] - (a_[m, i] + (b_[m, i] - a_[m, i]) * t); dd += d_[i] * d_[i]; od += d_[i] * oo[i]
                            if dd < r * r:
                                if md[m] == 0: z = min(psh, -od + np.sqrt(max(od * od - (dd - r * r), 0.0)))
                                else:
                                    z = np.sqrt(dd) + 1e-9; y = min(psh, r - z)
                                    for i in range(3): oo[i] = d_[i] / z
                                    z = y
                                z /= ww
                                for i in range(3):
                                    y = oo[i] * z; xn[c, k, i] += y * w4[1]; xn[d, k, i] += y * w4[3]; pu[c, k, i] += y * w4[1]; pu[d, k, i] += y * w4[3]
                                    if k > 0: xn[c, k - 1, i] += y * w4[0]; xn[d, k - 1, i] += y * w4[2]; pu[c, k - 1, i] += y * w4[0]; pu[d, k - 1, i] += y * w4[2]
                    for c in range(C):
                        for k in range(K):
                            z = 0.0
                            for i in range(3): z += (xn[c, k, i] - r_[c, i]) * o[c, i]
                            y = inner[k] * (ins[f] * (1 - h) + ins[f1] * h)
                            if z < -y:
                                for i in range(3): xn[c, k, i] += o[c, i] * (-y - z)
                            if xn[c, k, 2] < floor[c]: xn[c, k, 2] = floor[c]; gr[c, k] = 1.0
                            y = roof[f, c] * (1 - h) + roof[f1, c] * h
                            if xn[c, k, 2] > y: xn[c, k, 2] = y
                for c in range(C):
                    for k in range(K):
                        l = 0.0
                        for i in range(3): p = r_[c, i] if k == 0 else xn[c, k - 1, i]; q[i] = xn[c, k, i] - p; l += q[i] * q[i]
                        l = np.sqrt(l) + 1e-12
                        for i in range(3): p = r_[c, i] if k == 0 else xn[c, k - 1, i]; xn[c, k, i] = p + q[i] * L[c, k] / l
                        l = 0.0; z = 0.0
                        for i in range(3): q[i] = (xn[c, k, i] - x[c, k, i]) / dt; l += pu[c, k, i] ** 2; z += q[i] * pu[c, k, i]
                        if l > 0.0 and z > 0.0:                                                             # the part of the speed that points out of the limb
                            l = np.sqrt(l); z /= l; y = max(0.0, z - fling) / l
                            for i in range(3): q[i] -= pu[c, k, i] * y
                        if grip > 0.0 and gr[c, k] > 0.0:                                                  # cloth on the ground lies still: no bounce, and it drags
                            q[0] *= 1.0 - grip; q[1] *= 1.0 - grip
                            if q[2] > 0.0: q[2] *= 1.0 - grip
                        for i in range(3): v[c, k, i] = min(30., max(-30., q[i])); x[c, k, i] = xn[c, k, i]


@njit(cache=True, fastmath=True)
def _clear(P, X0, OM, L, A, B, ra, rb, md, smp, near, floor, roof, on_, thk, its=5):
    """smoothing over time draws fast cloth a little into the limbs: frame by frame it is laid upon them again"""
    F, C, K = P.shape[:3]; M = A.shape[1]; q = np.zeros(3); oo = np.zeros(3); d_ = np.zeros(3); w4 = np.zeros(4)
    for f in range(F):
        x = P[f]
        for it in range(its):
            for e in range(smp.shape[0]):
                c, d, k = int(smp[e, 0]), int(smp[e, 1]), int(smp[e, 2]); a, b = smp[e, 3], smp[e, 4]; w4[0] = (1 - a) * (1 - b); w4[1] = (1 - a) * b; w4[2] = a * (1 - b); w4[3] = a * b; ww = w4[1] ** 2 + w4[3] ** 2 + (w4[0] ** 2 + w4[2] ** 2 if k > 0 else 0.0)
                for i in range(3): q[i] = w4[1] * x[c, k, i] + w4[3] * x[d, k, i] + (w4[0] * x[c, k - 1, i] + w4[2] * x[d, k - 1, i] if k > 0 else w4[0] * X0[f, c, i] + w4[2] * X0[f, d, i])
                for m in range(M):
                    ab = 0.0; ap = 0.0; on = 0.0
                    for i in range(3): oo[i] = OM[f, c, m, i] * (1 - a) + OM[f, d, m, i] * a; on += oo[i] * oo[i]
                    on = np.sqrt(on) + 1e-12
                    for i in range(3): oo[i] /= on; z = B[f, m, i] - A[f, m, i]; ab += z * z; ap += z * (q[i] - A[f, m, i])
                    t = min(1.0, max(0.0, ap / (ab + 1e-12))); r = min(ra[m] * (1 - t) + rb[m] * t + thk[e], near[e, m]); dd = 0.0; od = 0.0
                    if md[m] == 0 and oo[2] < -.35 and A[f, m, 2] + (B[f, m, 2] - A[f, m, 2]) * t - r < floor[c] + .05: continue
                    for i in range(3): d_[i] = q[i] - (A[f, m, i] + (B[f, m, i] - A[f, m, i]) * t); dd += d_[i] * d_[i]; od += d_[i] * oo[i]
                    if dd < r * r:
                        if md[m] == 0: z = min(.03, -od + np.sqrt(max(od * od - (dd - r * r), 0.0))) / ww * on_[f]
                        else:
                            dd = np.sqrt(dd) + 1e-9; z = min(.03, r - dd) / ww * on_[f]
                            for i in range(3): oo[i] = d_[i] / dd
                        for i in range(3):
                            y = oo[i] * z; x[c, k, i] += y * w4[1]; x[d, k, i] += y * w4[3]
                            if k > 0: x[c, k - 1, i] += y * w4[0]; x[d, k - 1, i] += y * w4[2]
            for c in range(C):
                for k in range(K):
                    z = 0.0
                    for i in range(3): q[i] = x[c, k, i] - (X0[f, c, i] if k == 0 else x[c, k - 1, i]); z += q[i] * q[i]
                    z = L[c, k] / (np.sqrt(z) + 1e-12)
                    for i in range(3): x[c, k, i] = (X0[f, c, i] if k == 0 else x[c, k - 1, i]) + q[i] * z
                    x[c, k, 2] = min(max(x[c, k, 2], floor[c]), roof[f, c])


def toward(S, I, pose):
    """places of the joints if the chains hung as in `pose` (see fighter.pose_of), carried along by the bone they hang on"""
    sk = S.sk; L, x = pose[:2]; P = np.empty((S.F, len(I), len(I[0]), 3))
    for i, q in enumerate(I):
        p = sk.par[q[0]]; D, X = S.D[:, p], S.X[:, p]
        for j, b in enumerate(q): X = X + mv(D, x[b]); D = D @ L[b]; P[:, i, j] = X + mv(D, sk.tail[b] - sk.P[b])
    return P


def cloth(S, chains, out, k=(14., 8., 5.), c=(3., 2., 1.6), drag=2., g=9.8, loop=False, wind=None, caps=(), sheet=True, floor=.012, inner=(.10, .14, .18), hang=.6, fps=30, soft=.7, reps=None, push=.02, bend=30., limit=38., fat=0., its=4, weave=(.72, 1.06), fling=.5, seam=False, grip=0., still=0., loose=1., firm=0., align=0., roof=9., clear=None, over=None, thick=0., rate=300, ends=None, rise=0.):
    """chains: lists of bones of equal count, neighbours side by side; out: outward direction in the rest pose of the parent. wind in m/s, drag 1/s: how fast the air takes the cloth along.
    ends (pose, pose, n, n0): the cloth starts from the first pose, is set free within n0 frames and settles into the second one in the last n frames by itself, around the body instead of through it.
    rise (1/s): how fast speed upwards dies away, for cloth and hair that have fallen and shall lie; thick: half the thickness of a strand at every node; rate: steps per second of the simulation.
    bend 1/s2: spring that straightens it; limit: sharpest angle between two bones. caps: (bone, start, end, r0, r1[, mode]).
    roof: the highest place of a chain (for the layer that lies under him); align 0..1: every bone turns about its own length until it faces the way the cloth between its neighbours faces, so that a thin lining never comes through the outside"""
    sk = S.sk; F = S.F; C, K = len(chains), len(chains[0]); X0 = np.empty((F, C, 3)); Tg = np.empty((F, C, K, 3)); O = np.empty((F, C, 3)); U0 = np.empty((F, C, K, 3)); L = np.empty((C, K)); hang = np.broadcast_to(np.asarray(hang, float), (F,))[:, None]; I = [[S.i(b) for b in q] for q in chains]; fit = lambda v, n=K: np.broadcast_to(np.array([np.atleast_1d(v)[min(j, len(np.atleast_1d(v)) - 1)] for j in range(n)], float), (n,)).copy()
    for i, q in enumerate(I):
        A_, x = S.frame(q[0]); X0[:, i] = x; O[:, i] = nrm(mv(A_, out[i])); p = x.copy(); dn = np.zeros((F, 3)); dn[:, 2] = -1
        for j, b in enumerate(q):
            u = sk.tail[b] - sk.P[b]; L[i, j] = np.linalg.norm(u); w = mv(A_, u); U0[:, i, j] = nrm(w); tilt = nrm(u * (1, 1, 0) + 1e-9) * np.linalg.norm(nrm(u)[:2]); fl = mv(A_, tilt) * (1, 1, 0) + dn * abs(nrm(u)[2]); w = nrm(nrm(w) * (1 - hang) + nrm(fl) * hang) * L[i, j]; p = p + w; Tg[:, i, j] = p
    if ends is not None:
        u = np.arange(F); firm = np.broadcast_to(np.asarray(firm, float), (F,)).copy(); still = np.broadcast_to(np.asarray(still, float), (F,)).copy()
        for q, w in ((ends[0], 1 - smooth(0, ends[3], u)), (ends[1], smooth(F - 1 - ends[2], F - 3, u))):
            if q is not None: Tg = Tg + (toward(S, I, q) - Tg) * w[:, None, None, None]; firm += 900. * w * w; still += 45. * w
    capA = np.empty((F, len(caps), 3)); capB = np.empty((F, len(caps), 3)); ra = np.array([q[3] for q in caps], float) + fat; rb = np.array([q[4] for q in caps], float) + fat; md = np.array([q[5] if len(q) > 5 else 0 for q in caps], np.int64)
    for m, (b, a0, b0) in enumerate([q[:3] for q in caps]): b = S.i(b); capA[:, m] = S.X[:, b] + mv(S.D[:, b], np.asarray(a0, float) - sk.P[b]); capB[:, m] = S.X[:, b] + mv(S.D[:, b], np.asarray(b0, float) - sk.P[b])
    OM = np.empty((F, C, max(1, len(caps)), 3)); OM[:] = O[:, :, None]
    for m, q in enumerate(caps):
        for i in range(C): OM[:, i, m] = mv(S.D[:, S.i(q[0])], out[i])
    E, Q = [], []; R0 = lambda i, j: sk.tail[I[i][j]]
    if sheet:
        for a in range(C - 1):
            for j in range(K):
                d = np.linalg.norm(R0(a, j) - R0(a + 1, j)); E.append((a, a + 1, j, j, d * weave[0], d * weave[1]))
                if j + 1 < K:
                    for p, r in ((a, a + 1), (a + 1, a)): d = np.linalg.norm(R0(p, j) - R0(r, j + 1)); E.append((p, r, j, j + 1, d * weave[0], d * (weave[1] + .04)))
                for b in ((.25, .5, 1.) if j == 0 else (.5, 1.)): Q += [(a, a + 1, j, s, b) for s in (0., .25, .5, .75)]
        Q += [(C - 1, C - 1, j, 0., b) for j in range(K) for b in (.5, 1.)]
    else: Q = [(a, a, j, 0., b) for a in range(C) for j in range(K) for b in (.5, 1.)]
    near = np.full((len(Q), max(1, len(caps))), 9.); RP_ = lambda i, k: sk.P[I[i][0]] if k < 0 else sk.tail[I[i][k]]                 # in the rest pose the cloth lies well: nowhere must it keep a greater distance than there
    for e, (c_, d_, j, a_, b_) in enumerate(Q):
        x_ = (1 - a_) * ((1 - b_) * RP_(c_, j - 1) + b_ * RP_(c_, j)) + a_ * ((1 - b_) * RP_(d_, j - 1) + b_ * RP_(d_, j))
        for m, q in enumerate(caps):
            if md[m] == 0: p0, p1 = np.asarray(q[1], float), np.asarray(q[2], float); e_ = p1 - p0; near[e, m] = np.linalg.norm(x_ - p0 - np.clip((x_ - p0) @ e_ / (e_ @ e_), 0, 1) * e_) - .002
    W = np.zeros((F, 3)) if wind is None else np.broadcast_to(np.asarray(wind, float), (F, 3)).copy(); P = np.empty((F, C, K, 3)); sub = max(1, round(rate / fps)); dt = 1 / fps / sub; reps = reps or (max(4, int(np.ceil(6 * fps / F))) if loop else max(2, int(np.ceil(2.5 * fps / F)) + 1))
    ro_ = np.broadcast_to(np.asarray(roof, float), (F, C)).copy(); fl_ = np.broadcast_to(np.asarray(floor, float), (C,)).copy(); ps_ = np.broadcast_to(np.asarray(push, float), (F,)).copy(); st = np.broadcast_to(np.asarray(still, float), (F,)).copy(); lo_ = np.broadcast_to(np.asarray(loose, float), (F,)).copy(); fi = np.broadcast_to(np.asarray(firm, float), (F,)).copy()
    ri = np.broadcast_to(np.asarray(rise, float), (F,)).copy(); th_ = fit(thick); thk = np.array([(1 - q[4]) * th_[max(int(q[2]) - 1, 0)] + q[4] * th_[int(q[2])] for q in Q], float)                 # half the thickness of the strand itself
    if seam and loop:                                                                               # two rounds one after the other: the second leads over into the first, so the loop closes even where the cloth never repeats itself exactly
        dbl = lambda a: np.concatenate([a, a]); X0_, U0_, Tg_, O_, OM_, W_, cA, cB = map(dbl, (X0, U0, Tg, O, OM, W, capA, capB)); P2 = np.empty((2 * F, C, K, 3)); _cloth(X0_, U0_, Tg_, O_, OM_, L, fit(k), fit(c), float(g), W_, fit(drag), cA, cB, ra, rb, md, dbl(ps_), np.array(E, float).reshape(-1, 6), np.array(Q, float), near, fl_, fit(inner), 1 - np.exp(-fit(bend) * dt * dt / its), np.cos(np.radians(fit(limit))), sub, max(2, (reps + 1) // 2), True, dt, its, float(fling), float(grip), np.concatenate([st, st]), np.concatenate([lo_, lo_]), np.concatenate([fi, fi]), dbl(ro_), thk, dbl(ri), P2); w = 1 - smooth(0, .7, np.arange(F) / F); P[:] = P2[F:] * w[:, None, None, None] + P2[:F] * (1 - w)[:, None, None, None]
    else: _cloth(X0, U0, Tg, O, OM, L, fit(k), fit(c), float(g), W, fit(drag), capA, capB, ra, rb, md, ps_, np.array(E, float).reshape(-1, 6), np.array(Q, float), near, fl_, fit(inner), 1 - np.exp(-fit(bend) * dt * dt / its), np.cos(np.radians(fit(limit))), sub, reps, loop, dt, its, float(fling), float(grip), st, lo_, fi, ro_, thk, ri, P)
    if soft: P = blur(P - X0[:, :, None], soft * fps / 30, loop) + X0[:, :, None]
    if clear is not None:                                                                         # (greatest correction in m, smoothing in frames)
        P0 = P.copy(); _clear(P, X0, OM, L, capA, capB, ra, rb, md, np.array(Q, float), near, fl_, ro_, np.ones(F), thk); dl = P - P0; m = np.linalg.norm(dl, axis=-1, keepdims=True); dl = dl * np.minimum(1, clear[0] / (m + 1e-9)); P = P0 + (blur(dl, clear[1], loop) if clear[1] else dl); q = X0.copy()           # only small and gentle corrections
        for j in range(K): u = P[:, :, j] - (X0 if j == 0 else o_); o_ = P[:, :, j].copy(); q = q + u * (L[:, j] / np.linalg.norm(u, axis=-1))[..., None]; P[:, :, j] = q
    def pose(P):
        for i, q in enumerate(I):
            for j, b in enumerate(q): A_, x = S.frame(b); u = sk.tail[b] - sk.P[b]; S.D[:, b] = between(mv(A_, u), P[:, i, j] - x) @ A_; S.X[:, b] = x; S.done[b] = True
        if align and C > 1: _face(S, I, X0, P, align, loop)
    pose(P)
    if over: from cover import cover; P = cover(S, I, P, pose, loop, **(dict(who=over) if isinstance(over, str) else over))                 # the mesh itself against the true shape of the legs
    return P


def _face(S, I, X0, P, share, loop):
    sk = S.sk; F, C, K = P.shape[:3]; A = np.concatenate([X0[:, :, None], P], 2); p0 = np.array([sk.P[q[0]] for q in I]); r0 = np.array([[sk.tail[b] for b in q] for q in I]); A0 = np.concatenate([p0[:, None], r0], 1); mid, mid0 = (A[:, :, 1:] + A[:, :, :-1]) / 2, (A0[:, 1:] + A0[:, :-1]) / 2; ph = np.zeros((F, C, K))
    for i in range(C):
        a, b = max(i - 1, 0), min(i + 1, C - 1); e, e0 = mid[:, b] - mid[:, a], mid0[b] - mid0[a]
        for j in range(K):
            d, d0 = nrm(A[:, i, j + 1] - A[:, i, j]), nrm(A0[i, j + 1] - A0[i, j]); n, n0 = np.cross(e[:, j], d), nrm(np.cross(e0[j], d0)); q = np.linalg.norm(n, axis=1) / (np.linalg.norm(e[:, j], axis=1) + 1e-9); n = nrm(n + 1e-9); m = mv(S.D[:, I[i][j]], n0)
            w = np.arctan2((np.cross(m, n) * d).sum(1), (m * n).sum(1)); ph[:, i, j] = w * smooth(.15, .45, q) * smooth(np.pi, .55 * np.pi, abs(w)) * smooth(.25, .75, np.linalg.norm(e[:, j], axis=1) / np.linalg.norm(e0[j]))       # where the cloth is folded flat the direction means nothing
    ph[..., 1:] = ph[..., 1:] * .8 + ph[..., :-1] * .2; ph = blur(ph, 1.2 * max(1., S.fps / 30) if hasattr(S, 'fps') else 2.2, loop) * share
    for i in range(C):
        for j in range(K): b = I[i][j]; d = nrm(A[:, i, j + 1] - A[:, i, j]); S.D[:, b] = rexp(d * ph[:, i, j, None]) @ S.D[:, b]
