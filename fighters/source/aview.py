"""clay preview of the human Orrik. usage: aview.py cams H [hide] [out]"""
import numpy as np, sys
from PIL import Image
import cview
CAM = dict(face=((-.42, -1.35, 1.98), (0, -.06, 1.93), 23, .9), ff=((0, -1.5, 1.96), (0, -.05, 1.93), 22, .85), prof=((-1.5, -.10, 1.95), (0, -.05, 1.92), 23, 1.), fb=((.7, 1.4, 2.05), (0, .03, 1.90), 26, .95), q=((-1.9, -4.5, 1.75), (0, 0, 1.08), 29, .62), f=((0, -4.9, 1.5), (0, 0, 1.08), 28, .95), b=((1.4, 4.7, 1.9), (0, 0, 1.08), 29, .75), s=((-4.9, 0, 1.6), (0, 0, 1.08), 28, .62), up=((-.9, -2.3, 1.85), (0, 0, 1.58), 28, .95), ub=((1.0, 2.4, 1.95), (0, 0, 1.55), 28, .95), us=((-2.6, -.2, 1.75), (0, 0, 1.60), 26, .9), mid=((-.8, -2.2, 1.35), (0, 0, 1.25), 26, .8), leg=((-1.1, -2.6, 1.0), (0, 0, .5), 28, .7), hd=((1.05, -.95, 2.05), (.85, 0, 1.64), 22, 1.1), cane=((-1.9, -1.9, 1.3), (-1.10, .05, .75), 34, .5), ct=((-1.5, -.75, 1.25), (-1.10, .05, 1.02), 22, .7), fl=((1.3, 1.6, 1.25), (.14, .12, 1.08), 20, .9), ln=((-.35, -.55, 2.0), (-.05, -.09, 1.95), 20, 1.1))
if __name__ == '__main__':
    H = int(sys.argv[2]); r, V, N, T, M = cview.scene('apo', sys.argv[3].split(',') if len(sys.argv) > 3 else ()); z4, z2 = np.zeros((len(V), 4)), np.zeros((len(V), 2)); ims = []
    for c in sys.argv[1].split(','): p, q, fov, asp = CAM[c]; ims.append(r.draw(V, N, z4, z2, T, M, p, q, int(H * asp), H, fov, 2, kc=(1.55, 1.48, 1.38), amb=((.11, .11, .12), (.28, .30, .34))))
    Image.fromarray(np.concatenate(ims, 1)).save(sys.argv[4] if len(sys.argv) > 4 else 'p.png'); print(len(T), 'triangles')
