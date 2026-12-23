"""how far the forearm and the hand are turned round the axis of the arm against the T-pose. 0 = the thumb in line with the crook of the elbow, a real arm turns about 85 to either side (positive = supination, palm up). usage: wrung.py who clips|all [lo] [hi]"""
import sys, importlib, numpy as np
from skel import *
who = sys.argv[1]; an = importlib.import_module(who + '_anim'); names = list(an.CLIPS) if sys.argv[2] == 'all' else sys.argv[2].split(','); lo = float(sys.argv[3]) if len(sys.argv) > 3 else -95.; hi = float(sys.argv[4]) if len(sys.argv) > 4 else 105.
def tw(R, u): q = m2q(R); return np.degrees((2 * np.arctan2((q[:, :3] * u).sum(1), q[:, 3]) + np.pi) % (2 * np.pi) - np.pi)
for n in names:
    B = an.bake(n); S = B['S']; sk = S.sk
    for sd, m in (('Left', 1), ('Right', -1)):
        a, b, h = (an.IX[sd + x] for x in ('UpperArm', 'LowerArm', 'Hand')); u = nrm(sk.P[h] - sk.P[b]); f = -m * tw(T_(S.D[:, a]) @ S.D[:, b], u); g = -m * tw(T_(S.D[:, b]) @ S.D[:, h], u); s = f + g; bad = (s < lo) | (s > hi); w = np.where(bad)[0]
        run = '' if not len(w) else ' OUT ' + ', '.join(f'{r[0]}-{r[-1]} ({s[r].min():.0f}..{s[r].max():.0f})' for r in np.split(w, np.where(np.diff(w) > 1)[0] + 1)[:8])
        print(f'{n:18s} {sd:5s} forearm {f.min():5.0f}..{f.max():4.0f}  hand {g.min():5.0f}..{g.max():4.0f}  sum {s.min():5.0f}..{s.max():4.0f}{run}', flush=True)
