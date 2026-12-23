"""looks for the place of the fist and the axis of its cone at which the whirling arm is most at ease"""
import sys, numpy as np, rovan_anim as A, fighter
from skel import *
seed, n = int(sys.argv[1]), int(sys.argv[2]); rng = np.random.default_rng(seed); PN = A.PN; t, c, loop = A.spin()[:3]; ph = A.SPIN0 + 720. * t
S = fighter.Solve(A.SK, t) if hasattr(fighter, 'Solve') else A.Solve(A.SK, t); PN.log = {}; PN.loop = True; PN.body(S, c); D0, X0, dn = S.D.copy(), S.X.copy(), S.done.copy(); out = []
for i in range(n):
    if i == 0 and seed == 0: base, g0, a, dz = v3(.13, -.05, 2.03), v3(.38, -.10, .92), 25., 0
    else: base = v3(rng.uniform(.0, .30), rng.uniform(-.34, .02), rng.uniform(1.80, 2.02)); g0 = nrm(v3(rng.uniform(-.9, .9), rng.uniform(-.9, .9), rng.uniform(.2, 1.))); a = 20.
    q = np.radians(ph + 70.); H = base + np.stack([.055 * np.sin(q), -.055 * np.cos(q), .012 * np.sin(q)], 1); g = nrm(nrm(g0) + A.radial(ph) * np.tan(np.radians(a))); tool = (H - g * A.LIP, A.frame_(g, np.broadcast_to(v3(0, -1., 0), g.shape))); S.D[:], S.X[:], S.done[:] = D0, X0, dn; PN.log = {}; PN.oblique = 48.
    PN.hand(S, 'Left', dict(grip=1., pole=A.PH_R, clav=v3(0, 0, -6)), tool); T, B = PN.log['LeftTurn'], PN.log['LeftBend']; off = PN.log['LeftOff'].max(); ex = (np.maximum(np.maximum(-72 - T, T - 84), 0) / 11) ** 2 + (np.maximum(B - 44, 0) / 9) ** 2; out.append((ex.max() + ex.mean() + 400 * off, base, g0, a, T.min(), T.max(), B.max(), off))
out.sort(key=lambda r: r[0])
for r in out[:6]: print(f'{r[0]:6.2f} H {np.round(r[1], 2)} axis {np.round(r[2], 2)} cone {r[3]:.0f} turn {r[4]:.0f}..{r[5]:.0f} bend {r[6]:.0f} off {r[7] * 1000:.0f} mm')
if seed == 0: r = [q for q in out if q[3] == 25.][0]; print('now:', f'{r[0]:6.2f} turn {r[4]:.0f}..{r[5]:.0f} bend {r[6]:.0f} off {r[7] * 1000:.0f} mm')
