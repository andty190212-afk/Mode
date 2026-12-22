"""puts Orrik together from the painted pieces. usage: orrik_asm.py SIZE cams H"""
import numpy as np, pickle, sys
from PIL import Image
import asm, orrik_model as G
LEGS = [('L', i) for i in range(4)] + [('R', i) for i in range(4)]; LEGP = ('femur', 'tibia', 'claw', 'joint')
EMIS = dict(glow=.9, venom=.32); METAL = dict(brass=.9)


def assemble(path='out/orrik/geo.pkl'):
    P = pickle.load(open(path, 'rb')); L = []
    for k in LEGP:
        p = P[k]
        for sd, i in LEGS:
            f, g = G.leg_frame(sd, i); r = sd == 'R'; asm.add(L, p, f(p['V']), g(p['N']), np.column_stack([g(p['TG'][:, :3]), p['TG'][:, 3] * (-1 if r else 1)]), f'{k}_{sd}{i + 1}', r)
    for k, p in P.items():
        if k in LEGP: continue
        asm.add(L, p, p['V'], p['N'], p['TG'], k + ('_L' if p['mirror'] else ''))
        if p['mirror']: V, N, TG = asm.mirrored(p); asm.add(L, p, V, N, TG, k + '_R', True)
    return asm.merge(L)


# materials of the game file: mesh node, texture set, emission
FILE = dict(name='Orrik_Spider', scale=1.3, nodes=dict(Body=('shell',), Venom=('venom',), Upper=('man', 'brass'), Glow=('glow',)), mats=dict(Body=dict(atlas='A'), Venom=dict(atlas='A', emis=.55), Upper=dict(atlas='B'), Glow=dict(atlas='B', emis=1.6)))


if __name__ == '__main__':
    from orrik_view import CAM
    size = int(sys.argv[1]); H = int(sys.argv[3]); M = assemble(); r, mt = asm.viewer(M, 'out/orrik', size, EMIS, metal=METAL); ims = []
    for c in sys.argv[2].split(','): p, q, fov, asp = CAM[c]; ims.append(r.draw(M['V'], M['N'], M['TG'], M['UV'], M['T'].astype(np.int32), mt, p, q, int(H * asp), H, fov, 2, kc=(2.3, 2.2, 2.05), amb=((.14, .14, .15), (.40, .43, .48))))
    Image.fromarray(np.concatenate(ims, 1)).save(sys.argv[4] if len(sys.argv) > 4 else 'p.png')
