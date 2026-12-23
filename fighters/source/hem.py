import numpy as np, sys, apo_anim as an
from skel import *
np.set_printoptions(precision=2, suppress=True, linewidth=230)
b = an.bake(sys.argv[1]); S = b['S']; SK, IX = an.SK, an.IX
def tail(b): i = IX[b]; return S.X[:, i] + mv(S.D[:, i], SK.tail[i] - SK.P[i])
P = np.stack([np.stack([tail(f'Coat{h}{j}_{k}') for k in (3, 5)], 1) for h in 'AB' for j in range(1, 7)], 1); v = np.linalg.norm(np.diff(P, axis=0), axis=-1) * 60; a = np.linalg.norm(np.diff(P, 2, axis=0), axis=-1)
t0, t1 = float(sys.argv[2]), float(sys.argv[3])
for f in range(int(t0 * 60), min(int(t1 * 60), len(v)), int(sys.argv[4])): print('%.2f' % (f / 60), 'hem z A', P[f, :6, 1, 2], 'B', P[f, 6:, 1, 2], '| speed', v[f, :, 1].round(1))
print('largest speed of hem', v[int(t0 * 60):int(t1 * 60), :, 1].max(0).round(1), 'jump', a[int(t0 * 60):int(t1 * 60)].max().round(3))
