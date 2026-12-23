"""what the natural-arm solver chose, without cloth and chain (quick). usage: natdbg.py who clip side f0 f1 [step]"""
import sys, importlib, numpy as np
from skel import *
who, clip, sd = sys.argv[1:4]; f0, f1 = int(sys.argv[4]), int(sys.argv[5]); st = int(sys.argv[6]) if len(sys.argv) > 6 else 1; an = importlib.import_module(who + '_anim'); t, c, loop = an.CLIPS[clip]()[:3]; P0 = an.POSES.load()
for n in ('followers', 'locks', 'links'): setattr(an, n, lambda *a, **k: None)
an.aside = lambda S, c, q, X, Rw, loop: X; q = an.CLIPS[clip](); P = P0 if clip in an.MEET else None; an.hang(c, P, clip, q[3][0] if len(q) > 3 else 0); S = an.solve(t, c, loop); L = an.PN.log
if sd + 'Nat' not in L: print('no correction'); sys.exit()
wa, wb, C, A, Q = L[sd + 'Nat']; print('aims (frame, swivel, roll):', [(f, round(float(a)), None if b is None else round(float(b))) for f, a, b in L[sd + 'Aim']]); T, B = L[sd + 'Turn'], L[sd + 'Bend']
for f in range(f0, f1 + 1, st):
    i, j = np.unravel_index(C[f].argmin(), C[f].shape); print(f'{f:4d} swivel {wa[f]:5.0f} roll {wb[f]:5.0f} turn {T[f]:5.0f} bend {B[f]:4.0f} | cost here {np.interp(wa[f], A, [np.interp(wb[f], Q, C[f, k]) for k in range(len(A))]):6.1f} best {C[f].min():6.1f} at {A[i]:.0f}/{Q[j]:.0f}, no change {C[f, len(A) // 2, len(Q) // 2]:6.1f}')
