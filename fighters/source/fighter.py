"""one control rig for every person: hips, twisting spine, feet that roll over heel and toe, hands free or closed round a weapon, a chain that hangs.
model space: x = his left, -y = forward, z = up; pitch + = forward, yaw + = to his left, roll + = to his left"""
import numpy as np
from numba import njit
from skel import *
import human
FPS = 60; UP = v3(0, 0, 1.); FING = human.FINGERS; SIDES = (('Left', 1), ('Right', -1))
tm = lambda T: np.arange(int(round(T * FPS))) / FPS                                              # loop: the last frame is one step before the first
ts = lambda T: np.arange(int(round(T * FPS)) + 1) / FPS
sn = lambda t, T, n=1, ph=0.: np.sin(2 * np.pi * n * t / T + ph)
cn = lambda t, T, n=1, ph=0.: np.cos(2 * np.pi * n * t / T + ph)
D = lambda *a: v3(*a)
rz = lambda a: rot(UP, np.radians(a)); rx = lambda a: rot((1., 0, 0), np.radians(a)); ry = lambda a: rot((0, 1., 0), np.radians(a))


class Ctl(dict):
    """controls of one clip; everything has a calm default"""
    def __getattr__(self, k): return self.get(k)


def qkeys(t, K, loop=None):
    """smooth path through orientations: K = [(time, matrix)], never overshoots, rests where two keys are equal"""
    K = sorted(K, key=lambda k: k[0]); T = np.array([k[0] for k in K], float); q = m2q(np.array([k[1] for k in K])); return q2m(keys(t, list(zip(T, q)), loop))


def frame_(w, b):
    """orientation of a weapon: w = direction of the shaft (butt to head), b = where the blade points"""
    w, b = np.broadcast_arrays(np.asarray(w, float), np.asarray(b, float)); z = nrm(w); y = -nrm(b - z * (b * z).sum(-1, keepdims=True)); return np.stack([np.cross(y, z), y, z], -1)


def between_rot(Ra, Rb, k):
    """share k of the way from Ra to Rb, both moving. the way round never flips while the blend is running"""
    k = np.broadcast_to(np.asarray(k, float), (len(Ra),)); q = m2q(T_(Ra) @ Rb); on = (k > 1e-4) & (k < 1 - 1e-4); i = np.where(on)[0]; s = np.ones(len(k))
    if len(i):
        for g in np.split(i, np.where(np.diff(i) > 1)[0] + 1): a, b = max(g[0] - 1, 0), min(g[-1] + 2, len(k)); w = (k[a:b] * (1 - k[a:b]) + 1e-6); s[a:b] = 1. if (q[a:b, 3] * w).sum() >= 0 else -1.
    q = q * s[:, None]; n = np.linalg.norm(q[:, :3], axis=1); a = 2 * np.arctan2(n, q[:, 3]); return Ra @ rexp(q[:, :3] / (n + 1e-12)[:, None] * (a * k)[:, None])


def arc(axis, R0, deg):
    """R0 swung about a world axis by deg(t)"""
    return rot(np.asarray(axis, float), np.radians(np.asarray(deg, float))) @ R0


@njit(cache=True)
def _carry(a, e):
    """a direction e[0] across a[0] carried along the path of a without twisting"""
    for t in range(1, len(a)):
        c = a[t - 1, 0] * a[t, 0] + a[t - 1, 1] * a[t, 1] + a[t - 1, 2] * a[t, 2]; x = a[t - 1, 1] * a[t, 2] - a[t - 1, 2] * a[t, 1]; y = a[t - 1, 2] * a[t, 0] - a[t - 1, 0] * a[t, 2]; z = a[t - 1, 0] * a[t, 1] - a[t - 1, 1] * a[t, 0]; k = 1. / max(1. + c, 1e-3); p, q, r = e[t - 1, 0], e[t - 1, 1], e[t - 1, 2]; d = (x * p + y * q + z * r) * k
        u = p * c + y * r - z * q + x * d; v = q * c + z * p - x * r + y * d; w = r * c + x * q - y * p + z * d; d = u * a[t, 0] + v * a[t, 1] + w * a[t, 2]; u -= d * a[t, 0]; v -= d * a[t, 1]; w -= d * a[t, 2]; n = np.sqrt(u * u + v * v + w * w) + 1e-12; e[t, 0] = u / n; e[t, 1] = v / n; e[t, 2] = w / n


def calm(a, f, sig, loop):
    """the direction f across the moving axis a, turning round the axis without jerks"""
    F = len(a)
    if loop: a, f = np.concatenate([a] * 3), np.concatenate([f] * 3)
    a = np.ascontiguousarray(a); e = np.empty_like(a); e[0] = nrm(np.cross(a[0], v3(0, 0, 1) if abs(a[0, 2]) < .8 else v3(1, 0, 0))); _carry(a, e); g = np.cross(a, e); th = blur(np.unwrap(np.arctan2((f * g).sum(1), (f * e).sum(1))), sig); f = e * np.cos(th)[:, None] + g * np.sin(th)[:, None]; return f[F:2 * F] if loop else f


# ---------------------------------------------------------------- a rope of rigid links between two moving points
@njit(cache=True, fastmath=True)
def _rope(A, B, L, n, seg, X, loop, reps, sub, its, g, damp, floor, rad, CA, CB, ra, rb, dt):
    F = A.shape[0]; x = X[0].copy(); v = np.zeros((n + 1, 3)); xn = x.copy(); a = np.zeros(3); b = np.zeros(3); d = np.zeros(3); M = CA.shape[1]
    for rep in range(reps):
        for f0 in range(F):
            f = f0 if (loop or rep == reps - 1) else 0; X[f0] = x; f1 = (f + 1) % F if loop else (min(f + 1, F - 1) if rep == reps - 1 else 0)
            for s in range(sub):
                h = (s + 1) / sub; l = L[f] * (1 - h) + L[f1] * h; dd = 0.0
                for i in range(3): a[i] = A[f, i] * (1 - h) + A[f1, i] * h; b[i] = B[f, i] * (1 - h) + B[f1, i] * h; dd += (a[i] - b[i]) ** 2
                l = min(max(l, np.sqrt(dd) * 1.002), n * seg * .9999); m = int(l / seg)                       # joints 0..m hang free (0 = the far end), the rest wait in the sleeve
                for j in range(n + 1):
                    for i in range(3): xn[j, i] = x[j, i] + (v[j, i] - (g * dt if i == 2 else 0.0)) * dt
                    if j > m:
                        for i in range(3): xn[j, i] = a[i]
                for i in range(3): xn[0, i] = b[i]
                for it in range(its):
                    for w in range(2):
                        for q in range(m + 1):
                            j = q if w == 0 else m - q                                                       # link between j and j + 1 (or the sleeve)
                            last = j == m; r = l - m * seg if last else seg; z = 0.0
                            for i in range(3): d[i] = (a[i] if last else xn[j + 1, i]) - xn[j, i]; z += d[i] * d[i]
                            z = np.sqrt(z) + 1e-12
                            if last and z <= r: continue
                            e = (z - r) / z; wa = 0.0 if j == 0 else 1.0; wb = 0.0 if last else 1.0; t = wa + wb
                            if t == 0: continue
                            for i in range(3):
                                xn[j, i] += d[i] * e * wa / t
                                if not last: xn[j + 1, i] -= d[i] * e * wb / t
                    for j in range(0, m - 1):                                                           # links do not fold back on each other
                        z = 0.0
                        for i in range(3): d[i] = xn[j + 2, i] - xn[j, i]; z += d[i] * d[i]
                        z = np.sqrt(z) + 1e-9
                        if z < 1.32 * seg:
                            e = (1.32 * seg - z) / z * .5; wa = 0.0 if j == 0 else 1.0; t = wa + 1.0
                            for i in range(3): xn[j, i] -= d[i] * e * wa * 2 / t; xn[j + 2, i] += d[i] * e * 2 / t
                    for j in range(1, m + 1):
                        for c in range(M):
                            ab = 0.0; ap = 0.0
                            for i in range(3): p = CA[f, c, i] * (1 - h) + CA[f1, c, i] * h; d[i] = CB[f, c, i] * (1 - h) + CB[f1, c, i] * h - p; ab += d[i] * d[i]; ap += d[i] * (xn[j, i] - p)
                            u = min(1.0, max(0.0, ap / (ab + 1e-12))); r = ra[c] * (1 - u) + rb[c] * u + rad; z = 0.0
                            for i in range(3): p = CA[f, c, i] * (1 - h) + CA[f1, c, i] * h; d[i] = xn[j, i] - p - d[i] * u; z += d[i] * d[i]
                            if z < r * r:
                                z = np.sqrt(z) + 1e-9
                                for i in range(3): xn[j, i] += d[i] / z * min(r - z, .012)
                        if xn[j, 2] < floor: xn[j, 2] = floor
                for j in range(n + 1):
                    for i in range(3): v[j, i] = min(25., max(-25., (xn[j, i] - x[j, i]) / dt)) * damp; x[j, i] = xn[j, i]
                    if j <= m and x[j, 2] <= floor + 1e-4: v[j, 0] *= .9; v[j, 1] *= .9


def rope(A, B, L, n, seg, loop=False, floor=.018, g=9.8, damp=.996, caps=(), rad=.02, its=14):
    """joints (F, n + 1, 3) from the far end B (0) to the sleeve A, and how much rope is out"""
    F = len(A); L = np.broadcast_to(np.asarray(L, float), (F,)).copy(); d = np.linalg.norm(A - B, axis=1); L = np.minimum(np.maximum(L, d * 1.004), n * seg * .9999); X = np.empty((F, n + 1, 3)); s = np.minimum(np.arange(n + 1) * seg, L[0]) / L[0]; sag = np.sqrt(max(L[0] ** 2 - d[0] ** 2, 0)) * .42; X[0] = B[0] + (A[0] - B[0]) * s[:, None]; X[0, :, 2] -= sag * 4 * s * (1 - s); X[0, :, 2] = np.maximum(X[0, :, 2], floor)
    ca = np.empty((F, len(caps), 3)); cb = np.empty((F, len(caps), 3))
    for i, c in enumerate(caps): ca[:, i], cb[:, i] = c[0], c[1]
    sub = round(300 / FPS); _rope(A.copy(), B.copy(), L, n, seg, X, loop, max(4, int(np.ceil(6 * FPS / F))) if loop else max(2, int(np.ceil(2 * FPS / F)) + 1), sub, its, g, damp, floor, rad, ca, cb, np.array([c[2] for c in caps], float), np.array([c[3] for c in caps], float), 1 / FPS / sub); return X, L


# ---------------------------------------------------------------- the person
class Person:
    def __init__(s, SK, heel=.088, tip=-.190, fist=(.385, .150), HL=.196, wide=.115):
        s.SK = SK; s.ix = SK.ix; P = lambda b: SK.P[SK.ix[b]]; s.P = P; s.HL = HL; s.fist = fist; s.heel, s.tip = heel, tip; s.foot0 = {sd: P(sd + 'Foot') * (1, 1, 0) for sd, _ in SIDES}; s.arm = np.linalg.norm(P('LeftLowerArm') - P('LeftUpperArm')) + np.linalg.norm(P('LeftHand') - P('LeftLowerArm')); s.log = {}; s.loop = False; s.oblique = 30.                                    # how far a shaft may lie across the palm
        s.HANG = {sd: v3(m * .315, -.035, .905) for sd, m in SIDES}                              # wrist of an arm that hangs, relative to the ground in rest space

    BAND = (('Hips', .90, 1.05), ('Spine', 1.05, 1.15), ('Chest', 1.15, 1.29), ('UpperChest', 1.29, 1.52)); trunk = None

    def inside(s, S, P, pad=0., head=True):
        """depth of points P (F, n, 3) in the trunk or the head, thickened by pad, and the way out"""
        dep = np.zeros(P.shape[:2]); out = np.zeros(P.shape); Z, o = s.trunk
        for b, z0, z1 in s.BAND:
            i = s.ix[b]; D_ = S.D[:, i]; R = np.einsum('fji,fnj->fni', D_, P - S.X[:, None, i]) + s.SK.P[i]; m = (R[..., 2] > z0 - .012) & (R[..., 2] < z1 + .012); w, c, h = (np.interp(R[..., 2], Z, o[:, k]) for k in range(3)); w, h = w + pad, h + pad; x, y = R[..., 0] / w, (R[..., 1] - c) / h; q = np.sqrt(x * x + y * y); d = np.where(m & (q < 1), (1 - q) * np.minimum(w, h), 0); g = nrm(np.stack([x / w, y / h, 0 * x], -1)); k = d > dep; dep = np.where(k, d, dep); out = np.where(k[..., None], np.einsum('fij,fnj->fni', D_, g), out)
        if head: i = s.ix['Head']; D_ = S.D[:, i]; R = np.einsum('fji,fnj->fni', D_, P - S.X[:, None, i]) - v3(0, -.004, .105); r = v3(.080, .102, .120) + pad; q = np.sqrt(((R / r) ** 2).sum(-1)); d = np.where(q < 1, (1 - q) * r[0], 0); k = d > dep; dep = np.where(k, d, dep); out = np.where(k[..., None], np.einsum('fij,fnj->fni', D_, nrm(R / r / r)), out)
        return dep, out

    def steady(s, S, o, W, pole, sig=2.2):
        """the bending direction of a two-bone limb from o to W, carried smoothly over moments in which the wish points along the limb"""
        dn = nrm(W - o); q = pole - dn * (pole * dn).sum(1)[:, None]; k = smooth(.15, .45, np.linalg.norm(q, axis=1) / (np.linalg.norm(pole, axis=1) + 1e-9))[:, None]
        if k.min() < 1: q = nrm(q) * k + nrm(blur(q, sig, s.loop)) * (1 - k)
        return nrm(q - dn * (q * dn).sum(1)[:, None])

    def swivel(s, S, sd, W, pole, loop=False, rad=(.046, .050, .050, .046, .042, .038), lim=110, stiff=1.):
        """turns the elbow round the line from shoulder to wrist until upper arm and forearm lie outside the body; the way through time is smooth"""
        if s.trunk is None: return pole
        F = S.F; sh = S.frame(sd + 'UpperArm')[1]; l1 = np.linalg.norm(s.P(sd + 'LowerArm') - s.P(sd + 'UpperArm')); l2 = np.linalg.norm(s.P(sd + 'Hand') - s.P(sd + 'LowerArm')); d = W - sh; L = np.clip(np.linalg.norm(d, axis=1), .05, (l1 + l2) * .985); dn = nrm(d); q0 = s.steady(S, sh, W, pole); q1 = np.cross(dn, q0); ca = np.clip((l1 * l1 + L * L - l2 * l2) / (2 * l1 * L), -1, 1); A = np.arange(-lim, lim + 1, 10.); C = np.empty((F, len(A))); r = (np.sqrt(1 - ca * ca) * l1)[:, None]
        for j, a in enumerate(np.radians(A)):
            el = sh + dn * (ca * l1)[:, None] + (q0 * np.cos(a) + q1 * np.sin(a)) * r; P = np.stack([sh + (el - sh) * .60, sh + (el - sh) * .82, el, el + (W - el) * .25, el + (W - el) * .5, el + (W - el) * .75], 1); dep = np.zeros(F)
            for k, pr in enumerate(rad): e = s.inside(S, P[:, k:k + 1], pr * .9)[0][:, 0]; dep = dep + e * e
            C[:, j] = dep * 9000 + stiff * (A[j] / 45) ** 2 + 6 * smooth(70, 130, abs(A[j]))
        if C[:, len(A) // 2].max() < .02: return q0
        n = F; C3 = np.concatenate([C, C, C]) if loop else C; N = len(C3); B = np.empty((N, len(A)), int); tr = ((A[:, None] - A[None]) / 10.) ** 2 * 1.1; c = C3[0].copy()                      # cheapest smooth way through time
        for f in range(1, N): m = c[:, None] + tr; B[f] = m.argmin(0); c = m.min(0) + C3[f]
        j = int(c.argmin()); w = np.empty(N)
        for f in range(N - 1, -1, -1): w[f] = A[j]; j = B[f, j] if f else j
        w = blur(w, 2.2, False); w = w[n:2 * n] if loop else w; g = np.exp(-(C - C.min(1, keepdims=True)) / .3) * np.exp(-((A[None] - w[:, None]) / 38.) ** 2); w = np.radians(blur((g * A).sum(1) / g.sum(1), 1.2, loop)); return calm(dn, q0 * np.cos(w)[:, None] + q1 * np.sin(w)[:, None], 2.6, loop)

    # ------------------------------------------------------------ torso and head
    def body(s, S, c):
        F = S.F; g = lambda k: np.broadcast_to(np.zeros(3) if c.get(k) is None else np.asarray(c[k], float), (F, 3)); S.turn('Root'); S.turn('Hips', pyr(g('hips')), move=g('pos')); tw = g('spine'); S.turn('Spine', pyr(tw * .30 + g('low'))); S.turn('Chest', pyr(tw * .36)); S.turn('UpperChest', pyr(tw * .34 + g('chest')))
        U = S.D[:, s.ix['UpperChest']]; H = pyr(g('look')); w = np.broadcast_to(c.get('gaze', 1.), (F,)); r = rlog(T_(U) @ H); a = np.linalg.norm(r, axis=1); lim = np.radians(78); r = r * (lim * np.tanh(a / lim) / (a + 1e-9) * w)[:, None]; R = rexp(r) @ pyr(g('head')); n = partial(R, .42); S.turn('Neck', n); S.turn('Head', T_(n) @ R)
        if 'LeftEye' in s.ix:
            for sd, m in SIDES: S.turn(sd + 'Eye', pyr(np.clip(g('eyes'), -22, 22)))

    # ------------------------------------------------------------ legs
    def leg(s, S, sd, q):
        """q: at (x, y, z of the ankle's shadow on the ground), yaw, pitch (+ heel up over the ball, - toes up over the heel), tip (+ up on the toe tips), toe (bend), knee (turn of the knee), low (knee towards the ground, 90 = lying on the belly), bank"""
        F = S.F; f = lambda k, d=0.: np.broadcast_to(np.asarray(d if q.get(k) is None else q[k], float), (F,)); m = 1 if sd == 'Left' else -1; A = s.P(sd + 'Foot'); o = s.foot0[sd]; at = np.broadcast_to(o if q.get('at') is None else np.asarray(q['at'], float), (F, 3)); ball = s.P(sd + 'Toes'); heel = v3(A[0], s.heel, 0); tp = v3(s.P(sd + 'Toes')[0], s.tip, 0); p, ti = f('pitch'), f('tip'); Rp = rx(p); Rt = rx(ti); piv = np.where((p > 0)[:, None], ball, heel); X = piv + mv(Rp, A - piv); X = tp + mv(Rt, X - tp); Rb = ry(f('bank') * m); R = rz(f('yaw')) @ Rb; X = at + mv(R, X - o)
        hy = np.degrees(np.arctan2(S.D[:, s.ix['Hips'], 1, 0], S.D[:, s.ix['Hips'], 0, 0])); hy = np.unwrap(hy, period=360); y = np.unwrap(f('yaw'), period=360); dy = (y - hy + 180) % 360 - 180; a = np.radians(f('low')); pole = mv(rz(hy + .55 * dy + f('knee')), np.stack([m * .10 + 0 * a, -np.cos(a), .12 * np.cos(a) - np.sin(a)], 1)); foot = R @ Rt @ Rp; pole = s.steady(S, S.frame(sd + 'UpperLeg')[1], X, np.broadcast_to(pole, X.shape), 1.5); L = S.ik(sd + 'UpperLeg', sd + 'LowerLeg', sd + 'Foot', X, pole, (1., 0, 0), soft=.992, end=foot, twist=.35); s.log[sd + 'Leg'] = L
        S.turn(sd + 'Toes', world=R @ Rt @ rx(np.minimum(p, 0) + f('toe')))

    # ------------------------------------------------------------ arms
    def clavicle(s, S, sd, W, extra):
        m = 1 if sd == 'Left' else -1; U = S.D[:, s.ix['UpperChest']]; X = S.X[:, s.ix['UpperChest']]; sh = X + mv(U, s.P(sd + 'UpperArm') - s.P('UpperChest')); d = mv(T_(U), W - sh); l = np.linalg.norm(d, axis=1); d = d / l[:, None]; e = np.degrees(np.arcsin(np.clip(d[:, 2], -1, 1))); a = np.degrees(np.arctan2(-d[:, 1], np.maximum(d[:, 0] * m, .08))); far = smooth(.35, .95, l / s.arm); up = np.where(e > 0, .32 * e, .075 * e) * far; fw = np.clip(a, -40, 110) * .20 * far * np.cos(np.radians(e)); S.turn(sd + 'Shoulder', pyr(np.stack([0 * e, -fw * m, -up * m], 1) + extra))

    def pole_of(s, S, sd, W, extra):
        """where the elbow wants to be for this place of the wrist"""
        m = 1 if sd == 'Left' else -1; U = S.D[:, s.ix['UpperChest']]; sh = S.frame(sd + 'UpperArm')[1]; d = nrm(mv(T_(U), W - sh)); hi, ac = np.clip(d[:, 2], 0, 1), np.clip(-m * d[:, 0], 0, 1); p = np.stack([m * (.72 + .1 * hi), .42 - 1.0 * hi - .45 * ac, -.70 + .45 * hi], 1); return mv(U, nrm(p) + extra)

    def grip(s, S, sd, c_, a, roll, pole, sig=2.):
        """wrist and hand rotation of a fist closed round a shaft: c_ = point on the shaft, a = direction the thumb points along it"""
        m = 1 if sd == 'Left' else -1; sh = S.frame(sd + 'UpperArm')[1]; l1 = np.linalg.norm(s.P(sd + 'LowerArm') - s.P(sd + 'UpperArm')); l2 = np.linalg.norm(s.P(sd + 'Hand') - s.P(sd + 'LowerArm')); gx, gz = s.fist[0] * s.HL, s.fist[1] * s.HL; perp = lambda v: nrm(v - a * (v * a).sum(1)[:, None]); f = perp(c_ - sh)
        ob = np.radians(s.oblique); h0 = 0.
        for k in range(12):
            p = np.cross(f, a) * m; p = nrm(p); w = c_ - f * gx - p * gz; d = w - sh; L = np.clip(np.linalg.norm(d, axis=1), .05, (l1 + l2) * .995); dn = nrm(d); q = nrm(pole - dn * (pole * dn).sum(1)[:, None]); ca = np.clip((l1 * l1 + L * L - l2 * l2) / (2 * l1 * L), -1, 1); el = sh + (dn * ca[:, None] + q * np.sqrt(1 - ca * ca)[:, None]) * l1; fa = nrm(w - el); g = perp(fa); h = np.arctan2((fa * a).sum(1), np.maximum((fa * g).sum(1), 1e-3)); h = .5 * h0 + .5 * ob * np.tanh(.75 * h / ob); h0 = h; f0 = nrm(.6 * perp(f) + .4 * g); f = f0 * np.cos(h)[:, None] + a * np.sin(h)[:, None]
        if sig: f0 = calm(a, f0, sig, s.loop); h = blur(h, sig, s.loop); f = f0 * np.cos(h)[:, None] + a * np.sin(h)[:, None]
        f = mv(rot(a, np.radians(roll) * m), f); p = nrm(np.cross(f, a) * m); return c_ - f * gx - p * gz, basis(f, p) @ basis(v3(m, 0, 0), v3(0, 0, -1)).T

    def arm_to(s, S, sd, W, R, pole): m = 1 if sd == 'Left' else -1; s.log[sd + 'Arm'] = S.ik(sd + 'UpperArm', sd + 'LowerArm', sd + 'Hand', W, pole, v3(0, 0, -m), soft=.97, end=R, twist=.55)

    def free(s, S, sd, q):
        """open hand: at = wrist, fd = where the fingers point, pl = where the palm looks; sp = 'world', 'chest' (moves with the upper chest) or 'hips'"""
        F = S.F; m = 1 if sd == 'Left' else -1; at = np.broadcast_to(np.asarray(s.HANG[sd] if q.get('at') is None else q['at'], float), (F, 3)); fd = np.broadcast_to(np.asarray((m * .06, -.10, -1.) if q.get('fd') is None else q['fd'], float), (F, 3)); pl = np.broadcast_to(np.asarray((-m, .12, 0.) if q.get('pl') is None else q['pl'], float), (F, 3)); sp = q.get('sp', 'chest')
        if sp == 'world': return at, nrm(fd), nrm(pl)
        b = s.ix['UpperChest' if sp == 'chest' else 'Hips']; U = S.D[:, b]; return S.X[:, b] + mv(U, at - s.SK.P[b]), nrm(mv(U, fd)), nrm(mv(U, pl))

    def hand(s, S, sd, q, weapon=None, fix=False):
        """q: free part (see free), grip = share of the fist on the weapon 0..1, z = place on the shaft, flip = -1 thumb towards the butt, roll, pole (extra pull of the elbow), curl, clav. returns the shift the weapon needs so that it stays in the fist"""
        F = S.F; f = lambda k, d=0.: np.broadcast_to(np.asarray(d if q.get(k) is None else q[k], float), (F,)); v = lambda k: np.broadcast_to(np.zeros(3) if q.get(k) is None else np.asarray(q[k], float), (F, 3)); m = 1 if sd == 'Left' else -1; w = f('grip', 0. if weapon is None else 1.); W, fd, pl = s.free(S, sd, q); Rf = basis(fd, pl) @ basis(v3(m, 0, 0), v3(0, 0, -1)).T; z = f('z')
        rel = q.get('release', 0.) if weapon is not None else 0.; ev = np.where((w[:-1] > .995) & (w[1:] <= .995))[0] if rel else []
        if weapon is not None: Xw, Rw = weapon; cg = Xw + Rw[..., 2] * z[:, None]; tgt = W * (1 - w[:, None]) + cg * w[:, None]
        else: tgt = W
        for a in ev: w = np.where((np.arange(F) > a) & (np.arange(F) <= a + max(1, np.argmax(np.r_[w[a + 1:] > .995, True]))), 0., w); tgt = np.where((np.arange(F) > a)[:, None] & (w < .5)[:, None], W, tgt)
        s.clavicle(S, sd, tgt, v('clav')); po = s.pole_of(S, sd, tgt, v('pole')); cu = np.broadcast_to(np.asarray((14, 20, 26, 32) if q.get('curl') is None else q['curl'], float), (F, 4)); sh = None; k = smooth(0, 1, w) if weapon is not None else np.zeros(F); W0 = W; Rf0 = Rf
        if weapon is not None and w.max() > 0:
            for it in range(2):
                wg, Rg = s.grip(S, sd, cg, Rw[..., 2] * f('flip', 1.)[:, None], f('roll'), po)
                for a in ev: W0, Rf0 = s.let_go(S, W0 if it == 0 else W00, Rf0 if it == 0 else Rf00, wg, Rg, a, rel, w)
                if it == 0: W00, Rf00 = (W, Rf) if len(ev) else (W0, Rf0)
                W = W0 * (1 - k)[:, None] + wg * k[:, None]
                if it == 0: po = s.swivel(S, sd, W, po, s.loop, stiff=q.get('stiff', 1.))
            Rf = between_rot(s.relax(S, sd, W0, Rf0, po), Rg, k); tight = f('tight', 1.); cu = cu * (1 - k)[:, None] + k[:, None] * np.array([56, 60, 62, 62.]) * tight[:, None]
        else: po = s.swivel(S, sd, W, po, s.loop, stiff=q.get('stiff', 1.)); Rf = s.relax(S, sd, W, Rf0, po)
        s.arm_to(S, sd, W, Rf, po); s.fingers(S, sd, cu, f('spread', 3.), f('thumb', np.nan), w)
        if weapon is not None: i = s.ix[sd + 'Hand']; sh = (S.X[:, i] - W) * (w > .5)[:, None]; s.log[sd + 'Off'] = np.linalg.norm(S.X[:, i] - W, axis=1) * (w > .98); e = s.ix[sd + 'LowerArm']; fa = nrm(S.X[:, i] - S.X[:, e]); hd = mv(S.D[:, i], v3(m, 0, 0)); s.log[sd + 'Wrist'] = np.degrees(np.arccos(np.clip((fa * hd).sum(1), -1, 1)))
        return sh

    def let_go(s, S, W, R, wg, Rg, a, T, w):
        """the free way (W, R) of a hand that opened after frame a: it starts from the last grip with the speed it had there, in the space of the chest, and joins the free way after T seconds"""
        F = S.F; b = s.ix['UpperChest']; U, X = S.D[:, b], S.X[:, b]; loc = lambda P: mv(T_(U), P - X); g = loc(wg); v = (g[a] - g[max(a - 2, 0)]) / (min(a, 2) / FPS + 1e-9); v = v * min(1., 3.2 / (np.linalg.norm(v) + 1e-9)); x = np.maximum(np.arange(F) - a, 0) / FPS; tau = .055; q = g[a] + v * (tau * (1 - np.exp(-x / tau)))[:, None]; k = smooth(0, T, x); on = (np.arange(F) > a) & (w < .5)
        W1 = X + mv(U, q * (1 - k)[:, None] + loc(W) * k[:, None]); R0 = U @ (U[a].T @ Rg[a]); R1 = between_rot(R0, R, k); return np.where(on[:, None], W1, W), np.where(on[:, None, None], R1, R)

    def relax(s, S, sd, W, R, pole, a0=34., a1=62.):
        """turns a free hand towards its forearm where the wrist would bend by more than a joint allows"""
        m = 1 if sd == 'Left' else -1; sh = S.frame(sd + 'UpperArm')[1]; l1 = np.linalg.norm(s.P(sd + 'LowerArm') - s.P(sd + 'UpperArm')); l2 = np.linalg.norm(s.P(sd + 'Hand') - s.P(sd + 'LowerArm')); d = W - sh; L = np.clip(np.linalg.norm(d, axis=1), .05, (l1 + l2) * .985); dn = nrm(d); q = nrm(pole - dn * (pole * dn).sum(1)[:, None]); ca = np.clip((l1 * l1 + L * L - l2 * l2) / (2 * l1 * L), -1, 1); fa = nrm(sh + dn * L[:, None] - sh - (dn * ca[:, None] + q * np.sqrt(1 - ca * ca)[:, None]) * l1); hd = mv(R, v3(m, 0, 0)); x = np.cross(hd, fa); sn_ = np.linalg.norm(x, axis=1); a = np.degrees(np.arctan2(sn_, (hd * fa).sum(1))); b = np.where(a > a0, a0 + (a1 - a0) * np.tanh((a - a0) / (a1 - a0)), a); return rexp(x / (sn_ + 1e-9)[:, None] * np.radians(a - b)[:, None]) @ R

    def fingers(s, S, sd, curl, spread, thumb, w):
        """curl: flexion of the four fingers in degrees; the thumb closes with them and lies across a held shaft"""
        SK, m = s.SK, 1 if sd == 'Left' else -1; ax = v3(0, m, 0)
        for j, f in enumerate(FING):
            for i, (n, g) in enumerate((('Proximal', .95), ('Intermediate', 1.20), ('Distal', .72))):
                Q = rot(ax, np.radians(curl[:, j] * g)); Q = rot(v3(0, 0, -m), np.radians(spread * (1.5 - j) * smooth(70, 10, curl[:, j]))) @ Q if i == 0 else Q; S.turn(f'{sd}{f}{n}', Q)
        th = np.where(np.isfinite(thumb), thumb, curl[:, 0] * .62); d = nrm(SK.P[SK.ix[sd + 'ThumbDistal']] - SK.P[SK.ix[sd + 'ThumbProximal']]); fl = nrm(np.cross(d, v3(m * .75, .15, .55))); op = 14 + 34 * smooth(5, 60, th); S.turn(sd + 'ThumbMetacarpal', rot(nrm(SK.P[SK.ix[sd + 'Hand']] - SK.P[SK.ix[sd + 'MiddleProximal']]) * -m, np.radians(op)) @ rot(fl, np.radians(6 + .30 * th))); S.turn(sd + 'ThumbProximal', rot(fl, np.radians(8 + .62 * th))); S.turn(sd + 'ThumbDistal', rot(fl, np.radians(6 + .85 * th)))


# ---------------------------------------------------------------- steps
def stride(t, T, v, duty, down, x, yaw=0., td=-20., off=50., lift=.055, ahead=.5, loop=True, toe=0., early=0.):
    """one foot of a steady gait on the spot. T: cycle, v: ground speed, duty: share on the ground, down: moment of touch-down, x: track, td / off: foot angle at heel strike and push-off"""
    u = np.mod(t - down, T) / T; st = duty * T * v; y0 = -st * ahead; Ts = (1 - duty) * T; on = u < duty; tau = u * T; ys = y0 + v * tau; q = np.clip((u - duty) / (1 - duty), 0, 1); ye = y0 + st; s3, s5 = q * q * (3 - 2 * q), q ** 3 * (10 - 15 * q + 6 * q * q); yw = ye + v * Ts * q - (st + v * Ts) * (.4 * s3 + .6 * s5); y = np.where(on, ys, yw)
    p_on = keys(np.clip(u / duty, 0, 1), [(0, td), (.16, 0), (.52, 0), (.80, off * .42), (1, off)]); p_sw = keys(q, [(0, off), (.18, off * 1.12), (.55, off * .25), (.86, td * 1.05), (1, td)]); z = lift * np.sin(np.pi * q) * (1 + early * (1 - 2 * q)) * (1 - on); return dict(at=np.stack([np.broadcast_to(x, t.shape), y, z], 1), yaw=np.broadcast_to(np.asarray(yaw, float), t.shape), pitch=np.where(on, p_on, p_sw), toe=np.where(on, 0, -toe * np.sin(np.pi * q))), on


# ---------------------------------------------------------------- tools for choreography
def put(S, b, X, D_):
    """places bone b anywhere in the world, whatever its parent does"""
    b = S.i(b); A, x = S.frame(b); p = S.sk.par[b]; w = 1. if p < 0 else S.ws(p)[:, None]; S.turn(b, world=D_, move=mv(T_(A), X - x))


class Feet:
    """feet that stand until they step. places are given for the BALL of the foot, so a turn of the foot is a pivot on the ball"""
    def __init__(s, PN, t, start, loop=None):
        s.PN, s.t = PN, t; s.tr = {}; s.ball0 = {sd: PN.P(sd + 'Toes') * (1, 1, 0) - PN.foot0[sd] for sd, _ in SIDES}
        for sd, _ in SIDES: a, y = start[sd]; s.tr[sd] = dict(b=[(0., np.asarray(a, float) * (1, 1, 0) + mv(rz(y), s.ball0[sd]))], y=[(0., y)], z=[], p=[(0., 0.)], tip=[(0., 0.)], toe=[(0., 0.)], on=[], knee=[(0., 0.)])

    def ball(s, sd): return s.tr[sd]['b'][-1][1]

    @staticmethod
    def cut(K, t0):
        """the track goes on from its value at t0: later keys are dropped, so two movements that touch each other never fight"""
        K = dedupe(K); v = float(keys(np.array([t0]), K)[0]); return [k for k in K if k[0] < t0 - 1e-6] + [(t0, v)]

    def step(s, sd, t0, t1, at=None, yaw=None, lift=.07, off=32., land=-12., d=None, ankle=None, toe=0.):
        """one step from t0 to t1: heel peels off, the foot flies, lands on the heel (land < 0) or on the ball (land > 0). at: ball, ankle: place of the ankle, d: shift"""
        q = s.tr[sd]; b0, y0 = q['b'][-1][1], q['y'][-1][1]; y1 = y0 if yaw is None else yaw; b1 = b0 if at is None and ankle is None and d is None else (np.asarray(at, float) if at is not None else (b0 + np.asarray(d, float) if d is not None else np.asarray(ankle, float) + mv(rz(y1), s.ball0[sd]))) * (1, 1, 0); T = t1 - t0; q['b'] += [(t0, b0), (t0 + .12 * T, b0 + .012 * (b1 - b0)), (t0 + .5 * T, b0 + .53 * (b1 - b0)), (t0 + .88 * T, b0 + .985 * (b1 - b0)), (t1, b1), (t1 + .012, b1)]; q['y'] += [(t0, y0), (t0 + .5 * T, .45 * y0 + .55 * y1), (t1, y1)]; q['z'].append((t0, t1, lift)); q['p'] = s.cut(q['p'], max(t0 - min(.10, .5 * T), 0.)) + [(t0 + .04 * T, off), (t0 + .30 * T, off * .8), (t0 + .85 * T, land), (t1, land), (t1 + .07, 0.)]
        if toe: q['toe'] += [(t0, 0.), (t0 + .5 * T, toe), (t1, 0.)]
        return s

    def pivot(s, sd, t0, t1, yaw, heel=9.):
        """turn on the ball with the heel just off the ground"""
        q = s.tr[sd]; q['y'] += [(t0, q['y'][-1][1]), (t1, yaw)]; q['p'] = s.cut(q['p'], t0) + [(t0 + .3 * (t1 - t0), heel), (t0 + .75 * (t1 - t0), heel), (t1, 0.)]; return s

    def heel(s, sd, *K):
        """heel lift keys (time, degrees)"""
        s.tr[sd]['p'] += list(K); return s

    def tip(s, sd, *K): s.tr[sd]['tip'] += list(K); return s

    def knee(s, sd, *K): s.tr[sd]['knee'] += list(K); return s

    def fly(s, sd, *K):
        """free path in the air: (time, ball x, y, z, pitch[, yaw])"""
        q = s.tr[sd]; q['b'] += [(k[0], v3(k[1], k[2], 0)) for k in K]; q.setdefault('zz', [(0., 0.)]); q['zz'] += [(k[0], k[3]) for k in K]; q['p'] += [(k[0], k[4]) for k in K]; q['y'] += [(k[0], k[5]) for k in K if len(k) > 5]; return s

    def ground(s, sd, t0, t1, at, move):
        """stands still in the world while the character travels: at = ball in the world, move(t) = way of the character"""
        T = np.unique(np.append(np.arange(t0, t1, .015), t1)); q = s.tr[sd]; q['b'] += [(x, np.asarray(at, float) * (1, 1, 0) - move(x)) for x in T]; q.setdefault('zz', [(0., 0.)]); q['zz'] += [(t0, 0.), (t1, 0.)]; return s

    def out(s, shift=None):
        """tracks for Person.leg; shift: extra motion of the ground (F,3)"""
        t = s.t; o = {}; s.on = {}
        for sd, _ in SIDES:
            q = s.tr[sd]; K = lambda k: keys(t, dedupe(q[k])); b, y = K('b'), K('y'); z = np.zeros(len(t))
            for a, e, l in q['z']: u = np.clip((t - a) / (e - a), 0, 1); z += l * np.sin(np.pi * u ** .8)
            if 'zz' in q: z = z + np.maximum(K('zz'), 0)
            at = b - mv(rz(y), s.ball0[sd]); at = at + np.stack([0 * t, 0 * t, z], 1); on = z < 1e-4; s.on[sd] = on
            if shift is not None: at = at + shift
            o[sd] = dict(at=at, yaw=y, pitch=K('p'), tip=K('tip'), toe=K('toe'), knee=K('knee'))
        return o


def dedupe(K):
    """sorted keys, the later one wins where two share a moment"""
    d = {}
    for a, v in K: d[round(float(a), 4)] = v
    return sorted(d.items())


def wkeys(t, K):
    """smooth path through orientations of a weapon: the direction of the shaft takes the short way from key to key and never dips, the blade turns round the shaft on top of that"""
    K = sorted(K, key=lambda k: k[0]); T = np.array([k[0] for k in K], float); W = np.array([k[1][:, 2] for k in K]); d = np.unique(np.round(np.concatenate([np.linspace(T[0], T[-1], max(2, int((T[-1] - T[0]) * 240)) + 1), T]), 6)); w = nrm(keys(d, list(zip(T, W)))); e = np.empty_like(w); e[0] = -K[0][1][:, 1]; _carry(np.ascontiguousarray(w), e); g = np.cross(w, e); a = []
    for x, R in K: i = int(np.argmin(abs(d - x))); b = -R[:, 1]; a.append(np.arctan2(b @ g[i], b @ e[i]))
    a = keys(d, list(zip(T, np.unwrap(a)))); b = e * np.cos(a)[:, None] + g * np.sin(a)[:, None]; R = frame_(w, b); i = np.clip(np.searchsorted(d, t), 1, len(d) - 1); u = np.clip((t - d[i - 1]) / (d[i] - d[i - 1]), 0, 1); return R[i - 1] @ partial(T_(R[i - 1]) @ R[i], u)


def swing(axis, w0, t, K):
    """keys for a weapon that sweeps in a plane: axis of the plane, first direction of the shaft, K = [(time, degrees)]. the blade always looks where the head is going. returns [(time, matrix)] with dense keys"""
    n = nrm(np.asarray(axis, float)); w0 = np.asarray(w0, float); w0 = nrm(w0 - n * (w0 @ n)); R0 = frame_(w0, np.cross(n, w0)); a, b = K[0][0], K[-1][0]; T = np.unique(np.round(np.concatenate([np.linspace(a, b, max(2, int(np.ceil((b - a) * 40)) + 1)), [k[0] for k in K]]), 5)); d = keys(T, K); return [(x, rot(n, np.radians(y)) @ R0) for x, y in zip(T, d)]


def aim(az, el): az, el = np.radians(az), np.radians(el); return np.stack([np.sin(az) * np.cos(el), -np.cos(az) * np.cos(el), np.sin(el) + 0 * az], -1)       # 0 = ahead, + = round to his left; el = up


def sweep(K, tau=.05):
    """keys for a strike given as the way of the weapon's head over a sphere: K = [(time, azimuth, elevation)]. the blade always looks where the head is going, in slow moments it keeps the line of the strike"""
    T = np.arange(K[0][0], K[-1][0] + 1e-6, 1 / 120); T[-1] = K[-1][0]; w = aim(keys(T, [(k[0], k[1]) for k in K]), keys(T, [(k[0], k[2]) for k in K])); v = np.gradient(w, T, axis=0); W = np.exp(-abs(T[:, None] - T[None]) / tau) * (np.linalg.norm(v, axis=1)[None] ** 1.5); out = []
    for i in range(0, len(T), 2):                                                               # tangents are carried along the path before they are averaged
        q = between(w, np.broadcast_to(w[i], w.shape)); b = (mv(q, nrm(v + 1e-9)) * W[i][:, None]).sum(0); out.append((T[i], frame_(w[i], b)))
    return out


def fit_weapon(PN, S, X, Rw, zR, zL, gR, gL, solid=1., rmax=.585, rmin=.24, its=26, spans=(-.90, .80), pad=.036, pts=None, floor=.03):
    """nudges the weapon so that both fists can reach it and the shaft stays outside the body. the correction is smoothed in time while it is sought, so the shaft never jumps from one side of the body to the other"""
    ix = PN.ix; F = S.F; u = ix['UpperChest']; U = S.D[:, u]; sh = {sd: S.X[:, u] + mv(U, PN.P(sd + 'UpperArm') + v3(m * .012, -.02, .01) - PN.P('UpperChest')) for sd, m in SIDES}; w = Rw[..., 2]; f = lambda a: np.broadcast_to(np.asarray(a, float), (F,)); z = dict(Right=f(zR), Left=f(zL)); g = dict(Right=f(gR), Left=f(gL)); X0 = X.copy(); C = np.zeros((F, 3)); Q = np.linspace(*spans, 35); so = f(solid); front = mv(S.D[:, ix['Chest']], v3(0, -1., 0)); i = np.arange(F)
    for k in range(its):
        X = X0 + C
        for sd, _ in SIDES: p = X + w * z[sd][:, None]; d = p - sh[sd]; l = np.linalg.norm(d, axis=1); X = X + d * ((np.clip(l, rmin, rmax) / l - 1) * g[sd])[:, None]
        if so.max() > 0: d, e = PN.inside(S, X[:, None] + w[:, None] * Q[None, :, None], pad); q = d ** 2 + 1e-12; e = (e * q[..., None]).sum(1) / q.sum(1)[:, None]; j = d.max(1); X = X + nrm(e + front * .3) * (j * so)[:, None]
        if pts is not None: X = X + np.maximum(f(floor) - (X[:, 2] + np.einsum('fj,pj->fp', Rw[:, 2], pts).min(1)), 0)[:, None] * UP
        C = X - X0; s_ = 2.6 * (1 - k / (its - 1)) + .6; C = blur(np.concatenate([C, C, C]) if PN.loop else C, s_)[F:2 * F] if PN.loop else blur(C, s_)
    X = X0 + C
    if pts is not None: X = X + np.maximum(f(floor) - (X[:, 2] + np.einsum('fj,pj->fp', Rw[:, 2], pts).min(1)), 0)[:, None] * UP
    PN.log['fit'] = np.linalg.norm(X - X0, axis=1); return X


def slide(PN, S, sd, X, Rw, z0, zo, g, free, lo=.115, hi=.60, n=11):
    """where the hand sd takes the shaft: near z0, but wherever the arm neither crosses the body nor stretches. zo: place of the other hand, g: grip, free: how freely it may slide 0..1. smooth in time"""
    F = S.F; f = lambda a: np.broadcast_to(np.asarray(a, float), (F,)); z0, zo, g, free = f(z0), f(zo), f(g), f(free)
    if (g * free).max() < .02 or PN.trunk is None: return z0
    m = 1 if sd == 'Left' else -1; sg = np.sign((zo - z0).mean()) or 1.; G_ = np.linspace(lo, hi, n); C = np.empty((F, n)); D_ = np.zeros((F, sum(1 for _ in range(1)))); l1 = np.linalg.norm(PN.P(sd + 'LowerArm') - PN.P(sd + 'UpperArm')); l2 = np.linalg.norm(PN.P(sd + 'Hand') - PN.P(sd + 'LowerArm')); A = np.radians(np.arange(-90, 91, 22.5)); R0 = S.D.copy(); X0 = S.X.copy(); dn0 = S.done.copy()
    for j, q in enumerate(G_):
        z = zo - sg * q; c = X + Rw[..., 2] * z[:, None]; PN.clavicle(S, sd, c, np.zeros((F, 3))); po = PN.pole_of(S, sd, c, np.zeros((F, 3))); W, _ = PN.grip(S, sd, c, Rw[..., 2], np.zeros(F), po, 0); sh = S.frame(sd + 'UpperArm')[1]; d = W - sh; L = np.linalg.norm(d, axis=1); over = np.maximum(L - (l1 + l2) * .97, 0); L = np.clip(L, .05, (l1 + l2) * .985); dn = nrm(d); q0 = nrm(po - dn * (po * dn).sum(1)[:, None]); q1 = np.cross(dn, q0); ca = np.clip((l1 * l1 + L * L - l2 * l2) / (2 * l1 * L), -1, 1); r = (np.sqrt(1 - ca * ca) * l1)[:, None]; best = np.full(F, 1e9)
        for a in A: el = sh + dn * (ca * l1)[:, None] + (q0 * np.cos(a) + q1 * np.sin(a)) * r; P = np.stack([sh + (el - sh) * .8, el, el + (W - el) * .3, el + (W - el) * .6, el + (W - el) * .9, W + (c - W) * .6], 1); e, _ = PN.inside(S, P, .045); best = np.minimum(best, (e ** 2).sum(1) * 9000 + (a / .9) ** 2)
        C[:, j] = (best + over ** 2 * 6000) * g + ((z - z0) / (.16 * np.maximum(free, .02))) ** 2
    S.D, S.X, S.done = R0, X0, dn0; N3 = np.concatenate([C, C, C]) if PN.loop else C; N = len(N3); st = G_[1] - G_[0]; tr = ((G_[:, None] - G_[None]) / st) ** 2 * 2.2; B = np.empty((N, n), int); c = N3[0].copy()
    for k in range(1, N): q = c[:, None] + tr; B[k] = q.argmin(0); c = q.min(0) + N3[k]
    j = int(c.argmin()); w = np.empty(N)
    for k in range(N - 1, -1, -1): w[k] = G_[j]; j = B[k, j] if k else j
    w = blur(w, 3.); w = w[F:2 * F] if PN.loop else w; k = smooth(0, .5, g) * smooth(0, .3, free); return z0 * (1 - k) + (zo - sg * w) * k


# ---------------------------------------------------------------- clips that follow each other share their pose
def pose_of(S, f):
    """pose of one frame relative to the parents: rotations, places, scales"""
    par = np.array(S.sk.par); p = np.maximum(par, 0); r = par < 0; D_, X = S.D[f], S.X[f]; L = T_(D_[p]) @ D_; x = mv(T_(D_[p]), X - X[p]); L[r], x[r] = D_[r], X[r]; return L, x, S.S[f].copy()


def meet(S, a=None, b=None, n=10, slow=(), ns=16, rope_=(), far=.30):
    """bends the first and the last frames of a clip so that it begins in pose a and ends in pose b exactly; the difference fades out over n frames (ns for cloth and hair). a chain that would have to travel further than `far` is left to itself"""
    sk = S.sk; F = S.F; par = np.array(sk.par); LD = np.empty_like(S.D); XL = np.empty_like(S.X)
    for i, p in enumerate(par): LD[:, i] = S.D[:, i] if p < 0 else T_(S.D[:, p]) @ S.D[:, i]; XL[:, i] = S.X[:, i] if p < 0 else mv(T_(S.D[:, p]), S.X[:, i] - S.X[:, p])
    N = np.full(sk.n, n); N[list(slow)] = ns; N[list(rope_)] = ns; ch = np.zeros(sk.n, bool); ch[list(rope_)] = True
    for pose, end in ((a, 0), (b, F - 1)):
        if pose is None: continue
        L, x, sc = pose; E = T_(LD[end]) @ L; dx = x - XL[end]; ds = sc - S.S[end]; ok = np.ones(sk.n, bool)
        if ch.any() and np.linalg.norm(dx[ch], axis=1).max() > far: ok[ch] = False
        w = rlog(E); u = np.clip(abs(np.arange(F) - end)[:, None] / np.minimum(N, F - 1)[None], 0, 1); k = ((1 - u) ** 2 * (1 + 2 * u)) * ok[None]
        for i in range(sk.n):
            m = np.where(k[:, i] > 0)[0]
            if len(m) and (np.abs(w[i]).max() > 1e-7 or np.abs(dx[i]).max() > 1e-7 or abs(ds[i]) > 1e-7): LD[m, i] = LD[m, i] @ rexp(w[i][None] * k[m, i][:, None]); XL[m, i] = XL[m, i] + dx[i] * k[m, i][:, None]; S.S[m, i] = S.S[m, i] + ds[i] * k[m, i]
    D0, X0 = S.D[:, ch].copy(), S.X[:, ch].copy()
    for i, p in enumerate(par): S.D[:, i] = LD[:, i] if p < 0 else S.D[:, p] @ LD[:, i]; S.X[:, i] = XL[:, i] if p < 0 else S.X[:, p] + mv(S.D[:, p], XL[:, i])
    if ch.any():                                                                               # links are carried over in the world, or they would swing with the arm
        D1, X1 = S.D[:, ch].copy(), S.X[:, ch].copy(); S.D[:, ch], S.X[:, ch] = D0, X0; u = np.arange(F)
        for pose, end in ((a, 0), (b, F - 1)):
            if pose is None or np.linalg.norm(X1[end] - X0[end], axis=1).max() > far: continue
            q = np.clip(abs(u - end) / min(ns, F - 1), 0, 1); k = (1 - q) ** 2 * (1 + 2 * q); S.X[:, ch] += (X1[end] - X0[end])[None] * k[:, None, None]; w = rlog(T_(D0[end]) @ D1[end]); S.D[:, ch] = S.D[:, ch] @ rexp(w[None] * k[:, None, None])
    return S


class Poses:
    """poses in which clips meet, solved once and kept on disk until one of the sources changes. want: names of loops, or (clip, seconds)"""
    def __init__(s, path, files, want, solve): s.path, s.files, s.want, s.solve = path, files, want, solve; s.d = None

    def load(s):
        import hashlib, os, pickle
        if s.d is None:
            h = hashlib.md5(b''.join(open(f, 'rb').read() for f in s.files)).hexdigest()
            if os.path.exists(s.path):
                q = pickle.load(open(s.path, 'rb'))
                if q[0] == h: s.d = q[1]
            if s.d is None:
                s.d = {}
                for w in s.want: n, x = w if isinstance(w, tuple) else (w, 0.); S = s.solve(n); s.d[w] = pose_of(S, int(round(x * FPS)))
                pickle.dump((h, s.d), open(s.path + f'.{os.getpid()}', 'wb')); os.replace(s.path + f'.{os.getpid()}', s.path)
        return s.d
