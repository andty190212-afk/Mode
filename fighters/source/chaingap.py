"""does the chain of a clip begin and end where its neighbour has it? largest distance of a visible link, before and after meet(); how far exact() moves the joints"""
import sys, numpy as np, rovan_anim as an
from skel import *
import fighter
CB = np.array(an.CB)


def world(pose):
    L, x, sc = pose; sk = an.SK; D = np.zeros((sk.n, 3, 3)); X = np.zeros((sk.n, 3))
    for i, p in enumerate(sk.par): D[i] = L[i] if p < 0 else D[p] @ L[i]; X[i] = x[i] if p < 0 else X[p] + D[p] @ x[i]
    return X, sc


P = an.POSES.load(); L = list(an.MEET) if sys.argv[1] == 'all' else sys.argv[1].split(',')
for cl in L:
    S = an.bake(cl)['S']; o = []
    for k, e in zip(an.MEET[cl], (0, S.F - 1)):
        if k is None: o.append('  -  '); continue
        X, sc = world(P[k]); v = (sc[CB] > .3) | (S.S[e, CB] > .3); d = np.linalg.norm(S.X[e, CB] - X[CB], axis=1) * v; o.append(f'{d.max():.3f}')
    print(f'{cl:18s} start {o[0]}  end {o[1]}', flush=True)
