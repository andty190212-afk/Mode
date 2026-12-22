"""many clips on one sheet: a row per clip. usage: overview.py who clips cam nframes size tex"""
import sys, importlib, numpy as np
from PIL import Image, ImageDraw
import asm
from sheet import CAMS, draw
who, clips, cam, n, sz, tex = sys.argv[1], sys.argv[2].split(','), sys.argv[3], int(sys.argv[4]), int(sys.argv[5]), sys.argv[6]; an = importlib.import_module(who + '_anim'); am = importlib.import_module(who + '_asm'); M = am.assemble(); d = np.load(f'out/{who}/rig.npz'); J, W = d['J'], d['W']; rn = asm.viewer(M, f'out/{who}', tex, am.EMIS, metal=am.METAL); rows = []
for c in clips:
    S = an.bake(c)['S']; ims = []
    for f in np.linspace(0, S.F - 1, n).round().astype(int): im = Image.fromarray(draw(rn, M, J, W, S, f, CAMS[cam], sz, kc=(2.3, 2.2, 2.05), amb=((.14, .14, .15), (.40, .43, .48)), sres=1024)); ImageDraw.Draw(im).text((4, 2), f'{c} {f}', fill=(255, 220, 90)); ims.append(np.asarray(im))
    rows.append(np.concatenate(ims, 1))
Image.fromarray(np.concatenate(rows, 0)).save(sys.argv[7] if len(sys.argv) > 7 else 'p.png')
