"""frames from any camera. usage: near.py who out H aspect "clip:frame:ex,ey,ez:tx,ty,tz:fov" ... (cols from env COLS)"""
import numpy as np, sys, os
from concurrent.futures import ProcessPoolExecutor
from PIL import Image


def one(a):
    from multi import load
    from sheet import draw
    who, H, asp, spec = a; clip, f, e, t, fov = spec.split(':'); an, M, J, W, rn, CM = load(who, 2048); S = an.bake(clip)['S']; return draw(rn, M, J, W, S, int(f), (tuple(map(float, e.split(','))), tuple(map(float, t.split(','))), float(fov)), H, kc=(2.3, 2.2, 2.05), amb=((.24, .24, .25), (.45, .48, .52)), sres=1024, asp=asp)


if __name__ == '__main__':
    who, out, H, asp = sys.argv[1:5]; H, asp = int(H), float(asp); L = sys.argv[5:]; n = int(os.environ.get('COLS', 4))
    with ProcessPoolExecutor(4) as ex: im = list(ex.map(one, [(who, H, asp, a) for a in L]))
    while len(im) % n: im.append(np.zeros_like(im[0]))
    Image.fromarray(np.concatenate([np.concatenate(im[i:i + n], 1) for i in range(0, len(im), n)], 0)).save(out)
