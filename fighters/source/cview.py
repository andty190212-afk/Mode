"""clay preview of any character. usage: cview.py who cams H [hide] [out]"""
import numpy as np, sys, pickle
from PIL import Image
import rast
H0 = 1.744
CAM = dict(face=((-.28, -.95, 1.76), (0, -.02, H0), 21, .85), ff=((0, -1.0, 1.75), (0, -.02, H0), 21, .85), prof=((-1.05, -.05, 1.76), (0, .02, H0), 22, .9), fb=((.45, .95, 1.82), (0, .04, 1.72), 27, .9), q=((-1.7, -3.9, 1.55), (0, 0, .97), 27, .62), f=((0, -4.4, 1.35), (0, 0, .96), 26, .95), b=((1.3, 4.2, 1.7), (0, 0, .97), 26, .75), s=((-4.4, 0, 1.4), (0, 0, .97), 26, .62), up=((-.8, -2.1, 1.65), (0, 0, 1.40), 27, .9), ub=((.9, 2.2, 1.75), (0, 0, 1.35), 27, .9), leg=((-1.0, -2.4, .9), (0, 0, .45), 27, .7), w=((-3.2, -3.0, 1.5), (-.9, -.2, 1.1), 32, 1.0), hl=((.95, -.75, 1.75), (.70, 0, 1.46), 24, 1.2), hr=((-.95, -.75, 1.75), (-.70, 0, 1.47), 24, 1.2), bt=((-.75, -1.0, .45), (.02, -.02, .20), 27, 1.1), bt2=((.75, .9, .45), (0, 0, .20), 27, 1.1), ws=((-.45, -1.15, 1.15), (0, 0, 1.02), 26, 1.2), bk=((.35, 1.35, 1.5), (0, 0, 1.33), 26, 1.0), bl=((-2.6, -1.5, 1.9), (-1.15, -.45, 1.55), 30, 1.3), ql=((2.0, -3.8, 1.5), (0, 0, .97), 27, .8))


def scene(who, hide=(), rough=None):
    D = pickle.load(open(f'out/{who}/clay.pkl', 'rb')); r = rast.Renderer(); VV, NN, TT, MM, o = [], [], [], [], 0
    for i, (k, (V, T, N, c)) in enumerate(D.items()):
        r.material(c, (rough or {}).get(k, .55), .8 if k in ('tie', 'blade', 'chain', 'cuff', 'metal', 'gold') else 0, 0)
        if k in hide: continue
        VV.append(V); NN.append(N); TT.append(T + o); MM.append(np.full(len(T), i)); o += len(V)
    r.freeze(); return r, np.concatenate(VV), np.concatenate(NN), np.concatenate(TT).astype(np.int32), np.concatenate(MM).astype(np.int32)


if __name__ == '__main__':
    H = int(sys.argv[3]); r, V, N, T, M = scene(sys.argv[1], sys.argv[4].split(',') if len(sys.argv) > 4 else ()); z4, z2 = np.zeros((len(V), 4)), np.zeros((len(V), 2)); ims = []
    for c in sys.argv[2].split(','): p, q, fov, asp = CAM[c]; ims.append(r.draw(V, N, z4, z2, T, M, p, q, int(H * asp), H, fov, 2, kc=(1.55, 1.48, 1.38), amb=((.11, .11, .12), (.28, .30, .34))))
    Image.fromarray(np.concatenate(ims, 1)).save(sys.argv[5] if len(sys.argv) > 5 else 'p.png'); print(len(T), 'triangles')
