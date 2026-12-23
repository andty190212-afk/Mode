"""how the scythe moves: turn per frame (degrees) and steps of its head, middle and butt (mm) round the strongest change. usage: scysteps.py clip|all [n]"""
import sys, numpy as np, rovan_anim as an
from skel import *
np.set_printoptions(precision=0, suppress=True, linewidth=250); L = list(an.CLIPS) if sys.argv[1] == 'all' else sys.argv[1].split(',')
for cl in L:
    S = an.bake(cl)['S']; X, R = S.weapon; w = np.degrees(rlog(T_(R[:-1]) @ R[1:])); v = np.linalg.norm(w, axis=1); P = [X + R[..., 2] * z for z in (an.TOPZ, 0., an.RING)]; s = [np.linalg.norm(np.diff(p, axis=0), axis=1) * 1000 for p in P]; e = np.linalg.norm(w[1:-1] - .5 * (w[:-2] + w[2:]), axis=1); k = e.argmax() + 1; f = np.arange(max(0, k - 7), min(len(v), k + 8)); print(f'{cl:18s} worst {e.max():.0f} deg off the mean of its neighbours @{k / an.FPS:.2f}')
    if len(L) < 6: print('  frame ', f); print('  turn  ', v[f]); [print(f'  {n:6s}', q[f]) for n, q in zip(('head', 'middle', 'butt'), s)]
