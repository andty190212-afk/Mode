"""texture painting: every texel knows its place on the sculpt. snapping to the sculpt, occlusion, noise, normal maps"""
import numpy as np, math, os, time
from numba import njit, prange
from sdf import cull, ev_culled, newton, ev_prim, combine
import rast


# ---------------------------------------------------------------- noise
@njit(fastmath=True, cache=True)
def _h(i, j, k):
    n = (i * 374761393 + j * 668265263 + k * 1274126177) & 0xffffffff; n = ((n ^ (n >> 13)) * 1103515245) & 0xffffffff; n = ((n ^ (n >> 16)) * 2654435769) & 0xffffffff; return n ^ (n >> 15)


@njit(fastmath=True, cache=True)
def _g(h, x, y, z):
    h &= 15; u = x if h < 8 else y; v = y if h < 4 else (x if h == 12 or h == 14 else z); return (u if h & 1 == 0 else -u) + (v if h & 2 == 0 else -v)


@njit(fastmath=True, cache=True)
def _pn(x, y, z):
    i = int(math.floor(x)); j = int(math.floor(y)); k = int(math.floor(z)); x -= i; y -= j; z -= k
    u = x * x * x * (x * (x * 6 - 15) + 10); v = y * y * y * (y * (y * 6 - 15) + 10); w = z * z * z * (z * (z * 6 - 15) + 10); r = 0.0
    for a in range(2):
        for b in range(2):
            for c in range(2): r += _g(_h(i + a, j + b, k + c), x - a, y - b, z - c) * (u if a else 1 - u) * (v if b else 1 - v) * (w if c else 1 - w)
    return r


@njit(parallel=True, fastmath=True, cache=True)
def _fbm(X, s, o, seed, mode):
    out = np.empty(X.shape[0], np.float32)
    for q in prange(X.shape[0]):
        a = 1.0; r = 0.0; t = 0.0; x = X[q, 0] * s[0] + seed * 17.13; y = X[q, 1] * s[1] - seed * 9.71; z = X[q, 2] * s[2] + seed * 3.37
        for i in range(o):
            n = _pn(x, y, z)
            if mode == 1: n = 1 - 2 * abs(n)
            elif mode == 2: n = abs(n)
            r += a * n; t += a; a *= .5; x = x * 2.03 + 5.1; y = y * 2.03 + 1.7; z = z * 2.03 - 3.3
        out[q] = r / t
    return out


@njit(parallel=True, fastmath=True, cache=True)
def _cells(X, s, seed, jit):
    out = np.empty((X.shape[0], 3), np.float32)
    for q in prange(X.shape[0]):
        x = X[q, 0] * s[0]; y = X[q, 1] * s[1]; z = X[q, 2] * s[2]; i = int(math.floor(x)); j = int(math.floor(y)); k = int(math.floor(z)); a = 9.0; b = 9.0; id_ = 0
        for l in range(-1, 2):
            for m in range(-1, 2):
                for n in range(-1, 2):
                    h = _h(i + l + seed * 7, j + m, k + n); px = i + l + .5 + jit * ((h & 255) / 255 - .5); py = j + m + .5 + jit * (((h >> 8) & 255) / 255 - .5); pz = k + n + .5 + jit * (((h >> 16) & 255) / 255 - .5)
                    d = (px - x) ** 2 + (py - y) ** 2 + (pz - z) ** 2
                    if d < a: b = a; a = d; id_ = h
                    elif d < b: b = d
        out[q, 0] = math.sqrt(a); out[q, 1] = math.sqrt(b); out[q, 2] = (id_ >> 7 & 1023) / 1023
    return out


_s = lambda f: np.broadcast_to(np.asarray(f, float), (3,)).copy()
fbm = lambda X, f=1., o=4, seed=0: _fbm(X, _s(f), o, seed, 0)            # about -0.5..0.5
ridge = lambda X, f=1., o=3, seed=0: _fbm(X, _s(f), o, seed, 1)          # ~0..1, sharp crests
bill = lambda X, f=1., o=3, seed=0: _fbm(X, _s(f), o, seed, 2)
cells = lambda X, f=1., seed=0, jit=.9: _cells(X, _s(f), seed, jit)
ss = lambda a, b, x: (lambda t: t * t * (3 - 2 * t))(np.clip((np.asarray(x) - a) / (b - a), 0, 1))
rgb = lambda *c: np.array(c, np.float32)
hexc = lambda h: np.array([int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)], np.float32)


def mix(a, b, t):
    t = np.asarray(t, np.float32); return a * (1 - t[..., None]) + b * t[..., None]


# ---------------------------------------------------------------- sculpt lookups
@njit(parallel=True, fastmath=True, cache=True)
def _snap(X, st, order, cen, R, band, e, m, iters, P, N):
    nG = P.gs.shape[0]; nP = P.pt.shape[0]
    for a in prange(cen.shape[0]):
        gl = np.empty(nG, np.int64); pl = np.empty(nP, np.int64); ps = np.empty(nG + 1, np.int64); qa = np.empty(nP, np.int64); qb = np.empty(nP, np.int64)
        ng = cull(cen[a, 0], cen[a, 1], cen[a, 2], R, band, P, gl, pl, ps, qa, qb)
        for o in range(st[a], st[a + 1]):
            q = order[o]; x, y, z, nx, ny, nz = newton(X[q, 0], X[q, 1], X[q, 2], e, m, iters, P, gl, pl, ps, ng, qa, qb); X[q, 0] = x; X[q, 1] = y; X[q, 2] = z; N[q, 0] = nx; N[q, 1] = ny; N[q, 2] = nz


@njit(parallel=True, fastmath=True, cache=True)
def _dist(X, st, order, cen, R, band, P, D):
    nG = P.gs.shape[0]; nP = P.pt.shape[0]
    for a in prange(cen.shape[0]):
        gl = np.empty(nG, np.int64); pl = np.empty(nP, np.int64); ps = np.empty(nG + 1, np.int64); qa = np.empty(nP, np.int64); qb = np.empty(nP, np.int64)
        ng = cull(cen[a, 0], cen[a, 1], cen[a, 2], R, band, P, gl, pl, ps, qa, qb)
        for o in range(st[a], st[a + 1]): q = order[o]; D[q] = ev_culled(X[q, 0], X[q, 1], X[q, 2], P, gl, pl, ps, ng, qa, qb) if ng else band


@njit(parallel=True, fastmath=True, cache=True)
def _which(X, st, order, cen, R, band, P, skip, out):
    """group whose own surface is nearest to every point"""
    nG = P.gs.shape[0]; nP = P.pt.shape[0]
    for a in prange(cen.shape[0]):
        gl = np.empty(nG, np.int64); pl = np.empty(nP, np.int64); ps = np.empty(nG + 1, np.int64); qa = np.empty(nP, np.int64); qb = np.empty(nP, np.int64); ng = cull(cen[a, 0], cen[a, 1], cen[a, 2], R, band, P, gl, pl, ps, qa, qb)
        for o in range(st[a], st[a + 1]):
            q = order[o]; best = 1e9; w = 0
            for g in range(ng):
                if skip[gl[g]]: continue
                gd = 1e3
                for j in range(ps[g], ps[g + 1]): i = pl[j]; d = ev_prim(i, X[q, 0], X[q, 1], X[q, 2], P, qa[j], qb[j]); gd = combine(gd, d, P.pop[i], P.pk[i], P.pg[i], P.pw[i])
                if abs(gd) < best: best = abs(gd); w = gl[g]
            out[q] = w


def _cell(X, b):
    """cell size that puts a couple of hundred points into a cell"""
    if len(X) < 4000: return b
    q = X[::max(1, len(X) // 200000)]; k = np.unique(np.floor((q - q.min(0)) / b).astype(np.int64), axis=0); return float(np.clip(b * np.sqrt(200 * len(k) / len(X)), .012, b))


def groups_at(P, X, skip=(), b=.10, band=.05):
    X = np.ascontiguousarray(X, np.float64); b = _cell(X, b); st, o, c = _bins(X, b); out = np.zeros(len(X), np.int64); sk = np.zeros(len(P.gs), np.bool_); sk[list(skip)] = True; _which(X, st, o, c, .8661 * b, band, P, sk, out); return out


def _bins(X, b):
    k = np.floor((X - X.min(0)) / b).astype(np.int64); d = k.max(0) + 1; key = (k[:, 0] * d[1] + k[:, 1]) * d[2] + k[:, 2]; order = np.argsort(key, kind='stable'); u, st = np.unique(key[order], return_index=True)
    cen = (np.stack([u // (d[1] * d[2]), u // d[2] % d[1], u % d[2]], 1) + .5) * b + X.min(0); return np.append(st, len(X)).astype(np.int64), order.astype(np.int64), cen


def snap(P, X, e=.002, m=.02, iters=2, b=.10, band=.05):
    """move points onto the sculpt; returns points, true normals"""
    X = np.ascontiguousarray(X, np.float64).copy(); N = np.empty_like(X); b = _cell(X, b); st, o, c = _bins(X, b); _snap(X, st, o, c, .8661 * b + m * iters + 2 * e, band, e, m, iters, P, N); return X, N


def dist(P, X, b=.10, band=.10):
    X = np.ascontiguousarray(X, np.float64); D = np.empty(len(X)); b = _cell(X, b); st, o, c = _bins(X, b); _dist(X, st, o, c, .8661 * b, band, P, D); return np.minimum(D, band)


class Coarse:
    """values computed on every k-th texel, spread to all texels bilinearly"""
    def __init__(self, ij, n, k): self.ij, self.k, self.m = ij, k, n // k + 1; self.g = ij // k; self.first = np.unique(self.g[:, 0] * self.m + self.g[:, 1], return_index=True)[1]

    def up(self, v, it=3):
        g, f, ij, k, m = self.g, self.first, self.ij, self.k, self.m; Z = np.zeros((m, m, 1)); M = np.zeros((m, m), np.uint8); Z[g[f, 0], g[f, 1], 0] = v; M[g[f, 0], g[f, 1]] = 1; Z, M = _dilate(Z, M, it); y = (ij[:, 0] + .5) / k - .5; x = (ij[:, 1] + .5) / k - .5; y0 = np.clip(np.floor(y).astype(int), 0, m - 2); x0 = np.clip(np.floor(x).astype(int), 0, m - 2); fy = np.clip(y - y0, 0, 1); fx = np.clip(x - x0, 0, 1); Z = Z[..., 0]
        return (Z[y0, x0] * (1 - fx) + Z[y0, x0 + 1] * fx) * (1 - fy) + (Z[y0 + 1, x0] * (1 - fx) + Z[y0 + 1, x0 + 1] * fx) * fy


HALF = [None]                                                                                    # coarse grid of the part being painted (large textures only)


def _coarse(f):
    def g(P, X, N, *a, **kw):
        h = HALF[0]
        if h is None or len(X) != len(h.ij): return f(P, X, N, *a, **kw)
        return h.up(f(P, X[h.first], N[h.first], *a, **kw))
    return g


@_coarse
def crevice(P, X, N, r=.05, n=4, band=None):
    """occlusion inside narrow creases, from the sculpt itself (0 open .. 1 closed)"""
    a = 0.; w = 0.
    for i in range(n): t = r * (i + 1) / n; k = .62 ** i; a = a + k * np.clip((t - dist(P, X + N * t, band=max(t * 1.2, .04))) / t, 0, 1); w += k
    return a / w


@_coarse
def hollow(P, X, N, r=.03):
    """signed curvature-like value: >0 in a hollow, <0 on an edge"""
    return np.clip((dist(P, X - N * r, band=r * 1.5) + r) / r, -1, 1) - np.clip((r - dist(P, X + N * r, band=r * 1.5)) / r, -1, 1) * -1


# ---------------------------------------------------------------- ray-traced occlusion
def _rays(a):
    V, T, X, N, n, far, seed = a; from embreex import rtcore_scene as rs; from embreex.mesh_construction import TriangleMesh
    sc = rs.EmbreeScene(); TriangleMesh(sc, V.astype(np.float32), T.astype(np.int32)); r = np.random.default_rng(seed); occ = np.zeros(len(X), np.float32); t = np.cross(N, np.where(np.abs(N[:, :1]) < .7, (1., 0, 0), (0, 1., 0))); t /= np.linalg.norm(t, axis=1)[:, None]; b = np.cross(N, t)
    for i in range(n):
        u = (i + r.random(len(X))) / n; ph = (i * .61803 + r.random(len(X))) * 2 * np.pi; s = np.sqrt(u); d = (s * np.cos(ph))[:, None] * t + (s * np.sin(ph))[:, None] * b + np.sqrt(1 - u)[:, None] * N
        o = (X + N * .006).astype(np.float32); h = sc.run(o, d.astype(np.float32), dists=np.full(len(X), far, np.float32), query='DISTANCE'); hit = h < far * .999; occ += np.where(hit, 1 - (h / far) ** 1.5 * .6, 0)
    return occ / n


def occlusion(V, T, X, N, n=40, far=1.2, procs=4):
    """share of the sky that is hidden, by ray casting against the mesh V, T"""
    from concurrent.futures import ProcessPoolExecutor
    import multiprocessing as mp
    k = np.array_split(np.arange(len(X)), procs)
    with ProcessPoolExecutor(procs, mp_context=mp.get_context('spawn')) as ex: return np.concatenate(list(ex.map(_rays, [(V, T, X[i], N[i], n, far, 7 + j) for j, i in enumerate(k)])))


# ---------------------------------------------------------------- texel grid
@njit(parallel=True, cache=True)
def _dilate(A, M, it):
    H, W = M.shape
    for _ in range(it):
        B = A.copy(); Q = M.copy()
        for y in prange(H):
            for x in range(W):
                if M[y, x]: continue
                n = 0; s = np.zeros(A.shape[2])
                for j in range(-1, 2):
                    for i in range(-1, 2):
                        a = y + j; b = x + i
                        if 0 <= a < H and 0 <= b < W and M[a, b]:
                            n += 1
                            for c in range(A.shape[2]): s[c] += A[a, b, c]
                if n:
                    Q[y, x] = 1
                    for c in range(A.shape[2]): B[y, x, c] = s[c] / n
        A = B; M = Q
    return A, M


@njit(parallel=True, fastmath=True, cache=True)
def _atrous(I, y, x, X, N, O, step, near, c):
    h = (.0625, .25, .375, .25, .0625); n = I.shape[0]
    for i in prange(len(y)):
        s0 = 0.0; s1 = 0.0; s2 = 0.0
        for dy in range(-2, 3):
            for dx in range(-2, 3):
                b = y[i] + dy * step; a = x[i] + dx * step
                if a < 0 or b < 0 or a >= n or b >= n: continue
                j = I[b, a]
                if j < 0: continue
                d = N[i, 0] * N[j, 0] + N[i, 1] * N[j, 1] + N[i, 2] * N[j, 2]
                if d < 1 - 9 * c: continue
                q = (X[i, 0] - X[j, 0]) ** 2 + (X[i, 1] - X[j, 1]) ** 2 + (X[i, 2] - X[j, 2]) ** 2
                if q > near: continue
                w = h[dy + 2] * h[dx + 2] * math.exp(-(1 - d) / c); s0 += w * N[j, 0]; s1 += w * N[j, 1]; s2 += w * N[j, 2]
        l = 1 / (math.sqrt(s0 * s0 + s1 * s1 + s2 * s2) + 1e-20); O[i, 0] = s0 * l; O[i, 1] = s1 * l; O[i, 2] = s2 * l


def unfacet(ij, n, X, N, r=.0042, deg=1.7):
    """a swept shape has a faint facet between any two of its samples, bends of about a degree. this evens them out over r metres and leaves everything steeper alone"""
    I = np.full((n, n), -1, np.int32); I[ij[:, 0], ij[:, 1]] = np.arange(len(ij)); y, x = ij[:, 0].astype(np.int64), ij[:, 1].astype(np.int64); m = (x + 1 < n); j = np.where(m, I[y, np.minimum(x + 1, n - 1)], -1); m = j >= 0; ts = float(np.median(np.linalg.norm(X[m] - X[j[m]], axis=1))); c = 1 - math.cos(math.radians(deg)); N = N.astype(float).copy(); O = np.empty_like(N); s, v = 1, 0.
    while v < (r / ts) ** 2 and s <= 64: _atrous(I, y, x, X, N, O, s, (4.5 * s * ts) ** 2, c); N, O = O, N; v += s * s; s *= 2
    return N


class Atlas:
    """one texture set"""
    def __init__(self, size):
        self.n = size; self.col = np.zeros((size, size, 3), np.float32); self.orm = np.zeros((size, size, 3), np.float32); self.nrm = np.zeros((size, size, 3), np.float32); self.nrm[..., 2] = 1; self.mask = np.zeros((size, size), np.uint8); self.emi = None

    def part(self, V, T, N, TG, UV, paint, prog=None, reach=.03, occ=None, e=.002, name='', geo=True, aomin=0., smooth=0):
        """paint(X, n, S) -> colour (sRGB 0..1), roughness, metal, height in metres. S: dict with ao, crev, lookups"""
        n = self.n; t0 = time.time(); S = np.stack([UV[:, 0] * n, UV[:, 1] * n, np.ones(len(UV))], 1); zb = np.zeros((n, n)); tid = np.full((n, n), -1, np.int32); b0 = np.zeros((n, n), np.float32); b1 = np.zeros((n, n), np.float32)
        rast.raster(S, T.astype(np.int32), np.zeros(len(T), np.uint8), n, n, 24, zb, tid, b0, b1); ij = np.argwhere(tid >= 0); 
        if len(ij) == 0: print('empty', name); return
        t = tid[ij[:, 0], ij[:, 1]]; a = b0[ij[:, 0], ij[:, 1]].astype(float); b = b1[ij[:, 0], ij[:, 1]].astype(float); w = np.stack([a, b, 1 - a - b], 1); tri = T[t]; I = lambda A: (A[tri] * w[..., None]).sum(1)
        X, Ns, Tg = I(V), I(N), I(TG[:, :3]); Ns /= np.linalg.norm(Ns, axis=1)[:, None]; sg = TG[tri[:, 0], 3]; X0 = X
        if prog is not None and geo: X, Nt = snap(prog, X, e=e, m=reach, iters=1); f = (Nt * Ns).sum(1); Nt = np.where((f > .15)[:, None], Nt, Ns); X = np.where((np.linalg.norm(X - X0, axis=1) < reach)[:, None], X, X0)
        else: Nt = Ns
        if smooth: Nt = unfacet(ij, n, X, Nt, deg=smooth)
        info = dict(ao=None, prog=prog, uv=(ij[:, ::-1] + .5) / n, Ns=Ns, tri=t, w=w, X0=X0, ij=ij)
        if occ is not None:                                                                      # occlusion on a coarser grid, then bilinear
            q = Coarse(ij, n, max(1, n // 1024)); info['ao'] = 1 - q.up(occ(X[q.first], Nt[q.first], t[q.first]) if getattr(occ, 'tri', False) else occ(X[q.first], Nt[q.first])); info['ao'] = aomin + (1 - aomin) * info['ao']
        HALF[0] = Coarse(ij, n, n // 2048) if n > 2048 else None
        t1 = time.time(); r_ = paint(X, Nt, info); c, ro, me, h = r_[:4]; m = len(ij)
        if len(r_) > 4 and r_[4] is not None:                                                    # light of its own
            if self.emi is None: self.emi = np.zeros((n, n, 3), np.float32)
            self.emi[ij[:, 0], ij[:, 1]] = np.clip(r_[4], 0, 1)
        c = np.broadcast_to(c, (m, 3)); ao = np.ones(m) if info['ao'] is None else info['ao']
        if info.get('aomul') is not None: ao = ao * info['aomul']
        B = np.cross(Ns, Tg) * sg[:, None]; tn = np.stack([(Nt * Tg).sum(1), (Nt * B).sum(1), (Nt * Ns).sum(1)], 1)
        if h is not None:
            h = np.broadcast_to(h, (m,)); Hh = np.zeros((n, n), np.float32); Hh[ij[:, 0], ij[:, 1]] = h; Pm = np.zeros((n, n, 3), np.float32); Pm[ij[:, 0], ij[:, 1]] = X0; mk = tid >= 0; y, x = ij[:, 0], ij[:, 1]; xp, xm, yp, ym = np.minimum(x + 1, n - 1), np.maximum(x - 1, 0), np.minimum(y + 1, n - 1), np.maximum(y - 1, 0)
            def slope(ya, xa, yb, xb):
                ok = mk[ya, xa] & mk[yb, xb]; l = np.linalg.norm(Pm[yb, xb] - Pm[ya, xa], axis=1); ok &= (l > 1e-7) & (l < .2); return np.where(ok, (Hh[yb, xb] - Hh[ya, xa]) / np.maximum(l, 1e-7), 0)
            su = np.clip(slope(y, xm, y, xp), -1.5, 1.5); sv = np.clip(slope(ym, x, yp, x), -1.5, 1.5); tn[:, 0] -= su * tn[:, 2]; tn[:, 1] += sv * tn[:, 2]
        tn[:, 2] = np.maximum(tn[:, 2], .08); tn /= np.linalg.norm(tn, axis=1)[:, None]
        self.col[ij[:, 0], ij[:, 1]] = np.clip(c, 0, 1); self.orm[ij[:, 0], ij[:, 1]] = np.stack([np.clip(ao, 0, 1), np.broadcast_to(np.clip(ro, .04, 1), (m,)), np.broadcast_to(me, (m,))], 1); self.nrm[ij[:, 0], ij[:, 1]] = tn; self.mask[ij[:, 0], ij[:, 1]] = 1
        print(f'  {name}: {m / 1e6:.2f}M texels, {t1 - t0:.1f}s + {time.time() - t1:.1f}s', flush=True)

    def finish(self, pad=10):
        A = np.concatenate([self.col, self.orm, self.nrm], 2).astype(np.float64); A, M = _dilate(A, self.mask, pad); self.done = M; bg = self.mask == 0; far = M == 0
        mean = A[self.mask > 0].mean(0); A[far] = mean; A[far, 6:9] = (0, 0, 1); q = A[..., 6:9]; q /= np.linalg.norm(q, axis=2)[..., None] + 1e-9
        u8 = lambda x: (np.clip(x, 0, 1) * 255 + .5).astype(np.uint8); R = [u8(A[..., :3]), u8(A[..., 3:6]), u8(q * .5 + .5)]
        if self.emi is not None: E, _ = _dilate(self.emi.astype(np.float64), self.mask, pad); R.append(u8(E))
        return R
