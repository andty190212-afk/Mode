import numpy as np, rovan_anim as an
from skel import *
np.set_printoptions(precision=0, suppress=True, linewidth=250)
C = an.bake('Combo_Full')['S']; T = np.array(an.SK.tail)
for n in (1, 2, 3, 4):
    S = an.bake(f'Combo_{n}_Recover')['S']; e = int(round(an.C_END[n - 1] * an.FPS)); print('Combo', n, S.F)
    for b in ('Hips', 'Head', 'Scythe', 'LeftHand', 'RightHand', 'LeftFoot', 'RightFoot'):
        i = an.IX[b]; u = T[i] - an.SK.P[i]; X = lambda Q: Q.X[:, i] + mv(Q.D[:, i], u * (0. if b == 'Scythe' else 1.)); a, c = X(C)[e - 4:e + 1] * 1000, X(S) * 1000; print(f'  {b:10s} strike', np.linalg.norm(np.diff(a, axis=0), axis=1), ' recover', np.linalg.norm(np.diff(c, axis=0), axis=1))
