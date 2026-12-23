"""the steps of one joint around a moment, split into swing and twist. usage: snapview.py who clip:bone:seconds ..."""
import sys, importlib, numpy as np
from skel import *
np.set_printoptions(precision=1, suppress=True, linewidth=230); who = sys.argv[1]; an = importlib.import_module(who + '_anim'); C = {}
for a in sys.argv[2:]:
    cl, b, s = a.split(':'); f = int(round(float(s) * an.FPS)); C[cl] = B = C.get(cl) or an.bake(cl); S = B['S']; sk = S.sk; i = an.IX[b]; p = sk.par[i]; R = T_(S.D[:, p]) @ S.D[:, i]; w = np.degrees(rlog(T_(R[:-1]) @ R[1:])); u = nrm((np.asarray(sk.tail[i], float) - sk.P[i])[None])[0]; tw = w @ u; sw = np.linalg.norm(w - tw[:, None] * u, axis=1); lo, hi = max(0, f - 6), min(len(w), f + 6); print(f'{cl} {b} frames {lo}-{hi - 1}\n   swing', sw[lo:hi], '\n   twist', tw[lo:hi])
    if b.endswith(('LowerArm', 'LowerLeg', 'UpperArm', 'UpperLeg')):
        q = b.replace('Lower', 'Upper'); j = an.IX[q]; k = an.IX[q.replace('Upper', 'Lower')]; e = nrm(S.X[:, k] - S.X[:, j]); h = an.IX[q.replace('UpperArm', 'Hand').replace('UpperLeg', 'Foot')]; g = nrm(S.X[:, h] - S.X[:, k]); print('   bend ', np.degrees(np.arccos(np.clip((e * g).sum(1), -1, 1)))[lo:hi])
