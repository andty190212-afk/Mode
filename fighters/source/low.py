"""lowest point of every part over a clip and where the weapon is at a moment. usage: low.py who clip [time ...]"""
import sys, importlib, numpy as np, rast
who, clip = sys.argv[1:3]; an = importlib.import_module(who + '_anim'); am = importlib.import_module(who + '_asm'); M = am.assemble(); d = np.load(f'out/{who}/rig.npz'); J, W = d['J'], d['W']; lab = M['label']; b = an.bake(clip); S = b['S']; K = S.skin(); V, N, G4 = np.empty_like(M['V']), np.empty_like(M['N']), np.empty((len(M['V']), 4)); lo = {}
g = {k: np.where(lab == k)[0] for k in sorted(set(lab)) if not k.startswith('link')}
for f in range(0, S.F, 2):
    rast.skin(M['V'], M['N'], M['TG'], J, W, K[f], V, N, G4)
    for k, i in g.items(): z = V[i, 2].min(); lo[k] = min(lo.get(k, (9, 0)), (round(float(z), 3), round(f / an.FPS, 2)))
print({k: v for k, v in lo.items() if v[0] < .03})
for x in sys.argv[3:]:
    f = int(float(x) * an.FPS); rast.skin(M['V'], M['N'], M['TG'], J, W, K[f], V, N, G4); i = g['blade'] if 'blade' in g else g['cane']; print(x, 'blade lowest', V[i][V[i, 2].argmin()].round(3), 'grip', S.weapon[0][f].round(3), 'shaft', S.weapon[1][f, :, 2].round(3))
