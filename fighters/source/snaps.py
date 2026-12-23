"""joints that change their turning speed abruptly, measured against their parent: degrees per frame squared at 60 fps. a pop is a single frame that does not belong to its neighbours.
usage: snaps.py who clips|all [limit]"""
import sys, importlib, numpy as np
from multiprocessing import Pool
from skel import *
BODY = ('Hips', 'Spine', 'Chest', 'UpperChest', 'Neck', 'Head') + tuple(s + b for s in ('Left', 'Right') for b in ('Shoulder', 'UpperArm', 'LowerArm', 'Hand', 'UpperLeg', 'LowerLeg', 'Foot'))


def one(a):
    who, cl, lim = a; an = importlib.import_module(who + '_anim'); B = an.bake(cl); S = B['S']; sk = S.sk; out = []
    for n, i in an.IX.items():
        if n not in BODY and not n.startswith(('Bangs', 'Jaw', 'Head')): continue
        p = sk.par[i]; R = S.D[:, i] if p < 0 else T_(S.D[:, p]) @ S.D[:, i]
        if B['loop']: R = np.concatenate([R, R[:3]])
        w = np.degrees(rlog(T_(R[:-1]) @ R[1:])); v = np.linalg.norm(w, axis=1); f = np.arange(1, len(w) - 1); e = np.linalg.norm(w[1:-1] - .5 * (w[:-2] + w[2:]), axis=1); k = e.argmax()                                     # how far one frame's step is off the mean of its neighbours
        if e[k] > lim: out.append((e[k], f'{n} {e[k]:.1f}@{f[k] / an.FPS:.2f}'))
    return f'{cl:18s} ' + (', '.join(t for _, t in sorted(out, reverse=True)[:6]) or 'smooth')


if __name__ == '__main__':
    who = sys.argv[1]; an = importlib.import_module(who + '_anim'); L = list(an.CLIPS) if sys.argv[2] == 'all' else sys.argv[2].split(','); lim = float(sys.argv[3]) if len(sys.argv) > 3 else 3.
    with Pool(2) as p:
        for r in p.imap(one, [(who, c, lim) for c in L]): print(r, flush=True)
