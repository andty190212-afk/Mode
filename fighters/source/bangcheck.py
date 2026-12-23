"""how close the loose locks lie to the skin (mm, by height along the lock). usage: bangcheck.py"""
import numpy as np, pickle, rovan_model as G, rovan_asm as A
from sdf import eval_points
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components


def strands(V, T):
    q = np.round(V * 2e5).astype(int); _, w = np.unique(q, axis=0, return_inverse=True); w = w.ravel(); n = w.max() + 1; e = np.concatenate([w[T[:, [0, 1]]], w[T[:, [1, 2]]]]); return connected_components(coo_matrix((np.ones(len(e)), (e[:, 0], e[:, 1])), shape=(n, n)), directed=False)[1][w]


if __name__ == '__main__':
    np.set_printoptions(precision=1, suppress=True, linewidth=230)
    M = A.assemble(links=False); m = M['label'] == 'bangs'; V = M['V'][m].astype(float); o = np.where(m)[0][0]; T = M['T'][m[M['T'][:, 0]]] - o; C = strands(V, T); hp, hh = G.head_model().compile(), G.hair_model().compile(); d, e = eval_points(V, hp) * 1000, eval_points(V, hh) * 1000
    print('locks', C.max() + 1)
    for c in range(C.max() + 1):
        k = C == c; z = V[k, 2]; B = np.linspace(z.min(), z.max(), 9); print(f'lock {c}: {k.sum()} points, x {V[k, 0].min():.3f}..{V[k, 0].max():.3f}, z {z.min():.3f}..{z.max():.3f}')
        for nm, q in (('skin', d[k]), ('hair', e[k])): print('   ', nm, 'nearest by height, tip to root', np.array([q[(z >= B[i] - 1e-6) & (z <= B[i + 1] + 1e-6)].min() if ((z >= B[i] - 1e-6) & (z <= B[i + 1] + 1e-6)).any() else np.nan for i in range(8)]))
