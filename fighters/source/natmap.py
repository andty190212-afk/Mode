"""cost over swivel (down) and roll (across) in one frame. usage: natmap.py who clip side frame"""
import sys, importlib, numpy as np
from skel import *
who, clip, sd, f = sys.argv[1], sys.argv[2], sys.argv[3], int(sys.argv[4]); an = importlib.import_module(who + '_anim'); t, c, loop = an.CLIPS[clip]()[:3]
for n in ('followers', 'locks', 'links'): setattr(an, n, lambda *a, **k: None)
an.aside = lambda S, c, q, X, Rw, loop: X; S = an.solve(t, c, loop); wa, wb, C, A, Q = an.PN.log[sd + 'Nat']; print('chosen', wa[f], wb[f]); print('        ' + ' '.join(f'{q:5.0f}' for q in Q))
for i, a in enumerate(A): print(f'{a:6.0f}: ' + ' '.join(f'{x:5.1f}' if x < 100 else f'{x:5.0f}' for x in C[f, i]))
