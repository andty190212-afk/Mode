"""arm of one side frame by frame: elbow bend, wrist speed (cm/frame), turn of upper arm, forearm (swing/twist against the parent), hand; grip. usage: armtrace.py who clip side f0 f1"""
import sys, importlib, numpy as np
from skel import *
who, c, sd, f0, f1 = sys.argv[1], sys.argv[2], sys.argv[3], int(sys.argv[4]), int(sys.argv[5]); an = importlib.import_module(who + '_anim'); B = an.bake(c); S = B['S']; sk = S.sk; F = S.F; k = [(f % F) if B['loop'] else min(max(f, 0), F - 1) for f in range(f0, f1 + 1)]; I = [an.IX[sd + n] for n in ('UpperArm', 'LowerArm', 'Hand')]
X = S.X[k]; a, b, h = (X[:, i] for i in I); bend = np.degrees(np.arccos(np.clip((nrm(b - a) * nrm(h - b)).sum(1), -1, 1))); C = X[:, an.IX['UpperChest']]; Rc = S.D[k, an.IX['UpperChest']]; loc = mv(T_(Rc), h - C); sp = np.r_[0, np.linalg.norm(np.diff(loc, axis=0), axis=1) * 100]; el = mv(T_(Rc), b - C)
def st(i):
    p = sk.par[i]; R = T_(S.D[k, p]) @ S.D[k, i]; w = np.degrees(rlog(T_(R[:-1]) @ R[1:])); ax = nrm(sk.tail[i] - sk.P[i]) if sk.names[i].endswith('Arm') else nrm(sk.P[i] - sk.P[p]); t = w @ ax; return np.r_[0, np.linalg.norm(w - t[:, None] * ax, axis=1)], np.r_[0, t]
q = [st(i) for i in I]; g = B['c'].get(sd.lower(), {}); gr = np.broadcast_to(np.asarray(g.get('grip', 1. if sd == 'Right' else 0.), float), (F,)) if np.ndim(g.get('grip', 0.)) == 0 or len(g['grip']) == F else np.zeros(F)
print(c, sd, ' frame bend  wrist cm/f | elbow in the chest frame (cm) | upper swing twist | fore swing twist | hand swing twist | grip')
for n, f in enumerate(k): print(f'{f:5d} {bend[n]:5.0f} {sp[n]:6.1f}   {el[n][0] * 100:5.0f} {el[n][1] * 100:5.0f} {el[n][2] * 100:5.0f}   ' + '  '.join(f'{q[j][0][n]:6.1f} {q[j][1][n]:6.1f}' for j in range(3)) + f'   {gr[f]:.2f}')
