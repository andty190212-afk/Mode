"""close clay view with a tight shadow map. usage: fview.py who cams H cx,cy,cz ext [hide] [out]"""
import sys, numpy as np
from PIL import Image
from cview import scene, CAM
who, cams, H, c, e = sys.argv[1], sys.argv[2], int(sys.argv[3]), [float(x) for x in sys.argv[4].split(',')], float(sys.argv[5])
r, V, N, T, M = scene(who, sys.argv[6].split(',') if len(sys.argv) > 6 else ()); z4, z2 = np.zeros((len(V), 4)), np.zeros((len(V), 2)); ims = []
for k in cams.split(','): p, q, fov, asp = CAM[k]; ims.append(r.draw(V, N, z4, z2, T, M, p, q, int(H * asp), H, fov, 2, kc=(1.55, 1.48, 1.38), amb=((.11, .11, .12), (.28, .30, .34)), sres=2048, ext=e, center=c))
Image.fromarray(np.concatenate(ims, 1)).save(sys.argv[7] if len(sys.argv) > 7 else 'p.png')
