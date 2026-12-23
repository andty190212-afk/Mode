"""lays the loose locks of Rovan's hair anew without touching their mesh or texture: they grow out of the hair and keep clear of the skin. writes out/rovan/bangs_fit.npz"""
import numpy as np, pickle, sys, rovan_model as G
from sdf import eval_points, catmull, tangents
from scipy.ndimage import gaussian_filter1d, maximum_filter1d
n_ = 241; un = lambda a: a / (np.linalg.norm(a, axis=-1, keepdims=True) + 1e-12); UPV = lambda P: un((P - G.HC) / G.HR ** 2 * (1, 1, .35))


def old_path(q):
    a, r1, r2, drop, w, da, ln = q; e = np.interp(abs(a), *G.HL) + 5; P = [G.sph(a, e + 4, .99)]
    for t in np.linspace(.14, 1, 7): el = e + 10 * np.sin(np.pi * min(1, t * 2.4)) + (drop - e) * max(0, t - .12) ** 1.15; z = G.sph(a + da * t ** .8, max(el, -20), r1 + (r2 - r1) * t); z[2] -= max(0, -20 - el) * .00165; z[:2] *= 1 - .10 * max(0, (-20 - el) / 90); P.append(z)
    k = np.linspace(0, 1, 8); W = w * np.interp(k, [0, .20, .50, .82, 1], [.45, .95, 1., .58, .03]); Th = w * .36 * np.interp(k, [0, .2, .6, 1], [.8, 1., .85, .10]); return np.array(P), W, Th, a, e


def frame(C, U): T = tangents(C); B = un(U - (U * T).sum(1)[:, None] * T); return T, B, np.cross(T, B)


def grad(X, p, h=.0008): return un(np.stack([eval_points(X + d, p) - eval_points(X - d, p) for d in np.eye(3) * h], 1))


def fit(margin=.0032, root=((.62, 38, .950), (.78, 25, 1.030), (.94, 9, 1.118))):
    p = pickle.load(open('out/rovan/geo.pkl', 'rb'))['bangs']; V, N, TG = np.asarray(p['V'], float), np.asarray(p['N'], float), np.asarray(p['TG'], float); hp, hh = G.head_model().compile(), G.hair_model().compile(); O = []; R = []; rep = []; s = np.linspace(0, 1, n_)
    for q in G.BANG:
        P, W, Th, a, e = old_path(q); X = catmull(np.column_stack([P, W, Th]), n_); C, A, H = X[:, :3], np.maximum(X[:, 3], 1e-4), np.maximum(X[:, 4], 1e-4); U = catmull(UPV(P), n_); F0 = frame(C, U)
        Pn = P.copy(); thin = q[4] < .006
        for i, (ka, de, r) in enumerate(root): Pn[i] = G.sph(a * ka, min(e + de, 82), r + (.012 if thin and i == 2 else 0))
        Cn = catmull(Pn, n_); free = np.clip((s - .30) / .12, 0, 1)
        for _ in range(14):                                                                       # clear of the skin with the middle and with both edges
            T, B, Nn = frame(Cn, UPV(Cn)); lack = np.max([H * k + margin - eval_points(Cn + Nn * A[:, None] * m, hp) for m, k in ((0, 1.), (.85, .55), (-.85, .55))], 0); lack = np.maximum(lack, 0) * free
            if lack.max() < 1e-4: break
            Cn = Cn + grad(Cn, hp) * gaussian_filter1d(maximum_filter1d(lack, 9), 5)[:, None] * .8
        F1 = frame(Cn, UPV(Cn)); D = np.linalg.norm(V[:, None] - C[None], axis=2); j = D.argmin(1); o = V - C[j]; c = [(o * f[j]).sum(1) for f in F0]; x = Cn[j] + sum(k[:, None] * f[j] for k, f in zip(c, F1)); rho = np.sqrt((c[2] / A[j]) ** 2 + (c[1] / H[j]) ** 2 + (c[0] / A[j]) ** 2)
        Q = np.stack([f[j] for f in F1], 2) @ np.swapaxes(np.stack([f[j] for f in F0], 2), 1, 2); O.append((x, rho)); R.append(Q); rep.append((a, eval_points(Cn, hp).copy(), eval_points(Cn, hh).copy(), H))
    rho = np.stack([o[1] for o in O], 1); w = np.exp(-3. * (rho - rho.min(1)[:, None])); w /= w.sum(1)[:, None]; X = sum(o[0] * w[:, i:i + 1] for i, o in enumerate(O)); rn = lambda A_: un(sum(np.einsum('nij,nj->ni', r, A_) * w[:, i:i + 1] for i, r in enumerate(R)))
    np.savez('out/rovan/bangs_fit.npz', V=X, N=rn(N), TG=np.column_stack([rn(TG[:, :3]), TG[:, 3]])); return X, V, rep


if __name__ == '__main__':
    np.set_printoptions(precision=1, suppress=True, linewidth=220); X, V, rep = fit(); print('moved by at most %.1f mm' % (np.linalg.norm(X - V, axis=1).max() * 1000))
    for a, d, h, H in rep: print(f'lock {a:4d}: skin', (d[::20] * 1000), ' hair', (h[::20] * 1000))
