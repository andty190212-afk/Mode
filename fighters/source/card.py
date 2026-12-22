"""a row of large single frames. usage: card.py who out H tex "Clip:cam:time[:aspect]" ..."""
import sys, numpy as np
from PIL import Image
from multi import load
from sheet import draw
import rv
who, out, H, tex = sys.argv[1], sys.argv[2], int(sys.argv[3]), int(sys.argv[4]); ims = []
for a in sys.argv[5:]:
    q = a.split(':'); asp = float(q[3]) if len(q) > 3 else .7; an, M, J, W, rn, CM = load(who, tex, 'R' if q[0].startswith('Ritual') and who == 'rovan' else ''); S = an.bake(q[0])['S']; f = min(int(round(float(q[2]) * an.FPS)), S.F - 1); cam = CM[q[1]] if q[1] in CM else rv.follow(q[1], S, f, an.IX)
    ims.append(draw(rn, M, J, W, S, f, cam, H, kc=(2.3, 2.2, 2.05), amb=((.14, .14, .15), (.40, .43, .48)), sres=2048, asp=asp))
Image.fromarray(np.concatenate(ims, 1)).save(out)
