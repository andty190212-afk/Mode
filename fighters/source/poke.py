"""how much of the coat sinks into the trousers. usage: poke.py who clips|all"""
import sys, importlib, numpy as np, rast
who, cl = sys.argv[1:3]; an = importlib.import_module(who + '_anim'); am = importlib.import_module(who + '_asm'); M = am.assemble(); d = np.load(f'out/{who}/rig.npz'); J, W = d['J'], d['W']; SK = an.SK; lab = M['label']; pan = np.where(np.isin(lab, ('panels', 'skirt')))[0]
T = np.linspace(-.05, 1.05, 12); prof = {}
for a, b in (('UpperLeg', 'LowerLeg'), ('LowerLeg', 'Foot')):
    p, q = SK.P[SK.ix['Left' + a]], SK.P[SK.ix['Left' + b]]; X = M['V'][np.isin(lab, ('trouser', 'boot_L'))]; X = X[X[:, 0] > .0]; e = q - p; t = (X - p) @ e / (e @ e); r = np.linalg.norm(X - p - np.outer(np.clip(t, 0, 1), e), axis=1); prof[a] = np.array([np.percentile(r[abs(t - u) < .07], 60) if (abs(t - u) < .07).sum() > 3 else 0 for u in T])
for name in (an.CLIPS if cl == 'all' else cl.split(',')):
    S = an.bake(name)['S']; K = S.skin(); worst = []; V, N, G4 = np.empty_like(M['V']), np.empty_like(M['N']), np.empty((len(M['V']), 4))
    for f in range(0, S.F, 3):
        rast.skin(M['V'], M['N'], M['TG'], J, W, K[f], V, N, G4); P = V[pan]; bad = np.zeros(len(P)); 
        for s in ('Left', 'Right'):
            for a, b in (('UpperLeg', 'LowerLeg'), ('LowerLeg', 'Foot')): p, q = S.X[f, SK.ix[s + a]], S.X[f, SK.ix[s + b]]; e = q - p; t = (P - p) @ e / (e @ e); r = np.linalg.norm(P - p - np.outer(np.clip(t, 0, 1), e), axis=1); h = (t > .02) & (t < 1); bad = np.maximum(bad, np.where(h, np.interp(t, T, prof[a]) - r, 0))
        worst.append(((bad > .004).mean() * 100, bad.max(), f))
    w = np.array(worst); i = w[:, 0].argmax(); print(f'{name:18s} share sunk: mean {w[:, 0].mean():.2f} % worst {w[i, 0]:.2f} % at frame {int(w[i, 2])}, deepest {w[:, 1].max():.3f} m')
