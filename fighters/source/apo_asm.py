"""puts the human Orrik together from the painted pieces. usage: apo_asm.py SIZE cams H [out]"""
import numpy as np, pickle, sys
from PIL import Image
import asm, apo_model as G
EMIS, METAL = dict(glow=.9, caneglow=.9), {}
CLOTH = ('vest', 'coat', 'sleeve', 'mantle', 'trouser', 'boot', 'belt', 'panels')
GROUP = lambda k: 'clothes' if k in CLOTH else 'cane' if k in ('cane', 'canebrass') else 'caneglow' if k == 'knob' else 'glow' if k in ('lens', 'gem', 'glass', 'bottles', 'flask') else 'body'


def assemble(path='out/apo/geo.pkl'):
    P = pickle.load(open(path, 'rb')); L = []
    for k, p in P.items():
        m = p['mirror']; asm.add(L, p, p['V'], p['N'], p['TG'], k + ('_L' if m else ''), mat=GROUP(k))
        if m: V, N, TG = asm.mirrored(p); asm.add(L, p, V, N, TG, k + '_R', True, mat=GROUP(k))
    M = asm.merge(L); x = abs(M['V'][:, 0]) - G.JT['Hand'][0]; m = np.isin(M['label'], ('hand_L', 'hand_R')); c = np.array([.0177, 1.640]); r = M['V'][:, 1:] - c; d = np.linalg.norm(r, axis=1); u = np.clip((.016 - x) / .017, 0, 1); k = np.where(m, .0058 * u * u * (3 - 2 * u), 0)                       # the hand slips under the bandage at the wrist
    M['V'] = np.array(M['V']); M['V'][:, 1:] = c + r * (1 - k / np.maximum(d, 1e-6))[:, None]; return M


CAMS = dict(f=((0, -5.4, 1.5), (0, 0, 1.06), 27), q=((-3.5, -4.3, 1.75), (0, 0, 1.06), 27), l=((3.5, -4.3, 1.75), (0, 0, 1.06), 27), s=((-5.4, 0, 1.4), (0, 0, 1.06), 27), r=((5.4, 0, 1.4), (0, 0, 1.06), 27), b=((1.6, 5.2, 1.9), (0, 0, 1.06), 27), h=((-1.35, -2.9, 1.95), (0, 0, 1.62), 24), t=((0, -.9, 6.6), (0, 0, .9), 27), k=((-1.5, -1.5, 1.35), (-.28, -.2, 1.06), 20), g=((.9, -1.9, 1.55), (.06, -.2, 1.28), 20), e=((-1.6, -2.3, .55), (0, -.05, .30), 24), Q=((-4.2, -5.6, 2.0), (0, -.1, 1.08), 29), S=((-7.0, 0, 1.6), (0, -.1, 1.08), 29), L=((4.2, -5.6, 2.0), (0, -.1, 1.08), 29), F=((0, -7.0, 1.7), (0, 0, 1.08), 29), B=((2.6, 6.4, 2.4), (0, 0, 1.08), 29), T=((0, -.6, 8.6), (0, -.1, .8), 29), KS=((-2.6, -.2, 1.15), (-.28, -.2, 1.06), 20))
FILE = dict(name='Orrik', scale=1., rename=dict(Block_Loop='Block_Hold'), nodes=dict(Body=('body',), Clothes=('clothes',), Glow=('glow',), Cane=('cane',), Cane_Glow=('caneglow',)), mats=dict(Body=dict(atlas='A'), Clothes=dict(atlas='B'), Glow=dict(atlas='A', emis=1.6), Cane=dict(atlas='A'), Cane_Glow=dict(atlas='A', emis=1.6)))


if __name__ == '__main__':
    from aview import CAM
    size = int(sys.argv[1]); H = int(sys.argv[3]); M = assemble(); r, mt = asm.viewer(M, 'out/apo', size, EMIS, metal=METAL); ims = []
    for c in sys.argv[2].split(','): p, q, fov, asp = CAM[c]; near = np.linalg.norm(np.array(p) - q) < 1.9; ims.append(r.draw(M['V'], M['N'], M['TG'], M['UV'], M['T'].astype(np.int32), mt, p, q, int(H * asp), H, fov, 2, kc=(2.3, 2.2, 2.05), amb=((.14, .14, .15), (.40, .43, .48)), sres=2048, **(dict(ext=.42, center=tuple(q)) if near else dict(ext=1.25, center=(-.1, 0, 1.0)))))
    Image.fromarray(np.concatenate(ims, 1)).save(sys.argv[4] if len(sys.argv) > 4 else 'p.png')
