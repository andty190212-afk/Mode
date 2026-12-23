"""skeletons and clips. model space: x = character's left, -y = forward, z = up. pitch + = lean forward, yaw + = turn left, roll + = lean left"""
import numpy as np
from scipy.interpolate import PchipInterpolator
v3 = lambda *a: np.array(a, float)
C2G = np.array([[1., 0, 0], [0, 0, 1.], [0, -1., 0]])                                            # model space -> glTF (y up, z forward)


# ---------------------------------------------------------------- rotations (vectorised: leading axes free)
def nrm(a, ax=-1): return a / (np.linalg.norm(a, axis=ax, keepdims=True) + 1e-12)


def rot(axis, ang):
    """rotation matrices about axis (…,3) by ang radians"""
    a = nrm(np.asarray(axis, float)); ang = np.asarray(ang, float); a, _ = np.broadcast_arrays(a, ang[..., None] * np.ones(3)); c, s = np.cos(ang), np.sin(ang); x, y, z = a[..., 0], a[..., 1], a[..., 2]; C = 1 - c
    return np.stack([np.stack([c + x * x * C, x * y * C - z * s, x * z * C + y * s], -1), np.stack([y * x * C + z * s, c + y * y * C, y * z * C - x * s], -1), np.stack([z * x * C - y * s, z * y * C + x * s, c + z * z * C], -1)], -2)


def pyr(p):
    """(…,3) pitch, yaw, roll in degrees -> yaw * pitch * roll"""
    p = np.radians(np.asarray(p, float)); return rot((0, 0, 1.), p[..., 1]) @ rot((1., 0, 0), p[..., 0]) @ rot((0, 1., 0), p[..., 2])


def basis(a, b):
    """orthonormal frame with first axis a, second axis near b (columns)"""
    x = nrm(np.asarray(a, float)); b = np.asarray(b, float); x, b = np.broadcast_arrays(x, b); y = nrm(b - x * (b * x).sum(-1, keepdims=True)); return np.stack([x, y, np.cross(x, y)], -1)


T_ = lambda R: np.swapaxes(R, -1, -2)
mv = lambda R, v: (R @ np.asarray(v, float)[..., None])[..., 0]


def m2q(R):
    """matrices -> quaternions x y z w, continuous along the first axis"""
    R = np.asarray(R, float); sh = R.shape[:-2]; R = R.reshape(-1, 3, 3); t = np.trace(R, axis1=1, axis2=2); q = np.empty((len(R), 4))
    K = np.stack([1 + R[:, 0, 0] - R[:, 1, 1] - R[:, 2, 2], 1 - R[:, 0, 0] + R[:, 1, 1] - R[:, 2, 2], 1 - R[:, 0, 0] - R[:, 1, 1] + R[:, 2, 2], 1 + t], 1); i = K.argmax(1); s = np.sqrt(np.maximum(K[np.arange(len(R)), i], 1e-12)) * 2
    a, b, c = R[:, 2, 1] - R[:, 1, 2], R[:, 0, 2] - R[:, 2, 0], R[:, 1, 0] - R[:, 0, 1]; xy, xz, yz = R[:, 0, 1] + R[:, 1, 0], R[:, 0, 2] + R[:, 2, 0], R[:, 1, 2] + R[:, 2, 1]
    A = [np.stack([s / 4, xy / s, xz / s, a / s], 1), np.stack([xy / s, s / 4, yz / s, b / s], 1), np.stack([xz / s, yz / s, s / 4, c / s], 1), np.stack([a / s, b / s, c / s, s / 4], 1)]
    for k in range(4): q[i == k] = A[k][i == k]
    q = nrm(q).reshape(*sh, 4)
    if len(sh) >= 1:
        f = np.where((q[1:] * q[:-1]).sum(-1) < 0, -1., 1.); q[1:] *= np.cumprod(f, 0)[..., None]
    return q


def q2m(q):
    x, y, z, w = np.moveaxis(nrm(np.asarray(q, float)), -1, 0); return np.stack([np.stack([1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)], -1), np.stack([2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)], -1), np.stack([2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)], -1)], -2)


def between(a, b):
    """shortest rotation taking direction a to direction b"""
    a, b = np.broadcast_arrays(nrm(np.asarray(a, float)), nrm(np.asarray(b, float))); c = np.cross(a, b); d = (a * b).sum(-1); l = np.linalg.norm(c, axis=-1); ax = np.where((l > 1e-8)[..., None], c / (l[..., None] + 1e-15), v3(1, 0, 0)); return rot(ax, np.arctan2(l, d))


def rlog(R):
    q = m2q(R[None])[0] if R.ndim == 2 else m2q(R); q = np.where(q[..., 3:] < 0, -q, q); s = np.linalg.norm(q[..., :3], axis=-1, keepdims=True); return q[..., :3] / (s + 1e-12) * 2 * np.arctan2(s, q[..., 3:])


def rexp(w): a = np.linalg.norm(w, axis=-1); return rot(np.where((a > 1e-9)[..., None], w, v3(1, 0, 0)), a)


def partial(R, k): return rexp(rlog(R) * np.asarray(k)[..., None] if np.ndim(k) else rlog(R) * k)


# ---------------------------------------------------------------- key frames
def keys(t, K, loop=None):
    """monotone cubic through (time, value) keys; values scalar or vector. loop = period for seamless cycles"""
    K = sorted(K, key=lambda k: k[0]); T = np.array([k[0] for k in K], float); V = np.array([np.asarray(k[1], float) for k in K])
    if loop:
        m = T < loop - 1e-6; T, V = T[m], V[m]; n = len(T)
        if n == 1: return np.broadcast_to(V[0], (len(np.atleast_1d(t)),) + V.shape[1:]).copy()
        T = np.concatenate([T - 2 * loop, T - loop, T, T + loop, T + 2 * loop]); V = np.concatenate([V] * 5); return PchipInterpolator(T, V, axis=0)(np.mod(t, loop))
    if len(T) == 1: return np.broadcast_to(V[0], (len(np.atleast_1d(t)),) + V.shape[1:]).copy()
    return PchipInterpolator(T, V, axis=0)(np.clip(t, T[0], T[-1]))


def smooth(a, b, x): u = np.clip((np.asarray(x, float) - a) / (b - a), 0, 1); return u * u * (3 - 2 * u)


def blur(x, s, loop=False):
    """gaussian smoothing over frames"""
    from scipy.ndimage import gaussian_filter1d
    return gaussian_filter1d(x, s, axis=0, mode='wrap' if loop else 'nearest')


# ---------------------------------------------------------------- skeleton
class Skel:
    def __init__(self): self.names, self.par, self.G, self.tail = [], [], [], []

    def add(self, name, parent, pos, R=None, tail=None):
        """pos: joint in model space; R: rest orientation in model space (columns); tail: end point, for display and springs"""
        self.names.append(name); self.par.append(-1 if parent is None else self.names.index(parent)); M = np.eye(4); M[:3, 3] = pos
        if R is None:
            if tail is not None: d = nrm(np.asarray(tail, float) - pos); ref = v3(0, -1, 0) if abs(d[1]) < .9 else v3(0, 0, 1); x = nrm(np.cross(d, ref)); R = np.stack([x, d, np.cross(x, d)], 1)   # y along the bone
            else: R = C2G.T
        M[:3, :3] = R; self.G.append(M); self.tail.append(None if tail is None else np.asarray(tail, float)); return len(self.names) - 1

    def done(self):
        self.G = np.array(self.G); self.n = len(self.names); self.ix = {k: i for i, k in enumerate(self.names)}; self.P = self.G[:, :3, 3]; self.R = self.G[:, :3, :3]
        for i in range(self.n):
            if self.tail[i] is None:
                c = [j for j in range(self.n) if self.par[j] == i]; self.tail[i] = self.P[c[0]] if c else self.P[i] + self.R[i][:, 1] * .1
        self.inv = np.linalg.inv(self.G); self.off = np.array([self.P[i] - (self.P[p] if p >= 0 else 0) for i, p in enumerate(self.par)]); return self


class Solve:
    """poses for F frames. D: world rotation away from rest, X: joint positions, S: scale"""
    def __init__(self, sk, t): self.sk = sk; self.t = np.asarray(t, float); F = len(self.t); self.F = F; self.D = np.tile(np.eye(3), (F, sk.n, 1, 1)); self.X = np.tile(sk.P, (F, 1, 1)); self.S = np.ones((F, sk.n)); self.done = np.zeros(sk.n, bool)

    def i(self, b): return self.sk.ix[b] if isinstance(b, str) else b

    def ws(self, b):
        """scale of bone b in the world: its own times all its parents'"""
        w = self.S[:, b]; p = self.sk.par[b]
        while p >= 0: w = w * self.S[:, p]; p = self.sk.par[p]
        return w

    def frame(self, b):
        """where bone b sits before its own rotation: parent's rotation and joint position"""
        b = self.i(b); p = self.sk.par[b]
        if p < 0: return np.tile(np.eye(3), (self.F, 1, 1)), np.tile(self.sk.P[b], (self.F, 1))
        return self.D[:, p], self.X[:, p] + mv(self.D[:, p] * self.ws(p)[:, None, None], self.sk.off[b])

    def turn(self, b, Q=None, move=None, world=None):
        """rotate by Q (in rest-aligned axes) on top of the parent; move: extra shift in parent's axes; world: absolute rotation"""
        b = self.i(b); A, x = self.frame(b); self.D[:, b] = np.broadcast_to(world, (self.F, 3, 3)) if world is not None else (A if Q is None else A @ np.broadcast_to(Q, (self.F, 3, 3))); self.X[:, b] = x if move is None else x + mv(A, np.broadcast_to(move, (self.F, 3))); self.done[b] = True; return self

    def rest(self):
        """everything untouched simply follows its parent"""
        for b in range(self.sk.n):
            if not self.done[b]: self.turn(b)
        return self

    def refresh(self, b0):
        """children follow after a parent was changed again (keeps local rotations)"""
        pass

    def ik(self, b1, b2, b3, target, pole, hinge, soft=.985, end=None, twist=.5, unroll=True):
        """two-bone chain: joint of b3 reaches target, middle joint bends towards `pole` (direction, world); hinge: rest axis of the middle joint"""
        b1, b2, b3 = map(self.i, (b1, b2, b3)); sk = self.sk; A, x0 = self.frame(b1); u1 = sk.P[b2] - sk.P[b1]; u2 = sk.P[b3] - sk.P[b2]; l1, l2 = np.linalg.norm(u1), np.linalg.norm(u2); target = np.broadcast_to(np.asarray(target, float), (self.F, 3)); d = target - x0; L = np.linalg.norm(d, axis=1); mx = (l1 + l2)
        k = soft * mx; Lc = np.where(L > k, k + (mx * .9995 - k) * (1 - np.exp(-(L - k) / (mx * .9995 - k))), L); Lc = np.maximum(Lc, abs(l1 - l2) * 1.02 + 1e-4); dn = d / L[:, None]; pole = np.broadcast_to(np.asarray(pole, float), (self.F, 3)); q = pole - dn * (pole * dn).sum(1)[:, None]; q = nrm(q)
        ca = np.clip((l1 * l1 + Lc * Lc - l2 * l2) / (2 * l1 * Lc), -1, 1); sa = np.sqrt(1 - ca * ca); d1 = dn * ca[:, None] + q * sa[:, None]; knee = x0 + d1 * l1; tip = x0 + dn * Lc[:, None]; d2 = nrm(tip - knee); n = nrm(np.cross(q, dn))
        h = np.asarray(hinge, float); B1 = basis(u1, h); B2 = basis(u2, h); self.D[:, b1] = basis(d1, n) @ B1.T; self.X[:, b1] = x0; self.D[:, b2] = basis(d2, n) @ B2.T; self.X[:, b2] = knee; self.X[:, b3] = tip
        if end is None: self.D[:, b3] = self.D[:, b2]
        else:
            end = np.broadcast_to(end, (self.F, 3, 3)); self.D[:, b3] = end
            if twist:                                                                          # part of the wrist's twist runs up the forearm
                q_ = m2q(T_(self.D[:, b2]) @ end); u = nrm(u2); a = 2 * np.arctan2((q_[:, :3] * u).sum(1), q_[:, 3]); a = (a + np.pi) % (2 * np.pi) - np.pi; a = np.unwrap(a) if unroll else a; self.D[:, b2] = self.D[:, b2] @ rot(u, a * twist)
        self.done[[b1, b2, b3]] = True; return L / mx

    def local(self):
        """local rotations and positions as stored in the file"""
        sk = self.sk; G = self.D @ sk.R; R = G.copy(); P = self.X.copy(); C = C2G
        for b, p in enumerate(sk.par):
            if p < 0: R[:, b] = C @ G[:, b]; P[:, b] = mv(np.broadcast_to(C, (self.F, 3, 3)), self.X[:, b])
            else: R[:, b] = T_(G[:, p]) @ G[:, b]; P[:, b] = mv(T_(G[:, p]), self.X[:, b] - self.X[:, p]) / self.ws(p)[:, None]
        return R, P

    def skin(self):
        """3x4 skinning matrices in model space"""
        M = np.empty((self.F, self.sk.n, 3, 4)); A = self.D * np.stack([self.ws(b) for b in range(self.sk.n)], 1)[..., None, None]; M[..., :3] = A; M[..., 3] = self.X - mv(A, self.sk.P); return M


# ---------------------------------------------------------------- soft followers
def spring(target, k=60., c=9., x0=None, loop=False, fps=30, sub=6, pre=0, force=None):
    """second-order follower of a moving point (F,3)"""
    F = len(target); reps = 4 if loop else 1; x = target[0].copy() if x0 is None else x0.copy(); v = np.zeros_like(x); out = np.empty_like(target); dt = 1 / fps / sub
    for r in range(reps):
        for f in range(F):
            a = target[f]; b = target[(f + 1) % F] if (loop or f + 1 < F) else target[f]; out[f] = x
            for s in range(sub):
                tg = a + (b - a) * (s + .5) / sub; ac = k * (tg - x) - c * v
                if force is not None: ac = ac + force[f]
                v = v + ac * dt; x = x + v * dt
    return out


def chain(S, bones, k=(70., 45.), c=(8., 6.), limit=40., grav=0., loop=False, wind=None, stiff=0., base=None, fps=30, floor=None, stop=()):
    """springy bone chain: every tail lags behind the pose its parent asks for. floor: the tails stay above this height. stop: (direction in rest space, how far the unit direction may lean that way), e.g. hair in front of a face"""
    sk = S.sk; F = S.F
    for j, b in enumerate(bones):
        b = S.i(b); A, x = S.frame(b); Q = np.tile(np.eye(3), (F, 1, 1)) if base is None else np.broadcast_to(base[j], (F, 3, 3)); A = A @ Q; u = sk.tail[b] - sk.P[b]; l = np.linalg.norm(u); want = x + mv(A, u); f = np.zeros((F, 3)); f[:, 2] -= grav
        if wind is not None: f = f + wind
        kk = k[min(j, len(k) - 1)]; cc = c[min(j, len(c) - 1)]; f = f - np.array([0, 0, -grav]) * 0; p = spring(want, kk, cc, loop=loop, force=f, x0=want[0] + f[0] / kk, fps=fps, sub=max(2, round(180 / fps)));
        if floor is not None:
            e = nrm(p - x); m = x[:, 2] + e[:, 2] * l < floor; z = np.clip((floor - x[:, 2]) / l, -.99, .99); h = np.linalg.norm(e[:, :2], axis=1) + 1e-9; g = np.concatenate([e[:, :2] * (np.sqrt(1 - z * z) / h)[:, None], z[:, None]], 1); p = np.where(m[:, None], x + g * l, p)
        if len(stop): e = p - want; r = np.linalg.norm(e, axis=1)[:, None] + 1e-12; p = want + e / r * (.8 * l) * np.tanh(r / (.8 * l))         # a hard blow bends the lock, it never turns it inside out
        d = nrm(p - x); w0 = nrm(want - x)
        for n_, li in stop: q = mv(A @ np.swapaxes(Q, 1, 2), np.asarray(n_, float)); e = ((d - w0) * q).sum(1); d = nrm(d + (np.where(e > 0, li * np.tanh(e / li), e) - e)[:, None] * q)
        ang = np.arccos(np.clip((d * nrm(want - x)).sum(1), -1, 1)); lim = np.radians(limit); q = lim * np.tanh(ang / lim); R = between(want - x, d); R = rexp(rlog(R) * (q / (ang + 1e-9))[:, None]); S.D[:, b] = R @ A; S.X[:, b] = x; S.done[b] = True
    return S


def fence(S, bones, stop, more=.008):
    """after the ends of a clip were bent to meet its neighbours: the chain may still not lean further than its stops (see chain)"""
    sk = S.sk; bones = [S.i(b) for b in bones]; L = [T_(S.D[:, sk.par[b]]) @ S.D[:, b] for b in bones]
    for b, R in zip(bones, L):
        p = sk.par[b]; u = nrm((sk.tail[b] - sk.P[b])[None])[0]; d0 = mv(R, u); d = d0
        for n_, li in stop: q = np.asarray(n_, float); e = (d - u) @ q; d = nrm(d + (np.where(e > li, li + more * np.tanh((e - li) / more), e) - e)[:, None] * q)
        S.X[:, b] = S.X[:, p] + mv(S.D[:, p], sk.P[b] - sk.P[p]); S.D[:, b] = S.D[:, p] @ (between(d0, d) @ R)
    return S


# ---------------------------------------------------------------- cloth and hair: chains that keep their length, meet limbs and the floor, and hold on to their neighbours
from numba import njit


@njit(cache=True, fastmath=True)
def _drape(X0, Tg, O, L, ks, cs, g, wind, A, B, ra, rb, md, push, link, floor, inner, sub, reps, loop, dt, its, P):
    F, C, K = Tg.shape[:3]; x = Tg[0].copy(); v = np.zeros((C, K, 3)); xn = x.copy(); M = A.shape[1]; q = np.zeros(3); root = np.zeros((C, 3)); o = np.zeros((C, 3)); a_ = np.zeros((M, 3)); b_ = np.zeros((M, 3))
    for rep in range(reps):
        for f0 in range(F):
            f = f0 if (loop or rep == reps - 1) else 0                                                      # one-shot clips settle in the first pose before they begin
            P[f0] = x; f1 = (f + 1) % F if loop else (min(f + 1, F - 1) if rep == reps - 1 else 0)
            for s in range(sub):
                h = (s + 1) / sub
                for i in range(3):
                    for c in range(C): root[c, i] = X0[f, c, i] * (1 - h) + X0[f1, c, i] * h; o[c, i] = O[f, c, i] * (1 - h) + O[f1, c, i] * h
                    for m in range(M): a_[m, i] = A[f, m, i] * (1 - h) + A[f1, m, i] * h; b_[m, i] = B[f, m, i] * (1 - h) + B[f1, m, i] * h
                for c in range(C):
                    for k in range(K):
                        for i in range(3):
                            tg = Tg[f, c, k, i] * (1 - h) + Tg[f1, c, k, i] * h; w = wind[f, i] * (1 - h) + wind[f1, i] * h; ac = ks[c, k] * (tg - x[c, k, i]) - cs[k] * v[c, k, i] + w * (k + 1) / K - (g if i == 2 else 0.0); xn[c, k, i] = x[c, k, i] + (v[c, k, i] + ac * dt) * dt
                for it in range(its):
                    for c in range(C):                                                                      # lengths, from the hem of the body down
                        for k in range(K):
                            l = 0.0
                            for i in range(3): p = root[c, i] if k == 0 else xn[c, k - 1, i]; q[i] = xn[c, k, i] - p; l += q[i] * q[i]
                            l = np.sqrt(l) + 1e-12
                            for i in range(3): p = root[c, i] if k == 0 else xn[c, k - 1, i]; xn[c, k, i] = p + q[i] * L[c, k] / l
                    for e in range(link.shape[0]):                                                          # neighbours
                        c, d, k = int(link[e, 0]), int(link[e, 1]), int(link[e, 2]); l = 0.0
                        for i in range(3): q[i] = xn[d, k, i] - xn[c, k, i]; l += q[i] * q[i]
                        l = np.sqrt(l) + 1e-12; lo, hi = link[e, 3], link[e, 4]; t = lo if l < lo else (hi if l > hi else l)
                        if t != l:
                            for i in range(3): z = q[i] * (1 - t / l) * .5; xn[c, k, i] += z; xn[d, k, i] -= z
                    for c in range(C):                                                                      # limbs: way out is always the outward side of the cloth
                        for k in range(K):
                            for half in range(2):
                                for m in range(M):
                                    for i in range(3): p = root[c, i] if k == 0 else xn[c, k - 1, i]; q[i] = xn[c, k, i] if half == 0 else .5 * (xn[c, k, i] + p)
                                    ab = 0.0; ap = 0.0
                                    for i in range(3): z = b_[m, i] - a_[m, i]; ab += z * z; ap += z * (q[i] - a_[m, i])
                                    t = min(1.0, max(0.0, ap / (ab + 1e-12))); r = ra[m] * (1 - t) + rb[m] * t; dd = 0.0; od = 0.0
                                    for i in range(3): z = q[i] - (a_[m, i] + (b_[m, i] - a_[m, i]) * t); dd += z * z; od += z * o[c, i]
                                    if dd < r * r:
                                        if md[m] == 0:                                                      # legs inside a coat: out along the outward side
                                            z = min(push, -od + np.sqrt(max(od * od - (dd - r * r), 0.0)))
                                            for i in range(3): xn[c, k, i] += o[c, i] * z
                                        else:                                                               # limbs sweeping past: straight away from the limb
                                            z = np.sqrt(dd) + 1e-9; w = min(push, r - z) / z
                                            for i in range(3): xn[c, k, i] += (q[i] - (a_[m, i] + (b_[m, i] - a_[m, i]) * t)) * w
                            z = 0.0
                            for i in range(3): z += (xn[c, k, i] - root[c, i]) * o[c, i]
                            if z < -inner[k]:
                                for i in range(3): xn[c, k, i] += o[c, i] * (-inner[k] - z)
                            if xn[c, k, 2] < floor: xn[c, k, 2] = floor
                for c in range(C):
                    for k in range(K):
                        l = 0.0
                        for i in range(3): p = root[c, i] if k == 0 else xn[c, k - 1, i]; q[i] = xn[c, k, i] - p; l += q[i] * q[i]
                        l = np.sqrt(l) + 1e-12
                        for i in range(3): p = root[c, i] if k == 0 else xn[c, k - 1, i]; xn[c, k, i] = p + q[i] * L[c, k] / l
                        for i in range(3): z = (xn[c, k, i] - x[c, k, i]) / dt; v[c, k, i] = min(30., max(-30., z)); x[c, k, i] = xn[c, k, i]


def drape(S, chains, out, k=(14., 8., 5.), c=(3., 2.4, 2.), g=9.8, loop=False, wind=None, caps=(), link=None, floor=.012, inner=(.10, .14, .18), hang=.6, sub=10, soft=.7, base=None, reps=None, push=.02):
    """chains: lists of bones of equal count; out: outward direction of every chain in the rest pose of its root's parent.
    caps: (bone, start, end, r0, r1) limbs, points in rest model space. link: pairs of neighbouring chains. hang: 0 the cloth is posed by the body .. 1 it simply hangs"""
    sk = S.sk; F = S.F; C, K = len(chains), len(chains[0]); X0 = np.empty((F, C, 3)); Tg = np.empty((F, C, K, 3)); O = np.empty((F, C, 3)); L = np.empty((C, K)); I = [[S.i(b) for b in q] for q in chains]
    for i, q in enumerate(I):
        A_, x = S.frame(q[0]); X0[:, i] = x; O[:, i] = nrm(mv(A_, out[i])); p = x.copy(); dn = np.zeros((F, 3)); dn[:, 2] = -1; Ab = A_
        for j, b in enumerate(q):
            if base is not None: Ab = Ab @ np.broadcast_to(base[i][j], (F, 3, 3))
            u = sk.tail[b] - sk.P[b]; L[i, j] = np.linalg.norm(u); w = mv(Ab, u); r = nrm(u); fall = nrm(mv(A_, r * (1, 1, 0) * .0) + dn); tilt = nrm(u * (1, 1, 0) + 1e-9) * np.linalg.norm(nrm(u)[:2]); fl = mv(A_, tilt) * (1, 1, 0) + dn * abs(nrm(u)[2]); w = nrm(nrm(w) * (1 - hang) + nrm(fl) * hang) * L[i, j]; p = p + w; Tg[:, i, j] = p
    fit = lambda v, n: np.array([v[min(j, len(v) - 1)] for j in range(n)], float); capA = np.empty((F, len(caps), 3)); capB = np.empty((F, len(caps), 3)); ra = np.array([q[3] for q in caps], float); rb = np.array([q[4] for q in caps], float); md = np.array([q[5] if len(q) > 5 else 0 for q in caps], np.int64)
    for m, (b, a0, b0) in enumerate([q[:3] for q in caps]): b = S.i(b); capA[:, m] = S.X[:, b] + mv(S.D[:, b], np.asarray(a0, float) - sk.P[b]); capB[:, m] = S.X[:, b] + mv(S.D[:, b], np.asarray(b0, float) - sk.P[b])
    E = []
    for a, b in (link or []):
        for j in range(K): d = np.linalg.norm(sk.tail[I[a][j]] - sk.tail[I[b][j]]); E.append((a, b, j, d * .55, d * 1.18))
    W = np.zeros((F, 3)) if wind is None else np.broadcast_to(np.asarray(wind, float), (F, 3)).copy(); P = np.empty((F, C, K, 3)); ks = np.broadcast_to(fit(k, K), (C, K)).copy()
    _drape(X0, Tg, O, L, ks, fit(c, K), float(g), W, capA, capB, ra, rb, md, float(push), np.array(E, float).reshape(-1, 5), float(floor), fit(inner, K), sub, reps or (4 if loop else max(2, int(np.ceil(75 / F)) + 1)), loop, 1 / 30 / sub, 4, P)
    if soft: P = blur(P - X0[:, :, None], soft, loop) + X0[:, :, None]
    for i, q in enumerate(I):
        for j, b in enumerate(q): A_, x = S.frame(b); u = sk.tail[b] - sk.P[b]; S.D[:, b] = between(mv(A_, u), P[:, i, j] - x) @ A_; S.X[:, b] = x; S.done[b] = True
    return P
