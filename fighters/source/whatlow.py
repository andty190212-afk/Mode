"""which part of the mesh is under the ground. usage: whatlow.py who clip [step]"""
import sys, importlib, numpy as np, collections
who, clip = sys.argv[1:3]; st = int(sys.argv[3]) if len(sys.argv) > 3 else 6; an = importlib.import_module(who + '_anim'); am = importlib.import_module(who + '_asm'); M = am.assemble(); d = np.load(f'out/{getattr(am, "DIR", who)}/rig.npz'); J, W = d['J'], d['W']; S = an.bake(clip)['S']; K = S.skin(); lab = np.array([str(x) for x in M['label']]); sk = an.SK
for f in range(0, S.F, st):
    V = np.einsum('vi,virc,vc->vr', W, K[f][J][..., :3], M['V']) + np.einsum('vi,vir->vr', W, K[f][J][..., 3]); m = V[:, 2] < -.012
    if m.any():
        o = []
        for l in sorted(set(lab[m])): q = m & (lab == l); k = np.where(q)[0][V[q, 2].argmin()]; o.append(f'{l} {q.sum()} {V[q, 2].min():.3f} {sk.names[J[k, 0]]}')
        print(f, '; '.join(o)[:260])
