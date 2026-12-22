"""clay / flat colour preview of Orrik, spider form. usage: orrik_view.py cams H [hide,parts]"""
import numpy as np, sys, pickle, time
from PIL import Image
import rast, orrik_model as G
ROUGH = dict(femur=.45, tibia=.45, claw=.3, joint=.7, thorax=.45, sac=.18, cage=.5, chest=.75, coat=.85, collar=.85, tails=.85, sleeve=.85, forearm=.7, bracer=.45, pauldron=.4, hand=.55, mask=.45, lens=.15, rim=.3, fang=.35, fang2=.35, quills=.5, palps=.5, belt=.6, glass=.12, cap=.3, strips=.85)
CAM = dict(q=((-9.0, -10.5, 4.6), (0, .5, 1.8), 27, 1.15), f=((0, -14, 3.0), (0, 0, 1.8), 25, 1.15), b=((3.5, 14.5, 5.2), (0, .6, 1.8), 26, 1.15), s=((-14, .6, 2.8), (0, .7, 1.8), 27, 1.15), up=((-2.6, -6.2, 3.6), (0, -.75, 2.72), 27, 1.1), face=((-1.3, -4.6, 3.35), (0, -1.12, 3.16), 15, 1.1), prof=((-4.4, -1.5, 3.3), (0, -1.1, 3.12), 17, 1.1), leg=((-5.0, -6.2, 2.4), (-1.3, -.9, 1.2), 27, 1.0), ab=((-5.5, 6.8, 4.2), (0, 2.0, 1.95), 27, 1.1), hand=((2.6, -4.6, 4.4), (1.55, -.72, 2.7), 17, 1.1), t=((0, -1, 17), (0, .5, 1), 26, 1.0))


def scene(hide=()):
    D = pickle.load(open('out/orrik/clay.pkl', 'rb')); r = rast.Renderer(); VV, NN, TT, MM, o = [], [], [], [], 0
    for i, (k, (V, T, N, c)) in enumerate(D.items()):
        r.material(c, ROUGH.get(k, .5), .75 if k in ('rim', 'cap') else 0, dict(lens=1.1, sac=.35, glass=.5).get(k, 0))
        if k in hide: continue
        for sd, j in (G.LEGS if k in ('femur', 'tibia', 'claw', 'joint') else ((None, 0),)):
            v, n, t = V, N, T
            if sd: f, g = G.leg_frame(sd, j); v, n = f(V), g(N); t = T[:, ::-1] if sd == 'R' else T
            VV.append(v); NN.append(n); TT.append(t + o); MM.append(np.full(len(t), i)); o += len(v)
    r.freeze(); return r, np.concatenate(VV), np.concatenate(NN), np.concatenate(TT).astype(np.int32), np.concatenate(MM).astype(np.int32)


if __name__ == '__main__':
    H = int(sys.argv[2]); r, V, N, T, M = scene(sys.argv[3].split(',') if len(sys.argv) > 3 else ()); z4, z2 = np.zeros((len(V), 4)), np.zeros((len(V), 2)); ims = []
    for c in sys.argv[1].split(','): p, q, fov, asp = CAM[c]; ims.append(r.draw(V, N, z4, z2, T, M, p, q, int(H * asp), H, fov, 2, kc=(2.1, 2.0, 1.85), amb=((.12, .12, .13), (.34, .37, .42))))
    Image.fromarray(np.concatenate(ims, 1)).save('p.png'); print(len(T), 'triangles')
