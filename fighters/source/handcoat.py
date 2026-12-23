"""are the hands (and what they wear) in front of the coat, or have they gone behind the cloth? depth of the hand behind the outer side of the coat. usage: handcoat.py who clips|all"""
import sys, importlib, numpy as np
from multiprocessing import Pool
from scipy.spatial import cKDTree
from audit import span_
SET = dict(rovan=(('hand_L', 'cuff', 'sleeve'), ('hand_R', 'arm_R'), ('panels',)), apo=(('hand_L',), ('hand_R',), ('skirt', 'panels', 'robe', 'coat')))


def one(a):
    who, clip = a; an = importlib.import_module(who + '_anim'); S = an.bake(clip)['S']; K = S.skin(); (M, J, W, H, C, CN) = CTX; out = []
    def at(m, f, N=None): X = np.einsum('vi,virc,vc->vr', W[m], K[f][J[m]][..., :3], M['V'][m]) + np.einsum('vi,vir->vr', W[m], K[f][J[m]][..., 3]); return X if N is None else (X, np.einsum('vi,virc,vc->vr', W[m], K[f][J[m]][..., :3], N))
    for s, h in enumerate(H):
        R = np.zeros((S.F, 2))
        for f in range(S.F):
            X, N = at(C, f, CN); N /= np.linalg.norm(N, axis=1, keepdims=True) + 1e-9; P = at(h, f); d, i = cKDTree(X).query(P, distance_upper_bound=.14); k = np.isfinite(d); q = P[k] - X[i[k]]; z = (q * N[i[k]]).sum(1); lat = np.linalg.norm(q - z[:, None] * N[i[k]], axis=1); m = (z < -.008) & (lat < .025); R[f] = (-z[m]).max() if m.any() else 0, m.sum() / len(h)
        out.append((R[:, 0].max(), R[:, 0].argmax(), R[:, 1].max(), span_(None, np.arange(S.F), R[:, 1] > .08)))
    return clip, S.F, out


if __name__ == '__main__':
    from cover import shell
    who, cl = sys.argv[1:3]; an = importlib.import_module(who + '_anim'); am = importlib.import_module(who + '_asm'); M = am.assemble(); d = np.load(f'out/{getattr(am, "DIR", who)}/rig.npz'); J, W = d['J'], d['W']; lab = np.array([str(x) for x in M['label']]); L_, R_, Co = SET[who]; sg = {s: np.isin(J[:, 0], [i for i, n in enumerate(an.SK.names) if n.startswith(s) and any(k in n for k in ('Hand', 'LowerArm', 'Thumb', 'Index', 'Middle', 'Ring', 'Little'))]) for s in ('Left', 'Right')}
    H = [np.where(np.isin(lab, L_) & sg['Left'])[0][::5], np.where(np.isin(lab, R_) & sg['Right'])[0][::5]]; C, *_ = shell(M, lab, [c for c in Co if c in lab]); CTX = (M, J, W, H, C, M['N'][C]); L = list(an.CLIPS) if cl == 'all' else cl.split(',')
    if getattr(an, 'POSES', None): an.POSES.load()
    with Pool(4) as p:
        for c, F, o in p.imap(one, [(who, c) for c in L]): print(f'{c:18s}', '   '.join(f'{s} deepest {a * 1000:4.0f} mm @{f:3d}/{F:3d} share {q * 100:3.0f} % frames {w}' for s, (a, f, q, w) in zip('LR', o)), flush=True)
