"""close views of closed hands. usage: fistview.py out who:clip:frame:side ..."""
import numpy as np, sys, importlib
from concurrent.futures import ProcessPoolExecutor
from PIL import Image
from skel import *


def one(a):
    from multi import load
    from sheet import draw
    who, clip, f, sd = a.split(':'); f = int(f); an, M, J, W, rn, CM = load(who, 2048); IX = an.IX; m = 1 if sd == 'Left' else -1; S = an.bake(clip)['S']; h = IX[sd + 'Hand']; X = S.X[f, h]; D = S.D[f, h]; fd, pl, th = D @ v3(m, 0, 0), D @ v3(0, 0, -1), D @ v3(0, -1, 0); c = X + fd * .07 + pl * .02; row = []
    for d in (fd * .3 + pl + th * .5, th + fd * .5 - pl * .1, -pl + th * .5, -th + fd * .3, fd + pl * .5 + th * .2):
        d = nrm(d); row.append(draw(rn, M, J, W, S, f, (tuple(c + d * .55), tuple(c), 30), 420, kc=(2.3, 2.2, 2.05), amb=((.24, .24, .25), (.45, .48, .52)), sres=1024, asp=1.))
    return np.concatenate(row, 1)


if __name__ == '__main__':
    with ProcessPoolExecutor(4) as ex: Image.fromarray(np.concatenate(list(ex.map(one, sys.argv[2:])), 0)).save(sys.argv[1])
