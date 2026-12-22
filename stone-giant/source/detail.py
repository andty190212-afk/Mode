"""Surface sculpting on the dense mesh: folds, creases, cracks, pits, chips + shading masks."""
import numpy as np
from numba import njit, prange


# ------------------------------------------------------------------ noise
@njit(fastmath=True, cache=True)
def h3(i, j, k):
    n = (i * 73856093) ^ (j * 19349663) ^ (k * 83492791)
    n &= 0x7fffffff
    n = (n ^ (n >> 13)) * 1274126177 & 0x7fffffff
    return n ^ (n >> 16)


@njit(fastmath=True, cache=True)
def gdot(h, x, y, z):
    h &= 15
    u = x if h < 8 else y
    v = y if h < 4 else (x if h == 12 or h == 14 else z)
    return (u if (h & 1) == 0 else -u) + (v if (h & 2) == 0 else -v)


@njit(fastmath=True, cache=True)
def pn(x, y, z):
    i = int(np.floor(x)); j = int(np.floor(y)); k = int(np.floor(z))
    x -= i; y -= j; z -= k
    u = x * x * x * (x * (x * 6 - 15) + 10); v = y * y * y * (y * (y * 6 - 15) + 10); w = z * z * z * (z * (z * 6 - 15) + 10)
    r = 0.0
    for a in range(2):
        for b in range(2):
            for c in range(2):
                f = (u if a else 1 - u) * (v if b else 1 - v) * (w if c else 1 - w)
                r += f * gdot(h3(i + a, j + b, k + c), x - a, y - b, z - c)
    return r


@njit(fastmath=True, cache=True)
def fbm(x, y, z, o):
    s = 0.0; a = 0.5; f = 1.0
    for _ in range(o):
        s += a * pn(x * f, y * f, z * f); f *= 2.03; a *= 0.5
    return s


@njit(fastmath=True, cache=True)
def worley(x, y, z):
    i0 = int(np.floor(x)); j0 = int(np.floor(y)); k0 = int(np.floor(z))
    f1 = 9.0; f2 = 9.0; hid = 0
    for i in range(i0 - 1, i0 + 2):
        for j in range(j0 - 1, j0 + 2):
            for k in range(k0 - 1, k0 + 2):
                h = h3(i, j, k)
                px = i + (h & 1023) / 1023.0; py = j + ((h >> 10) & 1023) / 1023.0; pz = k + ((h >> 20) & 1023) / 1023.0
                d = (px - x) ** 2 + (py - y) ** 2 + (pz - z) ** 2
                if d < f1:
                    f2 = f1; f1 = d; hid = h
                elif d < f2:
                    f2 = d
    return np.sqrt(f1), np.sqrt(f2), hid


@njit(fastmath=True, cache=True)
def sstep(a, b, x):
    t = (x - a) / (b - a)
    t = 0.0 if t < 0 else (1.0 if t > 1 else t)
    return t * t * (3 - 2 * t)


@njit(parallel=True, fastmath=True, cache=True)
def stone(V, curv, mask, und, mid, fine, crack, crackw, cscale, ccover, pit, chip):
    """returns displacement along the normal and the crack mask"""
    n = V.shape[0]
    out = np.zeros(n); ck = np.zeros(n)
    for q in prange(n):
        x, y, z = V[q, 0], V[q, 1], V[q, 2]; m = mask[q]
        d = und * fbm(x * 1.9 + 3.1, y * 1.9, z * 1.9, 2) * 2
        a = fbm(x * 8.5, y * 8.5 + 7.7, z * 8.5, 3)
        d += mid * (a * 2) + fine * 2 * fbm(x * 31, y * 31, z * 31 + 5.5, 2)
        if crack > 0:
            wx = .16 * fbm(x * 3.1, y * 3.1, z * 3.1, 3); wy = .16 * fbm(x * 3.1 + 9, y * 3.1, z * 3.1, 3); wz = .16 * fbm(x * 3.1, y * 3.1 + 9, z * 3.1, 3)
            jx = .012 * pn(x * 21, y * 21, z * 21)
            for lv in range(2):
                sc = cscale * (1.0 if lv == 0 else 2.3)
                f1, f2, hid = worley((x + wx + jx) * sc + 17 * lv, (y + wy + jx) * sc, (z + wz) * sc)
                cov = sstep(ccover - .06, ccover + .10, fbm(x * 1.15 + 5 * lv, y * 1.15, z * 1.15 + 2, 2) * 1.8 + .5) if lv == 0 else sstep(ccover + .02, ccover + .16, fbm(x * 1.7 + 15, y * 1.7, z * 1.7, 2) * 1.8 + .5)
                e = (f2 - f1) / sc * .72
                w = crackw * (.55 + .9 * abs(fbm(x * 4, y * 4, z * 4 + 3, 2)) * 2) * (1.0 if lv == 0 else .62)
                if e < 4 * w:
                    g = np.exp(-(e / w) ** 2)
                    c = g * cov * m * (1.0 if lv == 0 else .55)
                    d -= crack * c
                    d += crack * .22 * np.exp(-((e - 2.0 * w) / w) ** 2) * cov * m
                    if c > ck[q]: ck[q] = c
        if pit > 0:
            for lv in range(2):
                sc = 7.5 if lv == 0 else 17.0
                f1, f2, hid = worley(x * sc + 31, y * sc, z * sc)
                rr = ((hid >> 5) & 255) / 255.0
                if rr < .16:
                    R = .20 + .9 * rr
                    if f1 < R:
                        t = 1 - (f1 / R) ** 2
                        d -= pit * t * (1.0 if lv == 0 else .5) * (.6 + a)
        if chip > 0:
            c = curv[q]
            if c > 0:
                t = sstep(.10, .55, fbm(x * 5.5 + 2, y * 5.5, z * 5.5, 3) * 2 + .25)
                d -= chip * min(c, 1.0) * t
        out[q] = d
    return out, ck


# ------------------------------------------------------------------ mesh utilities
@njit(cache=True)
def edges_csr(F, nv):
    """vertex neighbours over quad edges"""
    cnt = np.zeros(nv + 1, np.int64)
    for f in range(F.shape[0]):
        for c in range(4):
            cnt[F[f, c] + 1] += 1
    for i in range(nv): cnt[i + 1] += cnt[i]
    nb = np.empty(cnt[-1], np.int32); p = cnt[:-1].copy()
    for f in range(F.shape[0]):
        for c in range(4):
            a = F[f, c]; nb[p[a]] = F[f, (c + 1) % 4]; p[a] += 1
    return cnt, nb


@njit(parallel=True, fastmath=True, cache=True)
def smooth(X, st, nb, it, lam):
    A = X.copy(); B = np.empty_like(A)
    D = A.shape[1]
    for _ in range(it):
        for i in prange(A.shape[0]):
            s, e = st[i], st[i + 1]
            for d in range(D):
                t = 0.0
                for j in range(s, e): t += A[nb[j], d]
                B[i, d] = A[i, d] + lam * (t / max(e - s, 1) - A[i, d])
        A, B = B, A
    return A


@njit(cache=True, fastmath=True)
def vnormals(V, F):
    N = np.zeros_like(V)
    for f in range(F.shape[0]):
        a, b, c, d = F[f]
        ux, uy, uz = V[c, 0] - V[a, 0], V[c, 1] - V[a, 1], V[c, 2] - V[a, 2]
        vx, vy, vz = V[d, 0] - V[b, 0], V[d, 1] - V[b, 1], V[d, 2] - V[b, 2]
        nx, ny, nz = uy * vz - uz * vy, uz * vx - ux * vz, ux * vy - uy * vx
        for k in (a, b, c, d):
            N[k, 0] += nx; N[k, 1] += ny; N[k, 2] += nz
    for i in range(N.shape[0]):
        l = np.sqrt(N[i, 0] ** 2 + N[i, 1] ** 2 + N[i, 2] ** 2) + 1e-20
        N[i] /= l
    return N


def curvature(V, N, st, nb, it):
    """signed: >0 convex. normalised by the smoothing radius"""
    S = smooth(V, st, nb, it, .6)
    return -((S - V) * N).sum(1)


@njit(parallel=True, fastmath=True, cache=True)
def crease_weight(V, N, st, nb, lo, hi):
    """1 on sharp convex ridges, 0 on smooth skin and inside grooves"""
    n = V.shape[0]; w = np.zeros(n)
    for i in prange(n):
        m = 1.0; cx = 0.0
        for j in range(st[i], st[i + 1]):
            q = nb[j]; d = 0.0
            for c in range(3):
                d += N[i, c] * N[q, c]; cx += (V[q, c] - V[i, c]) * N[i, c]
            if d < m: m = d
        if cx < 0: w[i] = sstep(lo, hi, 1.0 - m)
    return w


@njit(parallel=True, fastmath=True, cache=True)
def _grow(w, st, nb):
    o = w.copy()
    for i in prange(w.shape[0]):
        for j in range(st[i], st[i + 1]):
            if w[nb[j]] > o[i]: o[i] = w[nb[j]]
    return o


@njit(parallel=True, fastmath=True, cache=True)
def _relax(X, w, st, nb, lam):
    B = np.empty_like(X)
    for i in prange(X.shape[0]):
        s, e = st[i], st[i + 1]; k = lam * w[i]
        if k == 0.0 or e <= s:
            for d in range(3): B[i, d] = X[i, d]
            continue
        for d in range(3):
            t = 0.0
            for j in range(s, e): t += X[nb[j], d]
            B[i, d] = X[i, d] + k * (t / (e - s) - X[i, d])
    return B


def polish_creases(V, F, N, st, nb, it=9, lo=.10, hi=.34, grow=2, keep=None):
    """remove the voxel saw-tooth from blade edges: Taubin smoothing that acts on sharp convex ridges only"""
    V = V.astype(np.float64); w = crease_weight(V, N, st, nb, lo, hi)
    for _ in range(grow): w = _grow(w, st, nb)
    w = smooth(w[:, None], st, nb, 2, .6)[:, 0]
    if keep is not None: w = w * (1 - keep)
    X = V
    for _ in range(it): X = _relax(X, w, st, nb, .52); X = _relax(X, w, st, nb, -.545)
    M = vnormals(X, F); M *= np.sign((M * N).sum(1).mean())
    N2 = N * (1 - w)[:, None] + M * w[:, None]; N2 /= np.linalg.norm(N2, axis=1)[:, None] + 1e-20
    return X, N2, w


# ------------------------------------------------------------------ strokes in a 2D parameter space
@njit(parallel=True, fastmath=True, cache=True)
def stroke_field(uv, mask, ptr, P, bb, ridge):
    """P: u v width amp per point. negative = groove"""
    n = uv.shape[0]; out = np.zeros(n)
    for q in prange(n):
        m = mask[q]
        if m <= 0: continue
        u, v = uv[q, 0], uv[q, 1]; s = 0.0
        for k in range(ptr.shape[0] - 1):
            if u < bb[k, 0] or u > bb[k, 1] or v < bb[k, 2] or v > bb[k, 3]: continue
            best = 1e9; bw = 1.0; ba = 0.0
            for i in range(ptr[k], ptr[k + 1] - 1):
                ax, ay = P[i, 0], P[i, 1]; dx = P[i + 1, 0] - ax; dy = P[i + 1, 1] - ay
                t = ((u - ax) * dx + (v - ay) * dy) / (dx * dx + dy * dy + 1e-14)
                t = 0.0 if t < 0 else (1.0 if t > 1 else t)
                d = np.sqrt((u - ax - t * dx) ** 2 + (v - ay - t * dy) ** 2)
                if d < best:
                    best = d; bw = P[i, 2] + t * (P[i + 1, 2] - P[i, 2]); ba = P[i, 3] + t * (P[i + 1, 3] - P[i, 3])
            x = best / bw
            if x < 4.5:
                s += ba * (np.exp(-x * x) - ridge * np.exp(-((x - 1.95) / .95) ** 2))
        out[q] = s * m
    return out


class Strokes:
    def __init__(self):
        self.S = []

    def add(self, pts, w, a, n=16, taper=True, jitter=0.0, rng=None):
        """polyline control points -> smooth tapered stroke"""
        from sdf import catmull
        C = catmull(np.asarray(pts, float), n)
        s = np.linspace(0, 1, n)
        t = np.clip(np.sin(np.pi * np.clip(s, .02, .98)), 0, 1) ** .55 if taper else np.ones(n)
        if jitter and rng is not None:
            C = C + np.cumsum(rng.normal(0, jitter, C.shape), 0) * .35
        self.S.append(np.column_stack([C, w * (.55 + .45 * t), a * t]))

    def apply(self, uv, mask, ridge=.36):
        if not self.S: return np.zeros(len(uv))
        ptr = np.concatenate([[0], np.cumsum([len(s) for s in self.S])]).astype(np.int64)
        P = np.concatenate(self.S)
        bb = np.array([(s[:, 0].min() - 4.5 * s[:, 2].max(), s[:, 0].max() + 4.5 * s[:, 2].max(), s[:, 1].min() - 4.5 * s[:, 2].max(), s[:, 1].max() + 4.5 * s[:, 2].max()) for s in self.S])
        return stroke_field(np.ascontiguousarray(uv), mask, ptr, P, bb, ridge)


@njit(parallel=True, fastmath=True, cache=True)
def tube_param(V, C, Nn, B, arc):
    """nearest axis point: arc length, angle (0 = B), distance"""
    n = V.shape[0]; out = np.empty((n, 3))
    for q in prange(n):
        best = 1e18; bi = 0; bt = 0.0
        for i in range(C.shape[0] - 1):
            dx, dy, dz = C[i + 1, 0] - C[i, 0], C[i + 1, 1] - C[i, 1], C[i + 1, 2] - C[i, 2]
            px, py, pz = V[q, 0] - C[i, 0], V[q, 1] - C[i, 1], V[q, 2] - C[i, 2]
            t = (px * dx + py * dy + pz * dz) / (dx * dx + dy * dy + dz * dz)
            t = 0.0 if t < 0 else (1.0 if t > 1 else t)
            d = (px - t * dx) ** 2 + (py - t * dy) ** 2 + (pz - t * dz) ** 2
            if d < best: best = d; bi = i; bt = t
        i = bi; t = bt
        a = 0.0; b = 0.0
        for k in range(3):
            c = V[q, k] - (C[i, k] + t * (C[i + 1, k] - C[i, k]))
            a += c * (Nn[i, k] + t * (Nn[i + 1, k] - Nn[i, k])); b += c * (B[i, k] + t * (B[i + 1, k] - B[i, k]))
        out[q, 0] = arc[i] + t * (arc[i + 1] - arc[i]); out[q, 1] = np.arctan2(a, b); out[q, 2] = np.sqrt(best)
    return out


def tube_frames(C, up):
    from sdf import tangents
    T = tangents(C); up = np.asarray(up, float)
    U = np.repeat(up[None], len(C), 0) if up.ndim == 1 else up
    B = U - (U * T).sum(1)[:, None] * T; B /= np.linalg.norm(B, axis=1)[:, None] + 1e-12
    N = np.cross(T, B)
    arc = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(C, axis=0), axis=1))])
    return N, B, arc


@njit(parallel=True, fastmath=True, cache=True)
def _paint_noise(V, s):
    n = V.shape[0]; a = np.empty(n); b = np.empty(n); c = np.empty(n)
    for i in prange(n):
        x, y, z = V[i, 0] + s, V[i, 1], V[i, 2]
        w = .5 * fbm(x * 1.3, y * 1.3, z * 1.3, 2)
        a[i] = fbm(x * 1.7 + w, y * 1.7 + w, z * 1.7, 4) * 2
        b[i] = fbm(x * 11, y * 11, z * 11, 3) * 2
        c[i] = fbm(x * 2.6 + 11 + w * 2, y * 2.6, z * 1.1, 4) * 2
    return a, b, c


def paint_noise(V, s):
    return _paint_noise(np.ascontiguousarray(V), s)
