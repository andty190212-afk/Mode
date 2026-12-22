"""game topology: ring meshes with clean edge loops, decimated shells, UV atlas, tangents"""
import numpy as np, xatlas, fast_simplification
from sdf import eval_points, catmull, tangents, unit
from numba import njit, prange


def transport(C, up):
    """rotation-minimising frames along a curve: X (first), Y; both perpendicular to the tangent"""
    T = tangents(C); X = np.zeros_like(C); x = np.asarray(up, float); x = unit(x - T[0] * (x @ T[0])); X[0] = x
    for i in range(1, len(C)): x = X[i - 1] - T[i] * (X[i - 1] @ T[i]); X[i] = x / np.linalg.norm(x)
    return T, X, np.cross(T, X)


def cast(P, C, D, rmax, inner=0., steps=48, bis=14):
    """outermost surface hit of the rays C + r D, r in [inner, rmax] (marching inwards)"""
    n = len(C); hi = np.broadcast_to(np.asarray(rmax, float), (n,)).copy(); r = hi.copy(); done = np.zeros(n, bool); prev = r.copy(); lo = r.copy()
    dr = (hi - inner) / steps
    for i in range(steps):
        a = ~done
        if not a.any(): break
        d = eval_points(C[a] + D[a] * r[a, None], P); neg = d < 0; idx = np.where(a)[0]; hit = idx[neg]; lo[hit] = r[hit]; done[hit] = True
        go = idx[~neg]; prev[go] = r[go]; r[go] -= np.maximum(dr[go], d[~neg] * .7)
    hi = prev.copy(); lo[~done] = inner; hi[~done] = inner
    for _ in range(bis):
        m = (lo + hi) / 2; d = eval_points(C + D * m[:, None], P); neg = d < 0; lo = np.where(neg, m, lo); hi = np.where(neg, hi, m)
    return (lo + hi) / 2


def ring_mesh(model, C, nseg, nring, up=(0, 0, 1), rmax=.6, smin=0., smax=1., dens=None, twist=0., cap0=True, cap1=True, probe=260, tip=None, planes=None):
    """rings of nseg quads around the curve C; stations follow the length of the real profile, so steps and bulges get their own loops"""
    P = model.compile(); C = np.asarray(C, float); X = catmull(C, 600) if len(C) < 60 else C
    s = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(X, axis=0), axis=1))]); s /= s[-1]; T, U, W = transport(X, up)
    at = lambda q: (np.stack([np.interp(q, s, X[:, i]) for i in range(3)], 1), np.stack([np.interp(q, s, U[:, i]) for i in range(3)], 1), np.stack([np.interp(q, s, W[:, i]) for i in range(3)], 1))
    def rings(q, k):
        c, u, w = at(q); u /= np.linalg.norm(u, axis=1)[:, None]; w /= np.linalg.norm(w, axis=1)[:, None]; th = np.arange(k) / k * 2 * np.pi + np.outer(q, np.ones(k)) * twist
        D = np.cos(th)[..., None] * u[:, None] + np.sin(th)[..., None] * w[:, None]; Cc = np.repeat(c, k, 0); D = D.reshape(-1, 3); rm = np.repeat(np.interp(q, np.linspace(0, 1, len(rmax)), rmax), k) if np.ndim(rmax) else rmax
        return Cc + D * cast(P, Cc, D, rm)[:, None], c
    q = np.linspace(smin, smax, probe); R, c = rings(q, 12); R = R.reshape(probe, 12, 3); st = np.linalg.norm(np.diff(R, axis=0), axis=2); l = np.sqrt((st ** 2).mean(1))
    if dens is not None: l = l * np.interp((q[1:] + q[:-1]) / 2, *dens)
    L = np.concatenate([[0], np.cumsum(l)]); qq = np.interp(np.linspace(0, L[-1], nring), L, q); V, c = rings(qq, nseg)
    F = []; idx = lambda i, j: i * nseg + j % nseg
    for i in range(nring - 1):
        j = np.arange(nseg); F.append(np.stack([idx(i, j), idx(i, j + 1), idx(i + 1, j + 1), idx(i + 1, j)], 1))
    F = np.concatenate(F); T_ = np.concatenate([F[:, [0, 1, 2]], F[:, [0, 2, 3]]]); ex = []
    if cap0: ex.append(V[:nseg].mean(0)); j = np.arange(nseg); T_ = np.concatenate([T_, np.stack([np.full(nseg, len(V)), (j + 1) % nseg, j], 1)])
    if cap1: b = (nring - 1) * nseg; ex.append(V[b:].mean(0) if tip is None else np.asarray(tip, float)); j = np.arange(nseg); T_ = np.concatenate([T_, np.stack([np.full(nseg, len(V) + len(ex) - 1), b + j, b + (j + 1) % nseg], 1)])
    V = np.vstack([V] + [e[None] for e in ex]) if ex else V
    return V, orient(V, T_), dict(q=qq, nseg=nseg, nring=nring, F=F)


def orient(V, T):
    """closed-ish shell: make the winding point outwards"""
    a, b, c = V[T[:, 0]], V[T[:, 1]], V[T[:, 2]]; return T if np.einsum('ij,ij->', a - V.mean(0), np.cross(b - V.mean(0), c - V.mean(0))) > 0 else T[:, ::-1]


def shell(model, h, tris, agg=5.0, iters=1):
    """fine surface nets, then quadric decimation"""
    V, F, N = model.mesh(h, verbose=False, iters=iters); T = np.concatenate([F[:, [0, 1, 2]], F[:, [0, 2, 3]]]).astype(np.int32)
    if tris and tris < len(T): V, T = fast_simplification.simplify(V.astype(np.float32), T, target_count=int(tris), agg=agg); V = V.astype(float); T = np.asarray(T)
    V, T = clean(V, T); return V, T


def clean(V, T):
    T = T[(T[:, 0] != T[:, 1]) & (T[:, 1] != T[:, 2]) & (T[:, 0] != T[:, 2])]; k = np.sort(T, 1); _, i, n = np.unique(k, axis=0, return_index=True, return_counts=True); T = T[np.sort(i[n == 1])] if (n > 1).any() else T
    u, inv = np.unique(T, return_inverse=True); return V[u], inv.reshape(T.shape).astype(np.int32)


def weld(V, T, eps=2e-5):
    """merge coincident vertices, drop slivers without area"""
    k = np.round(V / eps).astype(np.int64); _, i, inv = np.unique(k, axis=0, return_index=True, return_inverse=True); inv = inv.ravel(); T = inv[T]; V = V[i]; a = np.linalg.norm(np.cross(V[T[:, 1]] - V[T[:, 0]], V[T[:, 2]] - V[T[:, 0]]), axis=1); T = T[a > 1e-10]
    return clean(V, T)


def tnormals(V, T):
    n = np.cross(V[T[:, 1]] - V[T[:, 0]], V[T[:, 2]] - V[T[:, 0]]); N = np.zeros_like(V)
    for i in range(3):
        a = V[T[:, (i + 1) % 3]] - V[T[:, i]]; b = V[T[:, (i + 2) % 3]] - V[T[:, i]]; w = np.arccos(np.clip(np.einsum('ij,ij->i', a, b) / (np.linalg.norm(a, axis=1) * np.linalg.norm(b, axis=1) + 1e-20), -1, 1)); l = np.linalg.norm(n, axis=1) + 1e-20
        np.add.at(N, T[:, i], n / l[:, None] * w[:, None])
    return N / (np.linalg.norm(N, axis=1)[:, None] + 1e-20)


def sdf_normals(P, X, e=.004, chunk=400000):
    g = np.empty_like(X)
    for a in range(0, len(X), chunk):
        x = X[a:a + chunk]
        for i in range(3): d = np.zeros(3); d[i] = e; g[a:a + chunk, i] = eval_points(x + d, P) - eval_points(x - d, P)
    return g / (np.linalg.norm(g, axis=1)[:, None] + 1e-20)


def unwrap(V, T, N=None, cost=6.0, iters=2, ndev=2.0):
    """charts of one part (not packed). returns new vertex -> old vertex map, triangles, uv in metres"""
    a = xatlas.Atlas(); a.add_mesh(V.astype(np.float32), T.astype(np.uint32), None if N is None else N.astype(np.float32)); c = xatlas.ChartOptions(); c.max_cost = cost; c.max_iterations = iters; c.normal_deviation_weight = ndev; c.straightness_weight = 4.0; c.roundness_weight = .02
    p = xatlas.PackOptions(); p.texels_per_unit = 100.; p.padding = 2; p.rotate_charts = False; a.generate(c, p); m, t, uv = a[0]; uv = uv * [a.width, a.height] / 100.; n = a.chart_count
    return m.astype(np.int64), t.astype(np.int64), uv.astype(float), n


def pack(parts, size=4096, pad=6):
    """parts: list of (uv in metres * density weight, T). common atlas; returns uv per part in 0..1"""
    lo, hi = 20., 4000.; best = None
    ar = lambda q: np.abs((q[:, 1, 0] - q[:, 0, 0]) * (q[:, 2, 1] - q[:, 0, 1]) - (q[:, 1, 1] - q[:, 0, 1]) * (q[:, 2, 0] - q[:, 0, 0])).sum() / 2; tot = sum(ar(u[t]) for u, t in parts); s = np.sqrt(size * size * .74 / tot)
    for _ in range(9):
        a = xatlas.Atlas()
        for u, t in parts: a.add_uv_mesh((u * s).astype(np.float32), t.astype(np.uint32))
        p = xatlas.PackOptions(); p.texels_per_unit = 1.0; p.padding = pad; p.bruteForce = False; p.create_image = False; p.resolution = size; p.rotate_charts = True; a.generate(xatlas.ChartOptions(), p)
        ok = a.atlas_count == 1 and max(a.width, a.height) <= size
        if ok: best = (s, [(m.astype(np.int64), t.astype(np.int64), uv * [a.width, a.height] / size) for m, t, uv in (a[i] for i in range(len(parts)))]); break
        s *= .965
    return best


def tangent_frames(V, T, N, UV):
    """per vertex tangent + handedness (glTF: v axis of the image points down, bitangent = cross(n, t) * w follows +v up)"""
    e1 = V[T[:, 1]] - V[T[:, 0]]; e2 = V[T[:, 2]] - V[T[:, 0]]; d1 = UV[T[:, 1]] - UV[T[:, 0]]; d2 = UV[T[:, 2]] - UV[T[:, 0]]; det = d1[:, 0] * d2[:, 1] - d2[:, 0] * d1[:, 1]; r = np.where(np.abs(det) < 1e-14, 0, 1 / np.where(det == 0, 1, det))
    t = (e1 * d2[:, 1:2] - e2 * d1[:, 1:2]) * r[:, None]; b = (e2 * d1[:, 0:1] - e1 * d2[:, 0:1]) * r[:, None]; w = np.linalg.norm(np.cross(e1, e2), axis=1)[:, None]
    nt = lambda x: x / (np.linalg.norm(x, axis=1)[:, None] + 1e-20)
    A = np.zeros_like(V); B = np.zeros_like(V)
    for i in range(3): np.add.at(A, T[:, i], nt(t) * w); np.add.at(B, T[:, i], nt(b) * w)
    A = A - N * (A * N).sum(1)[:, None]; bad = np.linalg.norm(A, axis=1) < 1e-9; A[bad] = np.cross(N[bad], (.3, .5, .8)); A = nt(A)
    s = np.where((np.cross(N, A) * -B).sum(1) < 0, -1., 1.)                                   # -B: image v grows downwards
    return np.column_stack([A, s])
