"""share of the loose locks under the skin, all frames. usage: bangsin.py clips|all"""
import sys, importlib, numpy as np
from multiprocessing import Pool


def one(cl):
    import rovan_anim as an, rovan_asm as A, rovan_model as G, rast; from sdf import eval_points; from skel import T_
    M = A.assemble(links=False); d = np.load('out/rovan/rig.npz'); n = len(M['V']); J, W = d['J'][:n], d['W'][:n]; S = an.bake(cl)['S']; K = S.skin(); m = np.where(M['label'] == 'bangs')[0]; hp = G.head_model().compile(); V, N, TG = M['V'][m], M['N'][m], M['TG'][m]; o = [np.empty_like(V), np.empty_like(N), np.empty_like(TG)]; h = an.IX['Head']; worst = (0, 0, 0); tot = []
    for f in range(0, S.F, 2):
        rast.skin(V, N, TG, J[m], W[m], K[f], *o); P = (o[0] - S.X[f, h]) @ S.D[f, h] + an.SK.P[h]; q = eval_points(P.astype(float), hp); b = (q < -.0005) & (V[:, 2] < 1.815); tot.append(b.mean()); worst = max(worst, (float(-q[V[:, 2] < 1.815].min()), f, b.mean()))
    return f'{cl:18s} mean {np.mean(tot) * 100:5.2f} %  worst {max(tot) * 100:5.1f} %  deepest {worst[0] * 1000:5.1f} mm at frame {worst[1]}'


if __name__ == '__main__':
    import rovan_anim as an
    L = list(an.CLIPS) if sys.argv[1] == 'all' else sys.argv[1].split(',')
    with Pool(3) as p:
        for r in p.imap(one, L): print(r, flush=True)
