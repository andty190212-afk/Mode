"""how far a fist is from its place on the shaft and how far the arm is stretched. usage: offs.py who clip side f0 f1 [step]"""
import sys, importlib, numpy as np
from skel import *
who, clip, sd = sys.argv[1:4]; f0, f1 = int(sys.argv[4]), int(sys.argv[5]); st = int(sys.argv[6]) if len(sys.argv) > 6 else 1; an = importlib.import_module(who + '_anim'); q = an.CLIPS[clip](); t, c, loop = q[:3]; an.hang(c, an.POSES.load() if clip in an.MEET else None, clip, q[3][0] if len(q) > 3 else 0)
for n in ('followers', 'locks', 'links'): setattr(an, n, lambda *a, **k: None)
an.aside = lambda S, c, q, X, Rw, loop: X; S = an.solve(t, c, loop); L = an.PN.log; X, R = S.weapon; g = np.broadcast_to(np.asarray(c[sd.lower()].get('z', 0.), float), (S.F,)); sh = S.X[:, an.IX[sd + 'UpperArm']]; h = S.X[:, an.IX[sd + 'Hand']]; cg = X + R[..., 2] * g[:, None]
for f in range(f0, f1 + 1, st): print(f'{f:4d} off {L.get(sd + "Off", np.zeros(S.F))[f] * 1000:5.0f} mm, stretch {L[sd + "Arm"][f]:.2f}, z {g[f]:.2f}, grip {np.round(cg[f], 2)}, hand {np.round(h[f], 2)}, shoulder {np.round(sh[f], 2)}, shaft {np.round(R[f][:, 2], 2)}')
