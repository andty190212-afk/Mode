"""where the coat is still inside the legs. usage: coverdeb.py who clip frame"""
import sys, importlib, numpy as np
np.set_printoptions(precision=3, suppress=True, linewidth=220)
from cover import NT, NA, T0, T1
who, clip, f = sys.argv[1], sys.argv[2], int(sys.argv[3]); an = importlib.import_module(who + '_anim'); S = an.bake(clip)['S']; sk = an.SK; d = dict(np.load(f'cover_{who}.npz')); V, N, J, W = d['V'], d['N'], d['J'], d['W']
q = np.einsum('vi,vir->vr', W, S.X[f][J] + np.einsum('virc,vic->vir', S.D[f][J], V[:, None] - sk.P[J])); names = [sk.names[i] if hasattr(sk, 'names') else i for i in range(len(sk.P))]; R = []
for g, b in enumerate(d['bone']):
    w = (q - S.X[f, b]) @ S.D[f, b] + sk.P[b] - d['p'][g]; h, x, y = w @ d['e'][g], w @ d['ex'][g], w @ d['ey'][g]; t = (h / d['L'][g] - T0) / (T1 - T0) * (NT - 1); rr = np.hypot(x, y); a = np.arctan2(y, x) / (2 * np.pi) % 1 * NA; m = (t >= 0) & (t < NT - 1) & (rr < .2); r = np.zeros(len(q)); r[m] = d['R'][g][t[m].astype(int), a[m].astype(int) % NA]; bad = np.where(m & (rr < r - .001))[0]
    Nn = N * (1, 1, 0); Nn /= np.linalg.norm(Nn, axis=1)[:, None]; ox, oy = Nn @ d['ex'][g], Nn @ d['ey'][g]
    print('limb', names[b], 'inside', len(bad)); o = bad[np.argsort(rr[bad] - r[bad])][:10]
    for v in o: print('   rest', V[v], f'height {h[v] / d["L"][g]:.2f} radius {rr[v]:.3f} of {r[v]:.3f}', 'angle', round(a[v] / NA * 360), 'outward', round(float(np.degrees(np.arctan2(oy[v], ox[v])) % 360)), 'bones', [(names[k], round(float(z), 2)) for k, z in zip(J[v], W[v]) if z > .05])
