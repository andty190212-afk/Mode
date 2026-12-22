"""every movement of Orrik in human form. in place, 60 fps. tall, slow, sure of himself; the cane is his third leg, the long fingers never rest"""
import numpy as np, sys
from numba import njit
from skel import *
from fighter import *
from cloth import cloth
import apo_model as G, apo_rig as R
SK = R.load(); IX = SK.ix; RP = lambda b: SK.P[IX[b]]; ZK, ZT = G.KNOB, G.TIP; ROD = ZK - ZT      # places on the cane: knob, tip; its length


class Tall(Person):
    """the control rig on longer bones: hood and mane belong to the head, wide cuffs to the arms"""
    def inside(s, S, P, pad=0., head=True):
        dep, out = super().inside(S, P, pad, False)
        if head: i = s.ix['Head']; D_ = S.D[:, i]; R_ = np.einsum('fji,fnj->fni', D_, P - S.X[:, None, i]) - v3(0, .030, .115); r = v3(.112, .150, .155) + pad; q = np.sqrt(((R_ / r) ** 2).sum(-1)); d = np.where(q < 1, (1 - q) * r[0], 0); k = d > dep; dep = np.where(k, d, dep); out = np.where(k[..., None], np.einsum('fij,fnj->fni', D_, nrm(R_ / r / r)), out)
        return dep, out

    def swivel(s, S, sd, W, pole, loop=False, rad=(.060, .062, .062, .066, .078, .088), lim=110, stiff=1.): return super().swivel(S, sd, W, pole, loop, rad, lim, stiff)


BANDS = (('Hips', .74, 1.165), ('Spine', 1.165, 1.285), ('Chest', 1.285, 1.415), ('UpperChest', 1.415, 1.655))
PN = Tall(SK, heel=.100, tip=-.215, HL=G.HAND_L); PN.BAND = BANDS; PN.trunk = R.trunk_profile(); PN.HANG = {sd: v3(m * .335, -.030, 1.060) for sd, m in SIDES}
LEGCAPS = [(s + 'UpperLeg', RP(s + 'UpperLeg') + v3(0, 0, .02), RP(s + 'LowerLeg'), .114, .084) for s, _ in SIDES] + [(s + 'LowerLeg', RP(s + 'LowerLeg'), RP(s + 'Foot') + v3(0, 0, .06), .080, .066) for s, _ in SIDES]
span = lambda t, loop: t[-1] + 1 / FPS if loop else t[-1]
bc = lambda a, F, n=(): np.broadcast_to(np.asarray(a, float), (F,) + tuple(n))


# ---------------------------------------------------------------- the cane
def rod(tip, to):
    """the cane stands with its claw on `tip` and points to `to`: place of the grip and orientation"""
    w = nrm(np.asarray(to, float) - np.asarray(tip, float)); return tip - w * ZT, frame_(w, v3(0, -1., 0))


def cane(S, c):
    """wx: place of the fist (at z on the shaft) in the world, or in the space of the chest where wc = 1; wr: orientation; or stand = (tip, point the knob leans to, share)"""
    F = S.F; u = IX['UpperChest']; U = S.D[:, u]; Rw = bc(c['wr'], F, (3, 3)); X = bc(c['wx'], F, (3,)); h = bc(c.get('wc', 0.), F)[:, None]; X = X * (1 - h) + (S.X[:, u] + mv(U, X - SK.P[u])) * h; X = X - Rw[..., 2] * (bc(c['right'].get('z', 0.), F) * bc(c.get('fist', 1.), F))[:, None]
    if c.get('stand') is not None: a, b, k = c['stand']; X1, R1 = rod(bc(a, F, (3,)), bc(b, F, (3,))); k = bc(k, F); X = X * (1 - k)[:, None] + X1 * k[:, None]; Rw = between_rot(Rw, R1, k)
    return X, Rw


def on_knob(X, Rw, fd, pl, up=.050, back=.078):
    """palm on the amber knob: wrist, direction of the fingers, direction of the palm"""
    K = X + Rw[..., 2] * ZK; pl = nrm(pl); f = nrm(fd - pl * (fd * pl).sum(-1, keepdims=True)); return K - pl * up - f * back, f, pl


# ---------------------------------------------------------------- what follows the body
@njit(cache=True, fastmath=True)
def _pend(X, A, d0, o0, l, g, damp, lo, loop, reps, sub, dt, out):
    F = X.shape[0]; p = X[0] + A[0] @ d0 * l; v = np.zeros(3); a = np.zeros((3, 3)); x = np.zeros(3)
    for rep in range(reps):
        for f0 in range(F):
            f = f0 if (loop or rep == reps - 1) else 0; f1 = (f + 1) % F if loop else (min(f + 1, F - 1) if rep == reps - 1 else 0); e = p - X[f]; out[f0] = e / np.sqrt((e * e).sum())
            for s in range(sub):
                h = (s + 1) / sub; x = X[f] * (1 - h) + X[f1] * h; a = A[f] * (1 - h) + A[f1] * h; q = p + v * dt; q[2] -= g * dt * dt
                for it in range(4):
                    e = q - x; q = x + e * (l / np.sqrt((e * e).sum())); o = a @ o0; z = ((q - x) * o).sum()
                    if z < lo * l: q = q + o * (lo * l - z)
                v = (q - p) / dt * damp; p = q


def pendulum(S, b, out, damp=.985, lo=-.02, loop=False):
    """a thing on a string that lies on the cloth its bone hangs from: swings freely, but never through the cloth"""
    b = S.i(b); A, x = S.frame(b); u = SK.tail[b] - SK.P[b]; l = np.linalg.norm(u); F = S.F; o = np.empty((F, 3)); sub = 6; _pend(np.ascontiguousarray(x), np.ascontiguousarray(A), u / l, nrm(np.asarray(out, float)), l, 9.8, damp, lo, loop, max(4, int(np.ceil(6 * FPS / F))) if loop else max(2, int(np.ceil(2 * FPS / F)) + 1), sub, 1 / FPS / sub, o); S.D[:, b] = between(mv(A, u), o) @ A; S.X[:, b] = x; S.done[b] = True


def followers(S, c, loop):
    """coat, mane of quills, flask and bottles. c['wind']: speed of the air against him; c['bristle']: how far the quills stand off (degrees)"""
    t, F = S.t, S.F; T = span(t, loop); n1 = max(1, round(T / 2.6)); q = lambda n, ph=0., a=1.: a * np.sin(2 * np.pi * n * t / T + ph); gust = np.stack([q(n1, .3, .30) + q(2 * n1, 1.1, .18), q(n1, 1.7, .30), 0 * t], 1) * bc(c.get('air', 1.), F)[:, None]; w = gust + (0 if c.get('wind') is None else bc(c['wind'], F, (3,)))
    for i, p in enumerate(G.PANEL):
        n = len(p['ch']); K = p['K']; ch = [[R.COAT[i][j].format(k + 1) for k in range(K)] for j in range(n)]; ou = [v3(np.sin(np.radians(a)), -np.cos(np.radians(a)), 0) for a in p['ch']]; cloth(S, ch, ou, k=(44., 16., 7., 3.5, 2.), c=(5., 2.6, 1.5, 1.1, .9), drag=(1.4, 1.7, 2.0, 2.3, 2.5), loop=loop, wind=w, caps=LEGCAPS, floor=.02, inner=(.012, .028, .050, .075, .100), hang=.5, push=.012, soft=.7, fps=FPS, bend=(60., 46., 38., 32., 28.), limit=(100., 50., 36., 30., 30.), fat=.014)
    br = bc(c.get('bristle', 0.), F)
    for n, a in R.MANE:
        ax = v3(-np.cos(np.radians(a)), np.sin(np.radians(a)), 0); fold = np.radians(br if np.ndim(c.get('fold')) == 0 and c.get('fold') is None else br + bc(c['fold'].get(n, 0.), F)); chain(S, [f'Quills{n}_{i}' for i in (1, 2)], (520., 420.), (9., 7.), 13, loop=loop, wind=w * 6., base=[rot(ax, fold), rot(ax, fold * .25)], fps=FPS)
    pendulum(S, 'Flask', G.flask_at()[1], loop=loop)
    for i in range(3): pendulum(S, f'Bottle_{i + 1}', G.hanger(i)[1], loop=loop)


def solve(t, c, loop=False):
    S = Solve(SK, t); F = S.F; PN.log = {}; PN.loop = loop; PN.body(S, c); S.turn('Jaw', rx(bc(c.get('jaw', 0.), F))); c['right'] = dict(c.get('right', {})); c['left'] = dict(c.get('left', {})); X, Rw = cane(S, c); r = {**dict(z=0., grip=0.), **c['right']}; l = {**dict(grip=0.), **c['left']}; k = bc(r.pop('knob', 1.), F)
    if k.max() > 0:
        kf = r.pop('kf', None); kp = r.pop('kp', None); W1, f1, p1 = on_knob(X, Rw, bc((.06, -.88, -.47) if kf is None else kf, F, (3,)), bc((0, -.30, -.95) if kp is None else kp, F, (3,)))
        if k.min() < 1: W, f, p = PN.free(S, 'Right', r); m = v3(-1, 0, 0); Ra, Rb = basis(f, p) @ basis(m, v3(0, 0, -1)).T, basis(f1, p1) @ basis(m, v3(0, 0, -1)).T; Q = between_rot(Ra, Rb, k); W1 = W * (1 - k)[:, None] + W1 * k[:, None]; f1, p1 = mv(Q, m), mv(Q, v3(0, 0, -1))
        r.update(sp='world', at=W1, fd=f1, pl=p1); cu = bc(r.get('curl', REL), F, (4,)); r['curl'] = cu * (1 - k)[:, None] + v3(*KNOB_[:3], KNOB_[3])[None] * k[:, None] if False else cu * (1 - k)[:, None] + np.array(KNOB_, float) * k[:, None]
    r.pop('kf', None); r.pop('kp', None); PN.oblique = r.get('oblique', 30.); sh = PN.hand(S, 'Right', r, (X, Rw)); X = X + sh * bc(c.get('stick', 1.), F)[:, None]; PN.oblique = l.get('oblique', 30.); PN.hand(S, 'Left', l, (X, Rw)); put(S, 'Cane', X, Rw)
    if c.get('vial') is not None: xv, Rv, sv = c['vial'](S); put(S, 'Vial', xv, Rv); S.S[:, IX['Vial']] = np.maximum(sv, .001)
    for sd, _ in SIDES: PN.leg(S, sd, c.get('feet', {}).get(sd, {}))
    followers(S, c, loop); S.rest(); S.weapon = (X, Rw); return S


# ---------------------------------------------------------------- standing
REL, OPEN, KNOB_ = (18., 23., 28., 33.), (4., 6., 9., 12.), (30., 34., 38., 40.)
ST_L, ST_R = v3(.112, -.125, 0), v3(-.128, .115, 0); YL, YR = 12., -34.
HIP0, HROT0, SP0, LOOK0 = v3(-.006, .012, -.026), v3(1., -13., 1.), v3(6., 4., -1.), v3(4., -2., 0.)
TIP0, KN0 = v3(-.345, -.300, 0), v3(-.312, -.232, 1.05)
HL0, FL0, PL0 = v3(.070, -.300, 1.285), v3(-.84, -.34, -.42), v3(-.22, .30, -.93)              # left hand: the forearm rests in front of the waist
feet0 = lambda: dict(Left=dict(at=ST_L, yaw=YL), Right=dict(at=ST_R, yaw=YR))
Z0 = lambda x: x - x[0]


def play(t, T, n=2, a=7., base=REL):
    """long fingers that move one after the other like the legs of a spider"""
    return np.stack([base[j] + a * (sn(t, T, n, -.85 * j) + .35 * sn(t, T, 2 * n, .6 - 1.1 * j)) for j in range(4)], 1)


def idle():
    """majestic and calm: one hand on the cane, the other in front of the waist, fingers playing; now and then the beak tilts like a bird's"""
    T = 4.8; t = tm(T); z = 0 * t; o = lambda ph=0., n=1: Z0(sn(t, T, n, ph)); b = o(0, 1); c = Ctl(feet=feet0(), stand=(TIP0, KN0, 1.), wx=KN0, wr=np.eye(3), stick=0.)
    c['pos'] = HIP0 + np.stack([.008 * o(.8), .005 * o(2.1), -.005 * b], 1); c['hips'] = HROT0 + np.stack([.4 * b, 1.0 * o(.8), .7 * o(.8)], 1); c['spine'] = SP0 + np.stack([-1.5 * b, .9 * o(-.9), -.6 * o(.8)], 1); c['chest'] = np.stack([-1.6 * o(-.25), z, z], 1)
    c['look'] = LOOK0 + keys(t, [(0, (0, 0, 0)), (1.10, (0, 0, 0)), (1.36, (2, 8, 7)), (2.70, (2, 9, 7)), (2.94, (-1, -7, -4)), (4.0, (-1, -8, -4)), (4.30, (0, 0, 0)), (T, (0, 0, 0))], T); c['jaw'] = 2.2 + 1.8 * o(-.4); c['bristle'] = 1.4 * o(-.5)
    c['right'] = dict(clav=np.stack([z, z, 1.3 * o(-.2)], 1)); c['left'] = dict(at=HL0 + np.stack([.006 * o(-.9), .005 * o(.4), .006 * b], 1), fd=FL0 + np.stack([z, .04 * o(-.9), .05 * o(.6)], 1), pl=PL0, curl=play(t, T, 2), spread=4 + 2 * o(.5, 2), clav=np.stack([z, z, -1.3 * o(-.2)], 1)); return t, c, True


# ---------------------------------------------------------------- going
WALK_T, WALK_V, WALK_D = 1.32, .92, .62; CANE_T, CANE_V, CANE_D = 1.50, .80, .62; RUN_T, RUN_V, RUN_D = .74, 3.70, .32


def walk():
    """slow and sure, as if the ground belonged to him: the head stays level, the cane is carried by its middle"""
    T, v = WALK_T, WALK_V; t = tm(T); w = 2 * np.pi * t / T; z = 0 * t; c = Ctl(wind=v3(0, v, 0)); kw = dict(td=-17., off=44., lift=.045, ahead=.47, early=.18); fl, _ = stride(t, T, v, WALK_D, 0, .072, 6., **kw); fr, _ = stride(t, T, v, WALK_D, T / 2, -.072, -7., **kw); c['feet'] = dict(Left=fl, Right=fr); m = w - .36
    c['pos'] = np.stack([.020 * np.sin(m), .010 * np.sin(2 * m + .6), -.046 - .013 * np.cos(2 * m)], 1); c['hips'] = np.stack([2 + 1. * np.sin(2 * m), -7 * np.cos(w - .15), -3.0 * np.sin(m)], 1); c['spine'] = np.stack([5 - 1. * np.sin(2 * m - .5), 9.5 * np.cos(w - .30), 3.2 * np.sin(m - .25)], 1); c['look'] = np.stack([4 + .7 * np.sin(2 * m - .8), 1.2 * np.cos(w - .5), 1.0 * np.sin(m)], 1); c['jaw'] = 2 + 1.2 * np.sin(2 * m)
    sw = np.cos(w - .10); dl = np.cos(w - .60); c['wx'] = np.stack([-.338 + .008 * dl, -.055 - .085 * sw, 1.045 + .012 * np.abs(sw)], 1); c['wr'] = frame_(np.stack([.10 + 0 * z, z - .90, .40 + .07 * dl], 1), v3(0, -.4, -.9)); c['right'] = dict(z=-.25, grip=1., knob=0., pole=v3(-.35, .5, 0))
    c['left'] = dict(at=HL0 + np.stack([.012 * dl, -.004 - .010 * sw, .004 * np.sin(2 * m)], 1), fd=FL0 + np.stack([z, .05 * dl, z], 1), pl=PL0, curl=play(t, T, 1, 5.), spread=4.); return t, c, True


def cane_way(t, T, v, duty, down, y0, x0, xk, yk, lift=.045):
    """the claw stands on the moving ground for a part of the cycle, then is carried forward. returns the tip and the knob"""
    u = np.mod(t - down, T) / T; y1 = y0 + v * duty * T; q = np.clip((u - duty) / (1 - duty), 0, 1); Ts = (1 - duty) * T; s3, s5 = q * q * (3 - 2 * q), q ** 3 * (10 - 15 * q + 6 * q * q); y = np.where(u < duty, y0 + v * u * T, y1 + v * Ts * q - (y1 - y0 + v * Ts) * (.4 * s3 + .6 * s5)); z = lift * np.sin(np.pi * q) ** 1.2 * (u >= duty); tip = np.stack([x0 + 0 * t, y, z], 1); k = np.stack([bc(xk, len(t)), yk], 1); d = np.linalg.norm(k - tip[:, :2], axis=1); return tip, np.column_stack([k, z + np.sqrt(ROD ** 2 - d ** 2)])


def walk_cane():
    """the cane goes with the left foot and carries a part of his weight"""
    T, v = CANE_T, CANE_V; t = tm(T); w = 2 * np.pi * t / T; z = 0 * t; c = Ctl(wind=v3(0, v, 0), stick=0.); kw = dict(td=-14., off=38., lift=.040, ahead=.47, early=.15); fl, _ = stride(t, T, v, .64, 0, .078, 8., **kw); fr, _ = stride(t, T, v, .64, T / 2, -.078, -10., **kw); c['feet'] = dict(Left=fl, Right=fr); m = w - .36
    c['pos'] = np.stack([.016 * np.sin(m) - .010, .012 * np.sin(2 * m + .6), -.044 - .011 * np.cos(2 * m)], 1); c['hips'] = np.stack([3 + 1. * np.sin(2 * m), -6 * np.cos(w - .15), -2.4 * np.sin(m) - .5], 1); c['spine'] = np.stack([8 - 1. * np.sin(2 * m - .5) + 1.6 * np.cos(w - .9), 6 * np.cos(w - .30) - 2, 2.4 * np.sin(m - .25) - 1.5], 1); c['look'] = np.stack([5 + .8 * np.sin(2 * m - .8), 1.2 * np.cos(w - .5) - 1, 1.2 * np.sin(m)], 1); c['jaw'] = 2 + 1.2 * np.sin(2 * m)
    tip, kn = cane_way(t, T, v, CANE_D, .02 * T, -.455, -.352, -.318, -.135 - .110 * np.cos(w - .25)); c['stand'] = (tip, kn, 1.); c['wx'] = kn; c['wr'] = np.eye(3); c['right'] = dict(kf=np.stack([z + .05, z - .90, -.42 + .16 * np.cos(w - .25)], 1), clav=np.stack([z, 5 * np.cos(w - .25), 2.5 * np.cos(w - 1.)], 1))
    sw = np.cos(w - .10); dl = np.cos(w - .60); c['left'] = dict(at=HL0 + np.stack([.014 * dl, -.004 - .012 * sw, .004 * np.sin(2 * m)], 1), fd=FL0 + np.stack([z, .05 * dl, z], 1), pl=PL0, curl=play(t, T, 1, 5.), spread=4.); return t, c, True


def run():
    """long low strides behind the beak, the coat streams back"""
    T, v = RUN_T, RUN_V; t = tm(T); w = 2 * np.pi * t / T; z = 0 * t; c = Ctl(wind=v3(0, v, .3)); kw = dict(td=-8., off=56., lift=.19, ahead=.34, toe=12.); fl, _ = stride(t, T, v, RUN_D, 0, .055, 4., **kw); fr, _ = stride(t, T, v, RUN_D, T / 2, -.055, -4., **kw); c['feet'] = dict(Left=fl, Right=fr); m = w - RUN_D * np.pi
    c['pos'] = np.stack([.016 * np.cos(m), .010 * np.sin(2 * m), -.120 - .034 * np.cos(2 * m)], 1); c['hips'] = np.stack([17 + 2.5 * np.cos(2 * m), -10 * np.cos(w - .1), -3.5 * np.cos(m)], 1); c['spine'] = np.stack([13 - 2.5 * np.cos(2 * m - .5), 17 * np.cos(w - .3), 4. * np.cos(m - .2)], 1); c['look'] = np.stack([5 + 1.2 * np.cos(2 * m - .6), z, 1.5 * np.cos(m)], 1); c['jaw'] = 5 + 2 * np.cos(2 * m); c['bristle'] = 5 + 2 * np.cos(2 * m - .9)
    sw = np.cos(w - .05); c['wx'] = np.stack([-.340 + z, -.02 - .185 * sw, 1.150 + .030 * np.cos(2 * m + 2.6) - .05 * sw], 1); c['wr'] = frame_(np.stack([.12 + z, z - .93, .16 - .16 * sw], 1), v3(0, -.3, -.95)); c['right'] = dict(z=-.30, grip=1., knob=0., pole=v3(-.5, .7, .1))
    c['left'] = dict(at=np.stack([.300 - .085 * np.maximum(-sw, 0), -.17 + .250 * sw, 1.330 - .11 * sw], 1), fd=np.stack([-.22 + .1 * sw, -.82 - .1 * sw, .28 - .62 * sw], 1), pl=v3(-1, .05, .1), curl=np.stack([34 + 6 * j + z for j in range(4)], 1), spread=5.); return t, c, True


CLIPS = dict(Idle=idle, Walk=walk, Walk_Cane=walk_cane, Run=run); MEET = {}; POSES = None
GROUND = dict(Walk=(0, WALK_V, 0), Walk_Cane=(0, CANE_V, 0), Run=(0, RUN_V, 0)); SPEED = dict(Walk=WALK_V, Walk_Cane=CANE_V, Run=RUN_V)
AUDIT = dict(tool=('cane', 'canebrass', 'knob'), shaft=('Cane', ZT + .02, ZK), arm=('arm_L', 'arm_R', 'hand_L', 'hand_R', 'sleeve_L', 'sleeve_R'), profile=PN.trunk, bands=BANDS, skull=((0, .030, .115), (.105, .140, .145)), soft=('Coat', 'Quills', 'Flask', 'Bottle', 'Vial'))


def bake(name): t, c, loop = CLIPS[name]()[:3]; S = solve(t, c, loop); return dict(name=name, S=S, loop=loop, t=t, c=c, log=dict(PN.log))
