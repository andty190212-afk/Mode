"""a clean seam where a sleeve is set into the coat: both pieces are cut finer along the armhole, then each one dives under the other on the far side of the seam line"""
import numpy as np


def ss_(a, b, x): u = np.clip((x - a) / (b - a), 0, 1); return u * u * (3 - 2 * u)


def refine(q, near, size=.007, rounds=2):
    """splits the edges longer than size whose middle satisfies near(points); neighbours stay joined because only places decide"""
    V, N, TG, UV, T = (np.asarray(q[k]) for k in ('V', 'N', 'TG', 'UV', 'T'))
    for _ in range(rounds):
        E = np.sort(np.concatenate([T[:, [0, 1]], T[:, [1, 2]], T[:, [2, 0]]]), 1); u, inv = np.unique(E, axis=0, return_inverse=True); inv = inv.reshape(3, -1).T; m = .5 * (V[u[:, 0]] + V[u[:, 1]]); cut = (np.linalg.norm(V[u[:, 0]] - V[u[:, 1]], axis=1) > size) & near(m)
        if not cut.any(): break
        i = u[cut]; new = np.full(len(u), -1); new[cut] = len(V) + np.arange(len(i)); un = lambda a: a / (np.linalg.norm(a, axis=1)[:, None] + 1e-12); tg = np.column_stack([un(TG[i[:, 0], :3] + TG[i[:, 1], :3]), TG[i[:, 0], 3]])
        V = np.concatenate([V, m[cut]]); N = np.concatenate([N, un(N[i[:, 0]] + N[i[:, 1]])]); TG = np.concatenate([TG, tg]); UV = np.concatenate([UV, .5 * (UV[i[:, 0]] + UV[i[:, 1]])]); e = new[inv]; k = (e >= 0).sum(1); out = [T[k == 0]]
        t, f = T[k == 3], e[k == 3]; out += [np.stack(c, 1) for c in ((t[:, 0], f[:, 0], f[:, 2]), (f[:, 0], t[:, 1], f[:, 1]), (f[:, 2], f[:, 1], t[:, 2]), (f[:, 0], f[:, 1], f[:, 2]))]
        for r in range(3):
            a, b, c = r, (r + 1) % 3, (r + 2) % 3; s = (k == 1) & (e[:, a] >= 0); t, f = T[s], e[s]; out += [np.stack((t[:, a], f[:, a], t[:, c]), 1), np.stack((f[:, a], t[:, b], t[:, c]), 1)]
            s = (k == 2) & (e[:, a] < 0); t, f = T[s], e[s]; out += [np.stack((t[:, c], f[:, c], f[:, b]), 1), np.stack((f[:, c], t[:, a], f[:, b]), 1), np.stack((t[:, a], t[:, b], f[:, b]), 1)]
        T = np.concatenate(out)
    return dict(q, V=V, N=N, TG=TG, UV=UV, T=T)


def armhole(L, trunk, sleeve, c, xs, side=1, step=.007, band=.012, size=.007, under=.058, deep=.012, wall=(.085, .105), core=(.06, .02, 1.44), lining=(.125, .125), where=None):
    """c: shoulder joint, xs: place of the seam along the arm. trunk and sleeve: labels of the two pieces. where(places) = 0: there the sleeve simply runs on into the body"""
    y, z = c[1], c[2]; rad_ = lambda X: np.hypot(X[:, 1] - y, X[:, 2] - z)
    for i, q in enumerate(L):
        if q['label'] not in (trunk, sleeve): continue
        L[i] = q = refine(q, lambda X: (np.abs(X[:, 0] * side - xs) < band) & (rad_(X) < .105), size); X = q['V'].copy(); x, r = X[:, 0] * side, rad_(X)
        if q['label'] == trunk: k = ss_(0, step, x - xs) * ss_(wall[1], wall[0], r); d = np.maximum(deep, r - under)
        else: k = ss_(0, step, xs - x) * (1. if where is None else where(X)); d = np.maximum(deep, r - under + .002)
        T = q['T']; P = X[T].mean(1); n = np.cross(X[T[:, 1]] - X[T[:, 0]], X[T[:, 2]] - X[T[:, 0]]); px, pr = P[:, 0] * side, rad_(P)      # what nobody can see goes: the lining round the armhole and the ends of both pieces
        if q['label'] == trunk: gone = ((px > lining[0]) & (pr < lining[1]) & ((n * (P - np.array(core) * (side, 1, 1))).sum(1) < 0)) | ((px > xs + band + .004) & (pr < wall[0]))
        else: gone = (px < xs - band - .004) & (where is None)
        q['T'] = T[~gone]; f = np.maximum(r - k * d, .01) / np.maximum(r, 1e-6); X[:, 1] = y + (X[:, 1] - y) * f; X[:, 2] = z + (X[:, 2] - z) * f; q['V'] = X; u, inv = np.unique(q['T'], return_inverse=True); q['T'] = inv.reshape(-1, 3)
        for k in ('V', 'N', 'TG', 'UV'): q[k] = q[k][u]
    return L


def cut(q, f, eps=1e-5):
    """keeps the part of a piece where f(places) < 0 and splits the triangles on the border, so that the edge is a clean line"""
    A = {k: np.asarray(q[k], float) for k in ('V', 'N', 'TG', 'UV')}; T = np.asarray(q['T']); d = f(A['V']); d = np.where(np.abs(d) < eps, -eps, d); s = d[T] > 0; k = s.sum(1); out = [T[k == 0]]; new = {a: [v] for a, v in A.items()}; o = len(d)

    def mid(i, j):
        nonlocal o
        u = (d[i] / (d[i] - d[j]))[:, None]
        for a, v in A.items():
            m = v[i] * (1 - u) + v[j] * u
            if a == 'N': m /= np.linalg.norm(m, axis=1)[:, None] + 1e-12
            if a == 'TG': m[:, :3] /= np.linalg.norm(m[:, :3], axis=1)[:, None] + 1e-12; m[:, 3] = v[i, 3]
            new[a].append(m)
        o += len(i); return np.arange(o - len(i), o)
    for r in range(3):
        a, b, c = r, (r + 1) % 3, (r + 2) % 3; t = T[(k == 2) & ~s[:, a]]
        if len(t): out.append(np.stack([t[:, a], mid(t[:, a], t[:, b]), mid(t[:, a], t[:, c])], 1))
        t = T[(k == 1) & s[:, a]]
        if len(t): p, w = mid(t[:, a], t[:, b]), mid(t[:, a], t[:, c]); out += [np.stack([p, t[:, b], t[:, c]], 1), np.stack([p, t[:, c], w], 1)]
    T = np.concatenate(out); u, inv = np.unique(T, return_inverse=True); return dict(q, T=inv.reshape(-1, 3), **{a: np.concatenate(v)[u] for a, v in new.items()})


def stump(q, x0, rings, side=1):
    """cuts the ragged end of a limb straight at x0 and lets it run on into the body as a tube. rings: (x, middle y, middle z, scale) further in. the tube carries the limb's own texture, mirrored at the cut"""
    q = cut(q, lambda X: x0 - X[:, 0] * side); V, T = q['V'], q['T']; on = np.abs(V[:, 0] * side - x0) < 1e-5; E = np.concatenate([T[:, [0, 1, 2]], T[:, [1, 2, 0]], T[:, [2, 0, 1]]]); E = E[on[E[:, :2]].all(1)]; W = E[:, 2]; E = E[:, :2]; key = np.sort(E, 1); _, i, n = np.unique(key, axis=0, return_index=True, return_counts=True); E, W = E[i[n == 1]], W[i[n == 1]]
    b, e = np.unique(E, return_inverse=True); e = e.reshape(-1, 2); c = .5 * (V[b, 1:].min(0) + V[b, 1:].max(0)); A = {k: [q[k]] for k in ('V', 'N', 'TG', 'UV')}; F = [T]; last = b; o = len(V); UV = q['UV']; e1 = V[E[:, 1]] - V[E[:, 0]]; e2 = V[W] - V[E[:, 0]]; l2 = (e1 * e1).sum(1) + 1e-14; u = (e1 * e2).sum(1) / l2; h = np.linalg.norm(e2 - e1 * u[:, None], axis=1); g = (UV[W] - UV[E[:, 0]] - u[:, None] * (UV[E[:, 1]] - UV[E[:, 0]])) / (h[:, None] + 1e-9); w = np.sqrt(l2) * h / (h + .002); m = UV[E].mean(1)
    G = np.stack([(g * k[:, None]).sum(0) / k.sum() for k in (w * (np.linalg.norm(m - a, axis=1) < .02) * np.exp(-(np.linalg.norm(V[E].mean(1) - p, axis=1) / .012) ** 2) + 1e-30 for a, p in zip(UV[b], V[b]))])
    for x, y, z, f in rings:
        X = V[b].copy(); X[:, 0] = x * side; X[:, 1:] = (V[b, 1:] - c) * f + (y, z); new = np.arange(o, o + len(b)); o += len(b); i, j = e.T; F += [np.stack([last[j], last[i], new[i]], 1), np.stack([last[j], new[i], new[j]], 1)]; last = new
        for k in ('N', 'TG'): A[k].append(q[k][b])
        A['UV'].append(UV[b] + G * min(x0 - x, .034))
        A['V'].append(X)
    return dict(q, T=np.concatenate(F), **{k: np.concatenate(v) for k, v in A.items()})
