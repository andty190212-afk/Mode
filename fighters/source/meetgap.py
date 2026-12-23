"""how far the ends of a clip are from the shared poses before they are bent together: the largest differences of joint rotations (degrees). usage: meetgap.py who clips|all [limit]"""
import sys, importlib, numpy as np
from skel import *
who = sys.argv[1]; an = importlib.import_module(who + '_anim'); names = list(an.MEET) if sys.argv[2] == 'all' else sys.argv[2].split(','); lim = float(sys.argv[3]) if len(sys.argv) > 3 else 12.; soft = ('Hair', 'Bangs', 'Coat', 'Sash', 'Chain', 'Quill', 'Beard')
P = an.POSES.load()
for n in ('followers', 'locks', 'links'):
    if hasattr(an, n): setattr(an, n, lambda *a, **k: None)
if hasattr(an, 'aside'): an.aside = lambda S, c, q, X, Rw, loop: X
for n in names:
    an.Solve.log_chain = np.zeros((2000, 1)); q = an.CLIPS[n](); t, c, loop = q[:3]; an.hang(c, P, n, q[3][0] if len(q) > 3 else 0); S = an.solve(t, c, loop); o = []; S = an.Part(S, *q[3]) if len(q) > 3 else S
    for k, e in zip(an.MEET[n], (0, S.F - 1)):
        if k is None: continue
        L = P[k]
        if L is None: o.append(f'{k}: no pose'); continue
        L = L[0]; g = []
        for i, p in enumerate(S.sk.par):
            nm = S.sk.names[i]
            if any(s in nm for s in soft): continue
            l0 = S.D[e, i] if p < 0 else S.D[e, p].T @ S.D[e, i]; a = np.degrees(np.linalg.norm(rlog(l0.T @ L[i])))
            if a > lim: g.append((a, nm))
        o.append(f'{"start" if e == 0 else "end"} -> {k}: ' + (', '.join(f'{b} {a:.0f}' for a, b in sorted(g, reverse=True)[:7]) if g else 'close'))
    print(f'{n:18s} ' + ' | '.join(o), flush=True)
