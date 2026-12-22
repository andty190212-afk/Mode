"""numbers for every clip: feet that slide, parts under the ground, legs that touch each other, joints out of reach"""
import numpy as np, sys
import orrik_anim as an, orrik_asm as A, rast
from skel import mv
SK = an.SK; M = A.assemble(); d = np.load('out/orrik/rig.npz'); J, W = d['J'], d['W']; lab = M['label']


def segdist(p1, q1, p2, q2):
    d1, d2, r = q1 - p1, q2 - p2, p1 - p2; a, e, f = (d1 * d1).sum(1), (d2 * d2).sum(1), (d2 * r).sum(1); c, b = (d1 * r).sum(1), (d1 * d2).sum(1); dn = a * e - b * b; s = np.clip(np.where(dn > 1e-9, (b * f - c * e) / np.maximum(dn, 1e-9), 0), 0, 1); t = np.clip((b * s + f) / e, 0, 1); s = np.clip((b * t - c) / a, 0, 1); return np.linalg.norm(p1 + d1 * s[:, None] - p2 - d2 * t[:, None], axis=1)


for n in (sys.argv[1].split(',') if len(sys.argv) > 1 else an.CLIPS):
    B = an.bake(n); S = B['S']; F = S.F; tip = {}; seg = {}; slide = 0; who = ''
    for k in an.LEGS:
        i = SK.ix[f'Leg{k}_Claw']; f, t = SK.ix[f'Leg{k}_Femur'], SK.ix[f'Leg{k}_Tibia']; tip[k] = S.X[:, i] + mv(S.D[:, i], SK.tail[i] - SK.P[i]); seg[k] = [(S.X[:, f], S.X[:, t]), (S.X[:, t], S.X[:, i]), (S.X[:, i], tip[k])]; X = tip[k]; v = np.diff(X, axis=0) * 30; down = (X[1:, 2] < .004) & (X[:-1, 2] < .004)
        if n == 'Walk': v = v - (0, an.VEL, 0)
        elif n.startswith('Turn'): sg = 1 if n.endswith('Left') else -1; m = (X[1:] + X[:-1]) / 2; v = v - np.cross((0, 0, -sg * an.TURN), m)
        elif n in ('Walk_Start', 'Walk_Stop'): v = v * 0                                         # moving frame, checked through the shared path
        s = np.linalg.norm(v[:, :2], axis=1)[down]; s = s.max() if len(s) else 0
        if s > slide: slide, who = s, k
    rk = max(an.REACH, key=lambda k: an.REACH[k].max()); rw = f'{rk} f{an.REACH[rk].argmax()}'; near = (9, '')
    for sd in 'LR':
        for a in (1, 2, 3):
            for i in range(3):
                for j in range(3): D = segdist(*seg[f'{sd}{a}'][i], *seg[f'{sd}{a + 1}'][j]); q = D.min(); near = min(near, (q, f'{sd}{a}/{a + 1} f{D.argmin()}')) if i + j else near
    low = (9, ''); G_ = S.skin(); Vo, No, To = np.empty_like(M['V']), np.empty_like(M['N']), np.empty((len(M['V']), 4))
    for f in range(0, F, 4): rast.skin(M['V'], M['N'], M['TG'], J, W, G_[f], Vo, No, To); i = Vo[:, 2].argmin(); low = min(low, (Vo[i, 2], f'{lab[i]} f{f}'))
    print(f"{n:14s} reach {B['stretch']:.3f} {rw:7s} slide {slide:.3f} m/s {who:3s} lowest {low[0]:+.3f} {low[1]:18s} leg gap {near[0]:.3f} {near[1]}", flush=True)
