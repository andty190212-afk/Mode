"""Rovan's head close up in both forms. usage: facecheck.py out H texsize clip frame"""
import sys, numpy as np, importlib
from PIL import Image
import asm, rovan_anim as an, rovan_asm as A, rast
from sheet import draw
out, H, tex, clip, fr = sys.argv[1], int(sys.argv[2]), int(sys.argv[3]), sys.argv[4], int(sys.argv[5]); M = A.assemble(); d = np.load('out/rovan/rig.npz'); J, W = d['J'], d['W']; S = an.bake(clip)['S']; h = S.X[fr, an.IX['Head']]; R = S.D[fr, an.IX['Head']]; ims = []
for mode in ('', 'R'):
    rn = asm.viewer(M, 'out/rovan', tex, A.EMIS, metal=A.METAL, mode=mode); row = []
    for e in ((-1.1, -1.5, .15), (0., -1.9, .1), (1.1, -1.5, .15)): row.append(draw(rn, M, J, W, S, fr, (tuple(h + R @ np.array(e)), tuple(h + R @ np.array((0, -.03, .10))), 9.), H, kc=(2.3, 2.2, 2.05), amb=((.24, .24, .25), (.45, .48, .52)), sres=2048, asp=1.))
    ims.append(np.concatenate(row, 1))
Image.fromarray(np.concatenate(ims, 0)).save(out)
