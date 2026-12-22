"""one clip, several cameras, chosen frames; quick look. usage: multi.py who clip cams frames size out"""
import sys, importlib, numpy as np
from PIL import Image, ImageDraw
import asm
from sheet import CAMS, draw
_c = {}


def load(who, tex, mode=''):
    if (who, mode) not in _c: am = importlib.import_module(who + '_asm'); M = am.assemble(); d = np.load(f'out/{getattr(am, "DIR", who)}/rig.npz'); _c[who, mode] = (importlib.import_module(who + '_anim'), M, d['J'], d['W'], asm.viewer(M, getattr(am, 'TEX', f'out/{who}'), tex, am.EMIS, metal=am.METAL, **(dict(mode=mode) if mode else {})), getattr(am, 'CAMS', CAMS))
    return _c[who, mode]


def sheet(who, clip, cams, fr, sz, out, tex=1024, asp=1.15, sres=1024):
    an, M, J, W, rn, CM = load(who, tex); S = an.bake(clip)['S']; rows = []
    if isinstance(fr, int): fr = np.linspace(0, S.F - 1, fr).round().astype(int)
    for c in cams:
        ims = []
        for f in fr: im = Image.fromarray(draw(rn, M, J, W, S, min(f, S.F - 1), CM[c], sz, kc=(2.3, 2.2, 2.05), amb=((.14, .14, .15), (.40, .43, .48)), sres=sres, asp=asp)); ImageDraw.Draw(im).text((4, 2), f'{clip} {f}', fill=(255, 220, 90)); ims.append(np.asarray(im))
        rows.append(np.concatenate(ims, 1))
    Image.fromarray(np.concatenate(rows, 0)).save(out)


if __name__ == '__main__':
    a = sys.argv; fr = [int(x) for x in a[4].split(',')]; sheet(a[1], a[2], a[3], fr if len(fr) > 1 else fr[0], int(a[5]), a[6])
