"""sudden changes of speed of the coat's bone ends (mm per frame and frame), with and without the laying step. usage: coatpop.py who clips|all [prefix]"""
import sys, os, importlib, numpy as np
from multiprocessing import Pool
from skel import mv


def one(a):
    who, c, pre, off = a
    if off: os.environ['NOCOVER'] = '1'
    else: os.environ.pop('NOCOVER', None)
    an = importlib.import_module(who + '_anim'); getattr(an, '_CACHE', {}).clear(); S = an.bake(c)['S']; sk = an.SK; b = [i for i, n in enumerate(sk.names) if n.startswith(pre)]; X = np.stack([S.X[:, i] + mv(S.D[:, i], sk.tail[i] - sk.P[i]) for i in b], 1); r = X - S.X[:, sk.ix['Hips']][:, None]; A = np.linalg.norm(r[2:] - 2 * r[1:-1] + r[:-2], axis=2) * 1000; f, k = np.unravel_index(A.argmax(), A.shape); return c, A.max(), f + 1, sk.names[b[k]], np.sqrt((A ** 2).mean())


if __name__ == '__main__':
    who, cl = sys.argv[1:3]; pre = sys.argv[3] if len(sys.argv) > 3 else 'Coat'; an = importlib.import_module(who + '_anim'); L = list(an.CLIPS) if cl == 'all' else cl.split(',')
    with Pool(4, maxtasksperchild=1) as p: R = p.map(one, [(who, c, pre, o) for c in L for o in (1, 0)], chunksize=1)
    for i in range(0, len(R), 2): a, b = R[i], R[i + 1]; print(f'{a[0]:18s} without: {a[1]:6.1f} @{a[2]:3d} {a[3]:9s} mean {a[4]:5.2f}   with: {b[1]:6.1f} @{b[2]:3d} {b[3]:9s} mean {b[4]:5.2f}', '  <<<' if b[1] > 1.4 * a[1] and b[1] > 25 else '')
