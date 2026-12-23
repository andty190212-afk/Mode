"""which parts go below the ground. usage: under.py who clip frame,frame.."""
import sys, importlib, numpy as np, rast
who, cl = sys.argv[1:3]; an = importlib.import_module(who + '_anim'); am = importlib.import_module(who + '_asm'); M = am.assemble(); d = np.load(f'out/{who}/rig.npz'); J, W = d['J'], d['W']; SK = an.SK; L = M['label'].astype(str); S = an.bake(cl)['S']; K = S.skin(); V, N, G4 = np.empty_like(M['V']), np.empty_like(M['N']), np.empty((len(M['V']), 4))
for f in map(int, sys.argv[3].split(',')):
    rast.skin(M['V'], M['N'], M['TG'], J, W, K[f], V, N, G4); o = []
    for l in np.unique(L):
        z = V[L == l]; m = z[:, 2] < -.006
        if m.any(): i = np.where(L == l)[0][z[:, 2].argmin()]; b = SK.names[J[i][W[i].argmax()]]; o.append((round(float(z[:, 2].min()), 3), l, int(m.sum()), b))
    print('%.2f' % (f / an.FPS), sorted(o)[:9])
