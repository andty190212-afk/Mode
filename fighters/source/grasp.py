"""how a hand closes round a shaft: every finger bends joint by joint until it touches the shaft, the thumb is laid over them from the other side.
solved once for all directions in which a shaft can lie across the palm. usage: grasp.py who"""
import numpy as np, sys, os
from skel import v3, nrm, rot
FING = ('Index', 'Middle', 'Ring', 'Little'); JN = ('Proximal', 'Intermediate', 'Distal'); H = np.arange(-40., 41., 5.)
SPEC = dict(rovan=dict(HL=.196, r=.0185, rf=(.0095, .0088, .0084), rt=(.0125, .0104, .0092)), apo=dict(HL=.222, r=.0134, rf=(.0095, .0088, .0076), rt=(.0130, .0106, .0088)))
FIST = (.385, .150); LIM = (88., 108., 66.); RATE = (1., 1.22, .86)


def flex_axis(d): return nrm(np.cross(nrm(d), v3(.10, .72, -.62)))                                # left hand, palm down: the thumb bends towards palm and fingers


def seg_line(p, q, c, a, n=9):
    """distance of the segment p-q to the endless line through c along a"""
    x = p + (q - p) * np.linspace(0, 1, n)[:, None] - c; return np.linalg.norm(x - (x @ a)[:, None] * a, axis=1).min()


def pts_seg(X, p, q): e = q - p; t = np.clip((X - p) @ e / (e @ e), 0, 1); return np.linalg.norm(X - p - t[:, None] * e, axis=1)


class Hand:
    """rest geometry of the left hand around its wrist"""
    def __init__(s, SK):
        h = np.array(SK.P[SK.ix['LeftHand']]); g = lambda n: np.array(SK.P[SK.ix['Left' + n]]) - h; e = lambda n: np.array(SK.tail[SK.ix['Left' + n]]) - h; s.f = [[g(f + j) for j in JN] + [e(f + 'Distal')] for f in FING]; s.t = [g('ThumbMetacarpal'), g('ThumbProximal'), g('ThumbDistal'), e('ThumbDistal')]; s.fl = flex_axis(s.t[2] - s.t[1])

    def finger(s, j, a):
        """joints of finger j bent by a (degrees)"""
        P = s.f[j]; o = [P[0]]; R = np.eye(3)
        for i in range(3): R = R @ rot(v3(0, 1, 0), np.radians(a[i])); o.append(o[-1] + R @ (P[i + 1] - P[i]))
        return o

    def thumb(s, q):
        """q: opposition, abduction, bend of the three joints"""
        R = thumb_rot(q, s.fl); o = [s.t[0]]; M = np.eye(3)
        for i in range(3): M = M @ R[i]; o.append(o[-1] + M @ (s.t[i + 1] - s.t[i]))
        return o


def thumb_rot(q, fl, m=1):
    """rotations of the three thumb bones; q (..., 5) in degrees; m = -1: right hand"""
    q = np.radians(np.asarray(q, float)); X, Z, f = v3(1, 0, 0), v3(0, 0, -1), fl
    if m < 0: X, Z, f = v3(1, 0, 0), v3(0, 0, 1), v3(fl[0], -fl[1], -fl[2])
    return rot(X, q[..., 0]) @ rot(Z, q[..., 1]) @ rot(f, q[..., 2]), rot(f, q[..., 3]), rot(f, q[..., 4])


def close(hd, c, a, r, rf):
    """fingers bend together; a joint stops as soon as the bone behind it touches the shaft"""
    out = []
    for j in range(4):
        th = np.zeros(3); on = np.ones(3, bool)
        for k in range(220):
            t2 = np.minimum(th + on * np.array(RATE) * .5, LIM); P = hd.finger(j, t2); hit = [seg_line(P[i], P[i + 1], c, a) < r + rf[i] - .0010 for i in range(3)]
            for i in range(3):
                if hit[i]: on[:i + 1] = False
            if any(hit): t2 = np.where(on, t2, th)
            if np.allclose(t2, th): break
            th = t2
        out.append(th)
    return np.array(out)


def lay(hd, F, c, a, r, rf, rt, x0=None, fist=False):
    """thumb over index and middle finger"""
    from scipy.optimize import minimize
    P = [hd.finger(j, F[j]) for j in range(4)]; B = [(0., 78.), (-28., 30.), (-10., 32.), (0., 62.), (-4., 74.)]; mid = np.array([34., -4., 6., 26., 26.]); s = np.linspace(0, 1, 7)[:, None]
    def cost(q):
        T = hd.thumb(q); X = [T[i] + (T[i + 1] - T[i]) * s for i in range(3)]; X[0] = X[0][3:]; e = 0.
        for i in range(3):
            if c is not None: d = X[i] - c; d = np.linalg.norm(d - (d @ a)[:, None] * a, axis=1); e += 5e4 * (np.maximum(r + rt[i] - .0008 - d, 0) ** 2).sum()
            for j in range(3):
                for k in range(3): e += 5e4 * (np.maximum(rf[k] + rt[i] - .0008 - pts_seg(X[i], P[j][k], P[j][k + 1]), 0) ** 2).sum()
            if i: e += 5e4 * (np.maximum(X[i][:, 2] + .0175 + rt[i] - .002, 0) ** 2 * (X[i][:, 1] > -.036)).sum()                             # not through the palm
        g = min(abs(np.linalg.norm(T[3] * .8 + T[2] * .2 - (P[j][k] * (1 - u) + P[j][k + 1] * u)) - rf[k] - rt[2]) for j, k, u in ((0, 1, .5), (0, 1, 1.), (0, 2, .4), (1, 1, .9), (0, 1, 0.)))
        return e + 160 * g * g / .01 ** 2 * 1e-2 + 1.6e-4 * (((np.asarray(q) - mid) / np.array([1., 1., .7, 1., 1.])) ** 2).sum()
    best = None
    for q0 in ([x0] if x0 is not None else []) + [mid, (60, -10, 5, 10, 20), (70, 0, 0, 30, 40), (45, 15, 10, 40, 40), (20, -15, 0, 20, 10)]:
        z = minimize(cost, q0, method='Powell', bounds=B, options=dict(xtol=.05, ftol=1e-7, maxiter=60))
        if best is None or z.fun < best.fun: best = z
    return best.x, best.fun


def solve(who, SK):
    k = SPEC[who]; hd = Hand(SK); c = v3(FIST[0] * k['HL'], 0, -FIST[1] * k['HL']); F, T, E = [], [], []; x = None
    for h in np.concatenate([H[H >= 0], H[H < 0][::-1]]):
        if h == H[H < 0][-1]: x = T[0]
        a = v3(np.sin(np.radians(h)), -np.cos(np.radians(h)), 0); f = close(hd, c, a, k['r'], k['rf']); x, e = lay(hd, f, c, a, k['r'], k['rf'], k['rt'], x); F.append(f); T.append(x); E.append(e)
    o = np.argsort(np.concatenate([H[H >= 0], H[H < 0][::-1]])); F, T, E = np.array(F)[o], np.array(T)[o], np.array(E)[o]
    g = np.exp(-((H[:, None] - H[None]) / 6.) ** 2); g /= g.sum(1, keepdims=True); F, T = np.einsum('ij,jkl->ikl', g, F), g @ T                      # no steps between neighbours
    ff = np.array([[c_ * .95, c_ * 1.20, c_ * .72] for c_ in (56., 60., 62., 62.)]); tf, ef = lay(hd, ff, None, None, 0, k['rf'], k['rt']); return dict(H=H, F=F, T=T, tf=tf, fl=hd.fl), E, ef


def pinch(who, SK, h=-36., r=.0128, chest=.0125, held=(0, 1), span=(-.030, .014)):
    """a small glass held by thumb, index and middle finger; its neck points along a (h: from the thumb side towards the wrist). returns the bends and the place of its middle in the hand"""
    from scipy.optimize import minimize
    k = SPEC[who]; hd = Hand(SK); a = v3(np.sin(np.radians(h)), -np.cos(np.radians(h)), 0); rf, rt = k['rf'], k['rt']; s = np.linspace(0, 1, 9)[:, None]; pr = np.array([34., 44., 30.]); pt = np.array([40., 0., 6., 24., 20.]); per = lambda X: X - (X @ a)[..., None] * a; Y = lambda X, c: np.linalg.norm(per(X - c), axis=-1); off = lambda x: max(span[0] - x, x - span[1], 0.) / .003
    def parts(q): return q[:3], q[3:6], q[6:11], q[11:14]
    def cost(q, full=False):
        f1, f2, th, c = parts(q); e = {}; dirs = []; add = lambda n, v: e.__setitem__(n, e.get(n, 0.) + v)
        for j, f in zip(held, (f1, f2)):
            P = hd.finger(j, f); pad = P[2] * .30 + P[3] * .70; add('touch', (abs(Y(pad, c) - r - rf[2]) / .0012) ** 2); add('along', off((pad - c) @ a) ** 2); dirs.append(per(pad - c))
            for i in range(3): X = P[i] + (P[i + 1] - P[i]) * s; add('in glass', (np.maximum(r + rf[i] - .0006 - Y(X, c), 0) ** 2).sum() / .0012 ** 2); add('in chest', (np.maximum(c[2] - chest + rf[i] - X[:, 2], 0) ** 2).sum() / .0015 ** 2)
            add('nature', (((f - pr) / 14.) ** 2).sum() * .5)
        T = hd.thumb(th); pad = T[2] * .30 + T[3] * .70; add('touch', (abs(Y(pad, c) - r - rt[2]) / .0012) ** 2); add('along', off((pad - c) @ a) ** 2); add('nature', (((th - pt) / 16.) ** 2).sum() * .5)
        for i in range(3): X = T[i] + (T[i + 1] - T[i]) * s; X = X[4:] if i == 0 else X; add('in glass', (np.maximum(r + rt[i] - .0006 - Y(X, c), 0) ** 2).sum() / .0012 ** 2); add('in chest', (np.maximum(c[2] - chest + rt[i] - X[:, 2], 0) ** 2).sum() / .0015 ** 2)
        add('opposite', 30 * (1 + nrm(per(pad - c)) @ nrm(dirs[0] + dirs[1]))); return e if full else sum(e.values())
    best = None
    for x0, z0 in ((.115, -.075), (.100, -.080), (.128, -.070), (.09, -.07)):
        z = minimize(cost, np.r_[pr, pr, pt, x0, -.018, z0], method='Powell', bounds=[(5, 85), (5, 95), (0, 62)] * 2 + [(0, 78), (-28, 30), (-10, 32), (0, 62), (-4, 74), (.06, .17), (-.05, .02), (-.11, -.04)], options=dict(xtol=.02, ftol=1e-8, maxiter=200))
        if best is None or z.fun < best.fun: best = z
    f1, f2, th, c = parts(best.x); print({n: round(float(v), 2) for n, v in cost(best.x, True).items()}); return dict(pF=np.array([f1, f2, [30., 38., 24.], [18., 26., 16.]]), pT=th, pc=c, ph=h), best.fun


def load(who): return dict(np.load(f'grasp_{who}.npz'))


if __name__ == '__main__':
    import importlib; who = sys.argv[1]; SK = importlib.import_module(who + '_rig'); SK = SK.load() if hasattr(SK, 'load') else importlib.import_module(who + '_anim').SK; 
    if len(sys.argv) > 2:
        d, e = pinch(who, SK); np.savez(f'grasp_{who}.npz', **{**load(who), **d}); np.set_printoptions(precision=3, suppress=True); print(d, 'cost', e); sys.exit()
    d, E, ef = solve(who, SK); np.savez(f'grasp_{who}.npz', **d); np.set_printoptions(precision=1, suppress=True, linewidth=160)
    for i, h in enumerate(d['H']): print(h, 'fingers', d['F'][i].round(0).astype(int).tolist(), 'thumb', d['T'][i], 'cost %.4f' % E[i])
    print('closed fist: thumb', d['tf'], 'cost %.4f' % ef)
