"""does long hair pass through the body? depth of the chain of the pony tail (and of its mesh) inside trunk and head. usage: hairin.py who clips|all [prefix]"""
import sys, importlib, numpy as np
from multiprocessing import Pool
import audit
from skel import *


def one(a):
    who, clip, pre = a; an = importlib.import_module(who + '_anim'); S = an.bake(clip)['S']; sk = an.SK; A = getattr(an, 'AUDIT', {}); M, J, W = CTX; lab = M['label']; prof = A['profile'] if A.get('profile') else audit.torso(M['V'], lab, A.get('trunk', ('skin', 'shirt', 'coat', 'body'))); audit.BANDS = A.get('bands', audit.BANDS); audit.SKULL = ((0, 0, 0), (1e-6,) * 3)
    b = [i for i, n in enumerate(sk.names) if n.startswith(pre)]; first = [i for i in b if sk.names[i].endswith('_1')]; m = np.where((W * np.isin(J, [i for i in b if i not in first])).sum(1) > .55)[0][::5]; K = S.skin(); R = []
    for f in range(S.F):
        P = np.einsum('vi,virc,vc->vr', W[m], K[f][J[m]][..., :3], M['V'][m]) + np.einsum('vi,vir->vr', W[m], K[f][J[m]][..., 3]); d = audit.inside(P, S, f, sk, prof); R.append((d.max(), (d > .02).mean()))
    R = np.array(R); on = R[:, 1] > .03; return clip, R[:, 0].max(), R[:, 0].argmax(), R[:, 1].max(), audit.span_(None, np.arange(S.F), on), S.F


if __name__ == '__main__':
    who, cl = sys.argv[1:3]; pre = sys.argv[3] if len(sys.argv) > 3 else dict(rovan='HairTail', apo='Hair')[who]; an = importlib.import_module(who + '_anim'); am = importlib.import_module(who + '_asm'); M = am.assemble(); d = np.load(f'out/{getattr(am, "DIR", who)}/rig.npz'); CTX = M, d['J'], d['W']; L = list(an.CLIPS) if cl == 'all' else cl.split(',')
    if getattr(an, 'POSES', None): an.POSES.load()
    with Pool(4) as p:
        for c, a, f, s, w, F in p.imap(one, [(who, c, pre) for c in L]): print(f'{c:18s} deepest {a * 1000:5.0f} mm at frame {f:3d}/{F:3d}  share inside {s * 100:4.0f} %  frames {w}', flush=True)
