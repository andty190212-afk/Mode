"""puts Rovan together from the painted pieces. usage: rovan_asm.py SIZE cams H [out] [R]"""
import numpy as np, pickle, sys, os
from PIL import Image
import asm, rovan_model as G
from seam import armhole, cut, stump, ss_
INSET = .022; SEAM = .200; EMIS, METAL = {}, dict(gold=.9, steel=.9); MODE = ''
CLOTH = ('tie', 'tank', 'coat', 'collar', 'sleeve', 'guard', 'sash', 'emblem', 'cuff', 'trouser', 'boot', 'panels', 'sashends'); SCY = ('blade', 'pole', 'metal')
GROUP = lambda k: 'chain' if k == 'link' else 'scythe' if k in SCY else 'clothes' if k in CLOTH else 'body'


def assemble(path='out/rovan/geo.pkl', chain=None, links=True):
    """chain: list of (rotation, position) for every link, else the links lie in the rest pose of the rig"""
    P = pickle.load(open(path, 'rb')); L = []
    if os.path.exists('out/rovan/bangs_fit.npz'): P['bangs'] = dict(P['bangs'], **np.load('out/rovan/bangs_fit.npz'))       # the loose locks grow out of the hair and stay clear of the skin (bangfit.py)
    for k, p in P.items():
        if k == 'link':
            if not links: continue
            for i, (R, x) in enumerate(chain if chain is not None else G.chain_rest()): asm.add(L, p, p['V'] @ R.T + x, p['N'] @ R.T, np.column_stack([p['TG'][:, :3] @ R.T, p['TG'][:, 3]]), f'link_{i}', mat='chain')
            continue
        m = p['mirror']
        if m != 'R': asm.add(L, p, p['V'], p['N'], p['TG'], k + ('_L' if m else ''), mat=GROUP(k))
        if m: V, N, TG = asm.mirrored(p); asm.add(L, p, V, N, TG, k + '_R', True, mat=GROUP(k))
    L = armhole(L, 'coat', 'sleeve', G.S0, SEAM); L = [stump(q, .2085, ((.196, .018, 1.480, 1.), (.182, .018, 1.480, 1.), (.166, .017, 1.478, 1.), (.150, .014, 1.474, .98), (.115, .008, 1.464, .94), (.070, .000, 1.450, .86)), -1) if q['label'] == 'arm_R' else q for q in L]; L = armhole(L, 'torso', 'arm_R', G.S0, SEAM + .005, side=-1, under=.046, lining=(9., 0.), where=lambda X: np.maximum(ss_(.006, -.008, X[:, 1]), ss_(1.487, 1.501, X[:, 2]))); y0, z0 = G.S0[1:]
    for i, q in enumerate(L):                                                                     # the undershirt ends in a clean line under the bare arm
        if q['label'] == 'tank': X = q['V'][q['T']].mean(1); q = dict(q, T=q['T'][~((X[:, 0] < -.195) & (np.hypot(X[:, 1] - y0, X[:, 2] - z0) < .085))]); L[i] = cut(q, lambda X: np.where(X[:, 0] < -.08, X[:, 1] - .030, -1.))
        if q['label'] == 'torso': L[i] = cut(q, lambda X: np.where(X[:, 0] < -.08, np.minimum(X[:, 1] - .010, 1.482 - X[:, 2]), X[:, 0] - .145))
    if os.path.exists('out/rovan/tank_back.npz'): b = dict(np.load('out/rovan/tank_back.npz')); L.append(dict(b, label='tank', atlas='B', mat='clothes', src=np.arange(len(b['V']))))      # the shirt goes on behind the arm (tankback.py)
    M = asm.merge(L); m = M['label'] == 'trouser'; z = M['V'][m, 2]; u = np.clip((z - .755) / .095, 0, 1); M['V'][m] = M['V'][m] - M['N'][m] * (INSET * u * u * (3 - 2 * u))[:, None]; m = M['label'] == 'panels'; X = M['V'][m]; u = np.clip((X[:, 2] - .984) / .016, 0, 1); o = (X - (0, .013, 0)) * (1, 1, 0); M['V'][m] = X - o / np.linalg.norm(o, axis=1)[:, None] * (.006 * u)[:, None]      # the trousers are slimmer where the coat always covers them, so a raised thigh does not come through
    m = np.where(M['label'] == 'coat')[0]; X = M['V'][m]; c = np.stack([0 * X[:, 0], .02 + 0 * X[:, 0], np.minimum(X[:, 2], 1.40)], 1); d = X - c; side = (d * M['N'][m]).sum(1) / np.linalg.norm(d, axis=1); r = np.linalg.norm(np.abs(X * (1, 0, 0)) + X * (0, 1, 1) - (.165, .02, 1.42), axis=1); M['V'][m] = X + M['N'][m] * (.0045 * ss_(-.10, -.60, side) * ss_(.20, .14, r))[:, None]; return M      # round the arms the lining keeps a little more room, there the cloth is bent most


CAMS = dict(XM=((-8.0, -4.6, 2.7), (0, -2.05, .95), 37), XT=((0, -2.35, 11.5), (0, -2.1, .5), 40), XB=((2.6, 5.4, 2.8), (0, -1.35, .8), 38), YT=((0, -.4, 11.5), (0, -.2, .5), 37), QM=((-4.2, -5.6, 2.1), (0, -.15, 1.16), 28.5), FM=((0, -7.0, 1.7), (0, 0, 1.12), 28), X=((-7.6, -4.4, 2.6), (0, -1.7, .95), 34), Y=((-5.6, -7.6, 3.4), (0, -.1, .95), 36), Q=((-4.2, -5.6, 2.1), (0, -.15, 1.05), 32), L=((4.2, -5.6, 2.1), (0, -.15, 1.05), 32), S=((-7.0, -.3, 1.6), (0, -.3, 1.05), 32), F=((0, -7.0, 1.7), (0, 0, 1.05), 32), B=((2.4, 6.6, 2.3), (0, 0, 1.05), 32), T=((0, -.8, 8), (0, -.1, .5), 34), f=((0, -5.2, 1.5), (0, 0, 1.0), 27), q=((-3.2, -4.1, 1.7), (0, 0, 1.0), 27), l=((3.2, -4.1, 1.7), (0, 0, 1.0), 27), s=((-5.2, 0, 1.4), (0, 0, 1.0), 27), r=((5.2, 0, 1.4), (0, 0, 1.0), 27), b=((1.6, 5.0, 1.9), (0, 0, 1.0), 27), h=((-.55, -2.0, 1.75), (0, 0, 1.45), 30), t=((0, -.6, 7), (0, 0, .5), 30), k=((-1.6, -2.2, .9), (0, 0, .55), 32), g=((-1.2, -1.5, 1.6), (-.15, -.1, 1.30), 30), e=((1.5, -1.6, 1.4), (.2, -.1, 1.15), 32))
FILE = dict(name='Rovan', scale=1., rename=dict(Block_Loop='Block_Hold'), forms=dict(R=dict(name='Rovan_Ritual', glow=1.6)), nodes=dict(Body=('body',), Clothes=('clothes',), Scythe=('scythe',), Chain=('chain',)), mats=dict(Body=dict(atlas='A'), Clothes=dict(atlas='B'), Scythe=dict(atlas='B'), Chain=dict(atlas='B')))


if __name__ == '__main__':
    from cview import CAM
    size = int(sys.argv[1]); H = int(sys.argv[3]); M = assemble(); r, mt = asm.viewer(M, 'out/rovan', size, mode=sys.argv[5] if len(sys.argv) > 5 else ''); ims = []
    for c in sys.argv[2].split(','): p, q, fov, asp = CAM[c]; near = c in ('face', 'ff', 'prof', 'fb'); ims.append(r.draw(M['V'], M['N'], M['TG'], M['UV'], M['T'].astype(np.int32), mt, p, q, int(H * asp), H, fov, 2, kc=(2.3, 2.2, 2.05), amb=((.14, .14, .15), (.40, .43, .48)), sres=2048, **(dict(ext=.26, center=(0, 0, 1.72)) if near else dict(ext=1.15, center=(-.1, 0, .95)))))
    Image.fromarray(np.concatenate(ims, 1)).save(sys.argv[4] if len(sys.argv) > 4 else 'p.png')
