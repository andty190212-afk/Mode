"""swing and twist of a joint, frame by frame, in degrees. usage: twist.py who clip:bone:frame ..."""
import sys, importlib, numpy as np
from skel import *
who = sys.argv[1]; an = importlib.import_module(who + '_anim')
for a in sys.argv[2:]:
    c, b, f0 = a.split(':'); f0 = int(f0); B = an.bake(c); S = B['S']; sk = S.sk; i = an.IX[b]; p = sk.par[i]; F = S.F; k = [(f % F) if B['loop'] else min(max(f, 0), F - 1) for f in range(f0 - 6, f0 + 8)]; R = T_(S.D[k, p]) @ S.D[k, i]; ch = [j for j in range(sk.n) if sk.par[j] == i and not sk.names[j].startswith(('Chain', 'Scythe', 'Cane'))]; ax = nrm(sk.tail[i] - sk.P[i]); u = R @ ax
    st = np.degrees(np.arccos(np.clip((u[1:] * u[:-1]).sum(1), -1, 1))); D = T_(R[:-1]) @ R[1:]; w = np.degrees(rlog(D)); tw = w @ ax; print(f'{a}\n   swing step ' + ' '.join('%5.1f' % x for x in st) + '\n   twist step ' + ' '.join('%5.1f' % x for x in tw))
