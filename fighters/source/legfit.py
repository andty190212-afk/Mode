"""distance of cloth joints, cloth mesh and leg mesh from the axis of the shin. usage: legfit.py clip frame"""
import sys, numpy as np, rast, rovan_asm as am, rovan_anim as an, rovan_rig as R
np.set_printoptions(precision=3, suppress=True, linewidth=250)
clip, f = sys.argv[1], int(sys.argv[2]); M = am.assemble(); d = np.load('out/rovan/rig.npz'); J, W = d['J'], d['W']; SK = an.SK; lab = np.array([str(x) for x in M['label']]); S = an.bake(clip)['S']; K = S.skin(); V, N, G = np.empty_like(M['V']), np.empty_like(M['N']), np.empty_like(M['TG']); rast.skin(M['V'], M['N'], M['TG'], J, W, K[f], V, N, G)
p, q = S.X[f, SK.ix['LeftLowerLeg']], S.X[f, SK.ix['LeftFoot']]; e = q - p; L = np.linalg.norm(e); e /= L; o = np.array([0, 0, 1.]); D = S.D[f, SK.ix['LeftLowerLeg']]; ox = D @ np.array([1., 0, 0]); ox -= e * (ox @ e); ox /= np.linalg.norm(ox); oy = np.cross(e, ox)
def cyl(X): t = (X - p) @ e; v = X - p - np.outer(t, e); return t / L, np.linalg.norm(v, axis=1), np.degrees(np.arctan2(v @ oy, v @ ox))
print('shin from', p, 'to', q)
for i, pn in enumerate(R.COAT):
    for j, c in enumerate(pn):
        P = []
        for k in range(1, 9):
            b = c.format(k)
            if b in SK.ix: P.append(S.X[f, SK.ix[b]] + S.D[f, SK.ix[b]] @ (SK.tail[SK.ix[b]] - SK.P[SK.ix[b]]))
        t, r, a = cyl(np.array(P)); print(c.format('*'), ' '.join(f't {x:5.2f} r {y:.3f} a {z:6.1f} |' for x, y, z in zip(t, r, a)))
for name in ('panels', 'boot_L'):
    X = V[lab == name]; t, r, a = cyl(X)
    for t0 in (.3, .45, .6, .75, .9): print(name, f't {t0:.2f}', ' '.join(f'{c:4d}:{(r[(abs(t - t0) < .06) & (abs((a - c + 180) % 360 - 180) < 10) & (r < .22)].min() if name == "panels" else r[(abs(t - t0) < .06) & (abs((a - c + 180) % 360 - 180) < 10)].max()) if ((abs(t - t0) < .06) & (abs((a - c + 180) % 360 - 180) < 10) & (r < .22)).any() else 0:.3f}' for c in range(-100, 101, 20)))
