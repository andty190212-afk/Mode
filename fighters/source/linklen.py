"""how far the links of the chain are from their true length and how they jump. usage: linklen.py clips|all"""
import sys, numpy as np, rovan_anim as an
from skel import *
from multiprocessing import Pool
G = an.G


def one(cl):
    S = an.bake(cl)['S']; ch = an.CB[::-1]; s = S.S[:, ch]; T = np.stack([S.X[:, i] + mv(S.D[:, i], an.SK.tail[i] - an.SK.P[i]) * s[:, j:j + 1] for j, i in enumerate(ch)], 1); O = S.X[:, ch]; full = s > .999; gap = np.linalg.norm(T[:, 1:] - O[:, :-1], axis=2) * (s[:, 1:] > .01)                   # tail of the next link up against the start of this one
    sc, la = an.IX['Scythe'], an.IX['LeftLowerArm']; ring = S.X[:, sc] + S.D[:, sc][..., 2] * an.RING; g0 = np.linalg.norm(T[:, 0] - ring, axis=1); a = np.linalg.norm(np.diff(O, 2, axis=0), axis=2) * (s[1:-1] > .3); f = np.unravel_index(a.argmax(), a.shape); part = ((s > .0015) & (s < .999)).sum(1)
    h = np.unravel_index(gap.argmax(), gap.shape); return f'{cl:18s} gap between links {gap.max() * 1000:5.1f} mm @{h[0] / an.FPS:.2f}   ring {g0.max() * 1000:5.1f} mm @{g0.argmax() / an.FPS:.2f}   short links at once {part.max()}   change of speed {a.max():.3f} (link {f[1]} @{(f[0] + 1) / an.FPS:.2f})'


if __name__ == '__main__':
    with Pool(2) as p:
        for r in p.imap(one, list(an.CLIPS) if sys.argv[1] == 'all' else sys.argv[1].split(',')): print(r, flush=True)
