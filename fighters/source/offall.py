"""largest distance of a closed fist from its place on the shaft (mm) and largest stretch of the arms. usage: offall.py who clips|all"""
import sys, importlib, numpy as np
who = sys.argv[1]; an = importlib.import_module(who + '_anim'); names = [k for k in an.CLIPS if k == 'Combo_Full' or not k.startswith('Combo_') or 'Recover' in k] if sys.argv[2] == 'all' else sys.argv[2].split(',')
P = an.POSES.load()
for n in ('followers', 'locks', 'links'): setattr(an, n, lambda *a, **k: None)
an.aside = lambda S, c, q, X, Rw, loop: X
for n in names:
    q = an.CLIPS[n](); t, c, loop = q[:3]; an.hang(c, P if n in an.MEET else None, n, q[3][0] if len(q) > 3 else 0); an.solve(t, c, loop); L = an.PN.log; o = []
    for sd in ('Left', 'Right'):
        a = L.get(sd + 'Off'); s = L[sd + 'Arm']; i = int(s.argmax()); o.append(f'{sd}: ' + (f'off {a.max() * 1000:4.0f} mm @{a.argmax():3d}, ' if a is not None else ' ' * 20) + f'stretch {s.max():.2f} @{i:3d}, over .97 in {int((s > .97).sum()):3d} frames')
    print(f'{n:18s} ' + ' | '.join(o), flush=True)
