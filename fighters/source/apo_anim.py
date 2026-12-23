"""every movement of Orrik in human form. in place, 60 fps. tall, slow, sure of himself; the cane is his third leg, the long fingers never rest"""
import numpy as np, sys
from numba import njit
from skel import *
import grasp
from fighter import *
from cloth import cloth
import cover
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
PN = Tall(SK, heel=.100, tip=-.215, HL=G.HAND_L); PN.BAND = BANDS; PN.trunk = R.trunk_profile(); PN.grasp = grasp.load('apo'); PN.HANG = {sd: v3(m * .335, -.030, 1.060) for sd, m in SIDES}
LEGCAPS = [(s + 'UpperLeg', RP(s + 'UpperLeg') + v3(0, 0, .02), RP(s + 'LowerLeg'), .114, .084) for s, _ in SIDES] + [(s + 'LowerLeg', RP(s + 'LowerLeg'), RP(s + 'Foot') + v3(0, 0, .06), .080, .066) for s, _ in SIDES]
CANECAP = lambda r: [('Cane', v3(-1.100, .056, .02), v3(-1.100, .056, .99), r, r, 1)]                          # the coat hangs round the cane, not through it
FOOTCAPS = [(s + 'Foot', RP(s + 'Foot') * (1, 0, 0) + v3(0, .055, .055), RP(s + 'Foot') * (1, 0, 0) + v3(0, -.130, .045), .058, .046, 1) for s, _ in SIDES]                    # only where he kneels: the hem must slide over the heels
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
def _pend(X, A, d0, o0, l, g, damp, lo, loop, reps, sub, dt, out, carry=.40, cone=.17):
    F = X.shape[0]; old = out.copy(); p = X[0] + A[0] @ d0 * l; v = np.zeros(3); a = np.zeros((3, 3)); x = np.zeros(3); x0 = X[0].copy()
    for rep in range(reps):
        for f0 in range(F):
            f = f0 if (loop or rep == reps - 1) else 0; f1 = (f + 1) % F if loop else (min(f + 1, F - 1) if rep == reps - 1 else 0); e = p - X[f]; old[f0] = out[f0]; out[f0] = e / np.sqrt((e * e).sum())
            for s in range(sub):
                h = (s + 1) / sub; x = X[f] * (1 - h) + X[f1] * h; a = A[f] * (1 - h) + A[f1] * h; p = p + (x - x0) * carry; x0 = x.copy(); q = p + v * dt; q[2] -= g * dt * dt
                for it in range(4):
                    e = q - x; q = x + e * (l / np.sqrt((e * e).sum())); o = a @ o0; z = ((q - x) * o).sum()
                    if q[2] < .022: q[2] = .022; v[0] *= .9; v[1] *= .9
                    if z < lo * l: q = q + o * (lo * l - z)
                    e = q - x; n = np.sqrt((e * e).sum()) + 1e-12; e = e / n; o = a @ d0; z = (e * o).sum()          # on its hook it cannot swing over the top
                    if z < cone:
                        w = e - o * z; n = np.sqrt((w * w).sum())
                        if n < 1e-6: w = a @ o0; w = w - o * (w * o).sum(); n = np.sqrt((w * w).sum())
                        q = x + (o * cone + w / n * np.sqrt(1 - cone * cone)) * l
                v = (q - p) / dt * damp; p = q
    if loop:                                                                                       # the round before leads over into the last one: the loop closes whatever the swinging does
        for f in range(F): u = f / F; u = u * u * (3 - 2 * u); e = out[f] * (1 - u) + old[f] * u; out[f] = e / np.sqrt((e * e).sum())


def pendulum(S, b, out, damp=.985, lo=-.02, loop=False):
    """a thing on a string that lies on the cloth its bone hangs from: swings freely, but never through the cloth"""
    b = S.i(b); A, x = S.frame(b); u = SK.tail[b] - SK.P[b]; l = np.linalg.norm(u); F = S.F; o = np.empty((F, 3)); sub = 6; _pend(np.ascontiguousarray(x), np.ascontiguousarray(A), u / l, nrm(np.asarray(out, float)), l, 9.8, damp, lo, loop, max(4, int(np.ceil(6 * FPS / F))) if loop else max(2, int(np.ceil(2 * FPS / F)) + 1), sub, 1 / FPS / sub, o); S.D[:, b] = between(mv(A, u), o) @ A; S.X[:, b] = x; S.done[b] = True


def followers(S, c, loop):
    """coat, mane of quills, flask and bottles. c['wind']: speed of the air against him; c['bristle']: how far the quills stand off (degrees)"""
    t, F = S.t, S.F; T = span(t, loop); n1 = max(1, round(T / 2.6)); q = lambda n, ph=0., a=1.: a * np.sin(2 * np.pi * n * t / T + ph); gust = np.stack([q(n1, .3, .30) + q(2 * n1, 1.1, .18), q(n1, 1.7, .30), 0 * t], 1) * bc(c.get('air', 1.), F)[:, None]; w = gust + (0 if c.get('wind') is None else bc(c['wind'], F, (3,)))
    for i, p in enumerate(G.PANEL):
        n = len(p['ch']); K = p['K']; ch = [[R.COAT[i][j].format(k + 1) for k in range(K)] for j in range(n)]; ou = [v3(np.sin(np.radians(a)), -np.cos(np.radians(a)), 0) for a in p['ch']]; cloth(S, ch, ou, k=(48., 18., 8., 4., 2.4), c=(8.5, 5.2, 3.6, 2.9, 2.5), drag=(1.1, 1.3, 1.5, 1.7, 1.9), loop=loop, reps=max(5, int(np.ceil(9 * FPS / F))) if loop else None, wind=w, caps=LEGCAPS + (FOOTCAPS if c.get('kneel') else []) + (CANECAP(c['cane']) if c.get('cane') else []), floor=[(.060 - .038 * np.cos(np.radians(a))) if c.get('layers') else .02 for a in p['ch']], inner=c.get('inner', (.012, .028, .050, .075, .100)), hang=bc(c.get('hang', .5), F), push=bc(c.get('push', .012), F), its=c.get('its', 4), soft=c.get('soft') or .7, fps=FPS, bend=(60., 46., 38., 32., 28.), limit=c.get('limit', (100., 50., 36., 30., 30.)), fat=.014, seam=True, grip=.25, still=bc(c.get('still', 0.), F), loose=bc(c.get('loose', 1.), F), firm=bc(c.get('firm', 0.), F), align=1., clear=(.12, 0), over=dict(who='apo', mend=c.get('mend', False), on=c.get('lay', 1.), shallow=c.get('shallow', (.022, .045))), roof=9. if c.get('lie') is None else np.stack([np.where(np.cos(np.radians(a)) > .4, .034 + 3. * (1 - c['lie']), 9.) for a in p['ch']], 1))
    br = bc(c.get('bristle', 0.), F)
    for n, a in R.MANE:
        ax = v3(-np.cos(np.radians(a)), np.sin(np.radians(a)), 0); fold = np.radians(br if np.ndim(c.get('fold')) == 0 and c.get('fold') is None else br + bc(c['fold'].get(n, 0.), F)); chain(S, [f'Quills{n}_{i}' for i in (1, 2)], (900., 700.), (15., 12.), 13, loop=loop, wind=w * 6., base=[rot(ax, fold), rot(ax, fold * .25)], fps=FPS, floor=.155)
    pendulum(S, 'Flask', G.flask_at()[1], loop=loop)
    for i in range(3): pendulum(S, f'Bottle_{i + 1}', G.hanger(i)[1], loop=loop)


RAMP = 1.5


def tuck(S, ends, mend=False, lay=1., n=22, m=34):
    """near its bent ends the coat is laid upon the legs once more; the first and the last frame stay"""
    u = np.arange(S.F); on = np.zeros(S.F)
    for q, e in zip(ends, (0, S.F - 1)):
        if q: on = np.maximum(on, 1 - smooth(n, m, abs(u - e)))
    on = on * lay
    if ends[0]: on = on * smooth(0, RAMP, u)
    if ends[1]: on = on * smooth(0, RAMP, S.F - 1 - u)
    for i, p in enumerate(G.PANEL): cover.again(S, SK, [[R.COAT[i][j].format(k + 1) for k in range(p['K'])] for j in range(len(p['ch']))], 'apo', on, mend=mend)
    return S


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
WALK_T, WALK_V, WALK_D = 80 / 60, .92, .62; CANE_T, CANE_V, CANE_D = 1.50, .80, .62; RUN_T, RUN_V, RUN_D = 45 / 60, 3.70, .32


def walk():
    """slow and sure, as if the ground belonged to him: the head stays level, the cane is carried by its middle"""
    T, v = WALK_T, WALK_V; t = tm(T); w = 2 * np.pi * t / T; z = 0 * t; c = Ctl(wind=v3(0, v, 0)); kw = dict(td=-17., off=44., lift=.045, ahead=.47, early=.18); fl, _ = stride(t, T, v, WALK_D, 0, .072, 6., **kw); fr, _ = stride(t, T, v, WALK_D, T / 2, -.072, -7., **kw); c['feet'] = dict(Left=fl, Right=fr); m = w - .36
    c['pos'] = np.stack([.020 * np.sin(m), .010 * np.sin(2 * m + .6), -.046 - .013 * np.cos(2 * m)], 1); c['hips'] = np.stack([2 + 1. * np.sin(2 * m), -7 * np.cos(w - .15), -3.0 * np.sin(m)], 1); c['spine'] = np.stack([5 - 1. * np.sin(2 * m - .5), 9.5 * np.cos(w - .30), 3.2 * np.sin(m - .25)], 1); c['look'] = np.stack([4 + .7 * np.sin(2 * m - .8), 1.2 * np.cos(w - .5), 1.0 * np.sin(m)], 1); c['jaw'] = 2 + 1.2 * np.sin(2 * m)
    sw = np.cos(w - .10); dl = np.cos(w - .60); c['wx'] = np.stack([-.336 + .008 * dl, -.040 - .090 * sw, 1.022 + .012 * np.abs(sw)], 1); c['wr'] = frame_(np.stack([.08 + 0 * z, z - .90, .36 + .07 * dl], 1), v3(0, -.4, -.9)); c['right'] = dict(z=-.25, grip=1., knob=0., pole=v3(-.35, .5, 0))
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


# ---------------------------------------------------------------- short clips built from the idle pose
DEF = dict(pos=HIP0, hips=HROT0, spine=SP0, look=LOOK0); FIST = (56., 60., 62., 62.); CLAW = (26., 34., 40., 46.); GZ = -.015                        # GZ: middle of the leather grip under the knob


def base(t, **K):
    """idle pose with changes: lists are keys, None in a key means the idle value"""
    c = Ctl(feet=feet0(), stick=0., stand=(TIP0, KN0, 1.), wx=KN0, wr=np.eye(3), right=dict(), left=lh(t, []), jaw=2., **{k: np.tile(v, (len(t), 1)) for k, v in DEF.items()})
    for k, v in K.items(): c[k] = keys(t, [(a, DEF[k] if x is None else x) for a, x in v]) if isinstance(v, list) else v
    return c


def lh(t, K, **kw):
    """left hand in the air: (time, wrist, fingers, palm, curl); None = as in idle"""
    K = K or [(0, None, None, None, None)]; f = lambda i, d: keys(t, [(k[0], d if len(k) <= i or k[i] is None else k[i]) for k in K]); return dict(at=f(1, HL0), fd=f(2, FL0), pl=f(3, PL0), curl=f(4, REL), grip=0., **kw)


def cn(t, c, K, stand=None, foot=None, wc=1.):
    """way of the cane: K = (time, place of the fist in the space of the chest, matrix); stand = (time, share: 1 = its claw stands on the ground); foot = (time, claw on the ground, point the knob leans to)"""
    if K: c['wx'] = keys(t, [(k[0], k[1]) for k in K]); c['wr'] = qkeys(t, [(k[0], k[2]) for k in K]); c['wc'] = wc
    a = foot or [(0, TIP0, KN0)]; c['stand'] = (keys(t, [(k[0], k[1]) for k in a]), keys(t, [(k[0], k[2]) for k in a]), 1. if stand is None else keys(t, stand)); return c


def rh(t, grip, z=((0, GZ),), knob=None, **kw): return dict(grip=keys(t, list(grip)), z=keys(t, list(z)), knob=1. if knob is None else keys(t, knob), **kw)


KNR = lambda *w: frame_(w, v3(0, -1., 0))                                                           # cane whose knob points along w
AIR_X, AIR_R = v3(-.47, -.12, 1.300), KNR(-.16, -.42, .89); AIR_L = (v3(.50, -.16, 1.470), v3(.86, -.42, .16), v3(.10, -.25, -.96))


def jump_start():
    """sinks deep over the cane, pushes off with both legs and the cane (off the ground at 0.22 s)"""
    T = .4666; t = ts(T); c = base(t, pos=[(0, None), (.135, (-.012, -.030, -.330)), (.22, (.0, -.055, .035)), (.30, (.0, -.045, .03)), (T, (0, -.02, .0))], hips=[(0, None), (.135, (24, -14, 1)), (.22, (7, -12, 0)), (.32, (3, -10, 0)), (T, (8, -10, 0))], spine=[(0, None), (.145, (24, 5, -2)), (.23, (-9, 2, 0)), (.33, (-4, 3, 0)), (T, (8, 4, 0))], look=[(0, None), (.14, (6, 0, 0)), (.24, (-12, 0, 0)), (T, (4, 0, 0))], wind=np.stack([0 * t, 0 * t, -3.6 * smooth(.2, .3, t) - 62. * smooth(.195, .215, t) * smooth(.255, .235, t)], 1), bristle=keys(t, [(0, 0), (.14, -5), (.26, 6), (.36, 13), (T, 12)]))                       # off the ground he takes the cloth along with him
    cn(t, c, [(0, (-.31, -.30, 1.10), KNR(.03, .06, 1)), (.20, (-.36, -.32, 1.16), KNR(.02, .02, 1)), (.30, (-.490, -.225, 1.25), KNR(.10, -.06, .99)), (.375, (-.515, -.170, 1.285), KNR(.02, -.24, .96)), (T, AIR_X, AIR_R)], [(0, 1), (.140, 1), (.235, 0), (T, 0)], [(0, TIP0, KN0), (.13, TIP0, KN0 + v3(-.045, -.060, 0)), (.165, TIP0 + v3(0, 0, .040), KN0 + v3(-.045, -.066, .040)), (.20, TIP0 + v3(0, 0, .11), KN0 + v3(-.045, -.070, .11)), (.30, TIP0 + v3(.02, .02, .30), KN0 + v3(-.03, -.04, .30)), (T, TIP0 + v3(.02, .02, .30), KN0 + v3(-.03, -.04, .30))]); c['right'] = rh(t, [(0, 0), (.02, 0), (.12, 1), (T, 1)])
    c['left'] = lh(t, [(0,), (.055, (.40, -.31, 1.32), (.10, -.80, -.52), (-.5, .2, -.8), REL), (.13, (.54, .02, 1.22), (.55, .20, -.78), (-.7, .2, -.6), REL), (.25, (.36, -.36, 1.56), (.35, -.80, .45), (-.5, .1, -.85), REL), (T, *AIR_L, OPEN)], spread=keys(t, [(0, 4), (T, 11)]))
    ft = Feet(PN, t, dict(Left=(ST_L, YL), Right=(ST_R, YR))); a, b = ft.ball('Left'), ft.ball('Right'); ft.heel('Left', (.11, 0), (.22, 48)); ft.heel('Right', (.09, 0), (.22, 50)); ft.fly('Left', (.22, a[0], a[1], 0, 48), (.34, .10, -.27, .22, 30), (T, .10, -.32, .36, 14)); ft.fly('Right', (.22, b[0], b[1], 0, 50, YR), (.34, -.13, .16, .13, 62, -24), (T, -.10, .14, .17, 54, -12)); c['feet'] = ft.out(); c.ft = ft; return t, c, False


def jump_air():
    """in the air: one knee high, the coat opens like wings, quills spread, the long fingers reach out"""
    T = 1.; t = tm(T); o = lambda ph=0., n=1: Z0(sn(t, T, n, ph)); z = 0 * t; c = base(t, wind=np.stack([.7 * sn(t, T, 2), .5 + z, 6.4 + .8 * sn(t, T, 3, 1.)], 1)); c['pos'] = v3(0, -.02, .0) + np.stack([.006 * o(1), z, .010 * o()], 1); c['hips'] = v3(8, -10, 0) + np.stack([1.6 * o(.5), 1.4 * o(1.2), 1.4 * o()], 1); c['spine'] = v3(8, 4, 0) + np.stack([1.6 * o(1.4), -1.5 * o(.6), -1.6 * o(.4)], 1); c['look'] = v3(4, 0, 0) + np.stack([2.2 * o(.3), z, z], 1); c['bristle'] = 12 + 2.5 * o(.5, 2)
    cn(t, c, None, [(0, 0), (T, 0)]); c['wc'] = 1.; c['wx'] = AIR_X + np.stack([.008 * o(), z, .014 * o(.8)], 1); c['wr'] = rot((1., 0, 0), np.radians(3. * o(.3))) @ AIR_R; c['right'] = dict(grip=1., z=GZ); c['left'] = dict(at=AIR_L[0] + np.stack([.014 * o(.4), .02 * o(1.6), .030 * o(.2)], 1), fd=AIR_L[1] + np.stack([z, z, .10 * o(-.4)], 1), pl=AIR_L[2], curl=np.stack([OPEN[j] + 5 * o(-.6 * j, 2) for j in range(4)], 1), grip=0., spread=11.); c['feet'] = {}
    for sd, (p, a, y) in dict(Left=((.10, -.32, .36), 14., YL), Right=((-.10, .14, .17), 54., -12.)).items(): m = 1 if sd == 'Left' else -1; c['feet'][sd] = dict(at=v3(*p) - mv(rz(y), PN.P(sd + 'Toes') * (1, 1, 0) - PN.foot0[sd]) + np.stack([z, .018 * o(.9 * m), .014 * o(.4 + m)], 1), yaw=y, pitch=a + 3 * o(m))
    return t, c, True


def land():
    """touches the ground at frame 0, the claw of the cane strikes a moment later, he sinks behind it and rises without haste"""
    T = .90; t = ts(T); c = base(t, pos=[(0, (0, -.03, -.03)), (.045, (0, -.03, -.12)), (.14, (.0, -.020, -.300)), (.24, (.0, -.022, -.290)), (.52, (-.01, .0, -.12)), (.74, (-.008, .012, -.045)), (T, None)], hips=[(0, (6, -12, 0)), (.14, (11, -16, 1)), (.26, (10, -17, 1)), (.55, (4, -15, 1)), (T, None)], spine=[(0, (4, 4, 0)), (.05, (2, 4, 0)), (.16, (30, 5, -1)), (.27, (28, 6, -2)), (.55, (10, 6, -2)), (.78, (4, 5, -1)), (T, None)], look=[(0, (10, 0, 0)), (.14, (16, 0, 0)), (.28, (6, 0, 0)), (.6, (2, -3, 0)), (T, None)], wind=np.stack([0 * t, 0 * t, 6.2 * smooth(.08, 0, t)], 1), bristle=keys(t, [(0, 12), (.10, 10), (.20, -7), (.34, 4), (.5, -1), (T, 0)]))
    cn(t, c, [(0, AIR_X, AIR_R), (.03, AIR_X, AIR_R), (.10, (-.40, -.30, 1.24), KNR(.02, .02, 1)), (T, (-.33, -.24, 1.15), KNR(.03, .06, 1))], [(0, 0), (.02, 0), (.085, 1), (T, 1)], [(0, (-.37, -.40, 0), (-.34, -.34, 1.05)), (.10, (-.37, -.40, 0), (-.34, -.34, 1.05)), (.22, (-.37, -.40, 0), (-.335, -.385, 1.05)), (.50, (-.37, -.40, 0), (-.325, -.300, 1.05)), (.60, TIP0 + v3(-.015, -.060, .05), (-.318, -.255, 1.10)), (.70, TIP0, KN0), (T, TIP0, KN0)]); c['right'] = rh(t, [(0, 1), (.42, 1), (.62, 0), (T, 0)])
    c['left'] = lh(t, [(0, *AIR_L, OPEN), (.06, (.50, -.20, 1.52), (.72, -.50, .40), (.1, -.1, -1), OPEN), (.17, (.57, -.24, 1.40), (.62, -.62, -.36), (-.05, .35, -.93), OPEN), (.30, (.55, -.27, 1.38), (.52, -.66, -.46), (-.12, .4, -.9), CLAW), (.46, (.42, -.36, 1.34), (.05, -.80, -.52), (-.3, .3, -.9), REL), (.66, (.17, -.32, 1.26), (-.72, -.42, -.45), None, REL), (T,)], spread=keys(t, [(0, 11), (.3, 8), (T, 4)]))
    ft = Feet(PN, t, dict(Left=((.135, -.240, 0), YL), Right=((-.150, .235, 0), -38))); ft.heel('Left', (0, 24), (.05, 0)); ft.heel('Right', (0, 34), (.06, 8), (.13, 14), (.28, 12), (.40, 0)); ft.step('Left', .42, .58, ankle=ST_L, yaw=YL, lift=.03, off=14, land=-3); ft.step('Right', .58, .74, ankle=ST_R, yaw=YR, lift=.03, off=16, land=3); c['feet'] = ft.out(); c.ft = ft; return t, c, False


# ---------------------------------------------------------------- guard, hit
BL = dict(pos=(-.010, .045, -.140), hips=(5, -24, 2), spine=(12, 11, -3), look=(8, 0, 0)); BLX, BLR, BLZ = v3(-.275, -.395, 1.665), KNR(-.655, .045, .755), (GZ, -.570); BLA = dict(Left=(v3(.150, -.260, 0), 6.), Right=(v3(-.165, .265, 0), -48.))
BLL = ((.115, -.33, 1.24), (-.35, -.75, .10), (-.6, .3, -.35))


def guard_feet(t, back=None): return Feet(PN, t, dict(Left=(ST_L, YL), Right=(ST_R, YR)) if back is None else BLA)


def block_start():
    """the cane swings up from the ground, its lower end is caught by the left hand"""
    T = .2666; t = ts(T); c = base(t, bristle=keys(t, [(0, 0), (.15, 9), (T, 7)]), **{k: [(0, None), (.14, tuple(np.asarray(BL[k]) + v3(*o))), (T, BL[k])] for k, o in (('pos', (0, .012, -.02)), ('hips', (2, 0, 0)), ('spine', (4, 3, 0)), ('look', (0, 0, 0)))})
    cn(t, c, [(0, (-.31, -.27, 1.12), KNR(.03, .06, 1)), (.03, (-.31, -.28, 1.14), KNR(.03, .06, 1)), (.10, (-.30, -.39, 1.42), KNR(-.26, .34, .89)), (.19, BLX + v3(0, -.03, .02), BLR), (T, BLX, BLR)], [(0, 1), (.02, 1), (.07, 0), (T, 0)]); c['right'] = rh(t, [(0, 0), (.09, 1), (T, 1)]); c['left'] = dict(lh(t, [(0,), (.10, (.19, -.36, 1.20), (-.4, -.75, -.2), (-.5, .3, -.6), OPEN), (T, *BLL, FIST)]), grip=keys(t, [(0, 0), (.135, 0), (.220, 1), (T, 1)]), z=BLZ[1])
    ft = guard_feet(t); ft.step('Left', .04, .16, ankle=BLA['Left'][0], yaw=6, lift=.03, off=12, land=-3); ft.step('Right', .09, .22, ankle=BLA['Right'][0], yaw=-48, lift=.03, off=14, land=4); c['feet'] = ft.out(); c.ft = ft; return t, c, False


def block_loop():
    T = 1.6; t = tm(T); o = lambda ph=0., n=1: Z0(sn(t, T, n, ph)); z = 0 * t; c = base(t); c['pos'] = v3(*BL['pos']) + np.stack([.004 * o(.7), .004 * o(1.), -.009 * o()], 1); c['hips'] = v3(*BL['hips']) + np.stack([.6 * o(), .8 * o(.6), z], 1); c['spine'] = v3(*BL['spine']) + np.stack([-1.3 * o(-.4), .7 * o(-.6), z], 1); c['look'] = v3(*BL['look']) + np.stack([.7 * o(-.8), 1.4 * o(.5), z], 1); c['bristle'] = 7 + 1.6 * o(-.3)
    cn(t, c, None, [(0, 0), (T, 0)]); c['wc'] = 1.; c['wx'] = BLX + np.stack([z, .004 * o(.4), .006 * o(-.5)], 1); c['wr'] = rot((1., 0, 0), np.radians(.8 * o(-.3))) @ BLR; c['right'] = dict(grip=1., z=BLZ[0]); c['left'] = dict(z=BLZ[1], grip=1.); c['feet'] = {k: dict(at=v[0], yaw=v[1]) for k, v in BLA.items()}; return t, c, True


def block_hit():
    """a blow lands on the shaft: the arms give way, the body takes it down into the legs, then pushes back"""
    T = .45; t = ts(T); c = base(t, bristle=keys(t, [(0, 7), (.05, 0), (.14, 16), (.28, 5), (T, 7)]), **{k: [(0, BL[k]), (.05, tuple(np.asarray(BL[k]) + v3(*o))), (.12, tuple(np.asarray(BL[k]) + 1.12 * v3(*o))), (.27, tuple(np.asarray(BL[k]) - .14 * v3(*o))), (T, BL[k])] for k, o in (('pos', (0, .075, -.070)), ('hips', (-7, -4, 0)), ('spine', (-6, -7, 2)), ('look', (6, -5, 3)))}); X = BLX
    cn(t, c, [(0, X, BLR), (.04, X + v3(.015, .100, .02), rot((1., 0, 0), np.radians(-12)) @ BLR), (.11, X + v3(.015, .115, .01), rot((1., 0, 0), np.radians(-15)) @ BLR), (.26, X + v3(0, -.030, 0), rot((1., 0, 0), np.radians(4)) @ BLR), (T, X, BLR)], [(0, 0), (T, 0)]); s_ = (np.sin(t * 95) * np.exp(-t * 14))[:, None] * smooth(.0, .03, t)[:, None]; c['wx'] = c['wx'] + s_ * v3(.006, .010, .004); c['look'] = c['look'] + s_ * v3(1.5, 0, 1); c['right'] = dict(grip=1., z=BLZ[0]); c['left'] = dict(z=BLZ[1], grip=1.)
    ft = guard_feet(t, 1); ft.heel('Left', (0, 0), (.06, -5), (.14, -4), (.24, 0)); c['feet'] = ft.out(); c.ft = ft; return t, c, False


def block_end():
    T = .40; t = ts(T); c = base(t, bristle=keys(t, [(0, 7), (.2, 1), (T, 0)]), **{k: [(0, BL[k]), (.12, tuple(np.asarray(BL[k]) * .7 + np.asarray(DEF[k]) * .3)), (.31, tuple(np.asarray(DEF[k]) * 1.03 - .03 * np.asarray(BL[k]))), (T, None)] for k in BL})
    cn(t, c, [(0, BLX, BLR), (.12, (-.31, -.38, 1.44), KNR(-.28, .28, .90)), (.24, (-.32, -.29, 1.17), KNR(.0, .05, 1)), (T, (-.31, -.26, 1.12), KNR(.03, .06, 1))], [(0, 0), (.13, 0), (.24, 1), (T, 1)], [(0, TIP0 + v3(0, 0, .03), KN0 + v3(0, 0, .03)), (.18, TIP0 + v3(0, 0, .03), KN0 + v3(0, 0, .03)), (.25, TIP0, KN0), (T, TIP0, KN0)]); c['right'] = rh(t, [(0, 1), (.22, 1), (.34, 0), (T, 0)]); c['left'] = dict(lh(t, [(0, *BLL, FIST), (.13, (.20, -.36, 1.22), (-.3, -.8, -.4), (-.6, .3, -.5), REL), (T,)]), grip=keys(t, [(0, 1), (.06, 0), (T, 0)]), z=BLZ[1], release=.13)
    ft = guard_feet(t, 1); ft.step('Left', .08, .21, ankle=ST_L, yaw=YL, lift=.03, off=12, land=-3); ft.step('Right', .20, .34, ankle=ST_R, yaw=YR, lift=.03, off=14, land=4); c['feet'] = ft.out(); c.ft = ft; return t, c, False


def hit():
    """a blow to the chest: the ribs go back first, beak and quills whip after them, one step catches the weight; the cane never leaves the ground"""
    T = .65; t = ts(T); c = base(t, pos=[(0, None), (.07, (-.008, .095, -.075)), (.17, (-.008, .110, -.100)), (.38, (-.008, .035, -.055)), (T, None)], hips=[(0, None), (.07, (-7, -20, 3)), (.18, (-2, -19, 3)), (.40, (3, -14, 2)), (T, None)], spine=[(0, None), (.065, (-22, 0, 3)), (.17, (-7, 4, -1)), (.29, (15, 6, -4)), (.46, (8, 4, -2)), (T, None)], look=[(0, None), (.045, (12, 4, 0)), (.10, (-20, -14, 8)), (.24, (18, 3, -2)), (.42, (6, -2, 2)), (T, None)], bristle=keys(t, [(0, 0), (.04, -5), (.12, 20), (.26, 11), (.45, 3), (T, 0)]), jaw=keys(t, [(0, 2), (.06, 14), (.16, 12), (.3, 3), (T, 2)]))
    cn(t, c, None, None, [(0, TIP0, KN0), (.07, TIP0, KN0 + v3(-.03, .030, 0)), (.19, TIP0, KN0 + v3(-.02, .075, 0)), (.40, TIP0, KN0 + v3(0, .015, 0)), (T, TIP0, KN0)]); c['right'] = rh(t, [(0, 0), (.06, .9), (.30, .9), (.50, 0), (T, 0)], z=[(0, .020), (T, .020)])
    c['left'] = lh(t, [(0,), (.05, (.12, -.28, 1.30), None, None, OPEN), (.13, (.38, -.46, 1.46), (.25, -.85, .35), (-.4, -.1, -.9), OPEN), (.25, (.10, -.255, 1.42), (-.62, -.05, .30), (-.1, .98, -.1), REL), (.42, (.10, -.255, 1.40), (-.68, -.05, .15), (-.1, .98, -.1), CLAW), (T,)], spread=keys(t, [(0, 4), (.12, 12), (.3, 5), (T, 4)]))
    ft = Feet(PN, t, dict(Left=(ST_L, YL), Right=(ST_R, YR))); ft.step('Right', .05, .18, ankle=(-.150, .315, 0), yaw=-46, lift=.05, off=16, land=12); ft.heel('Left', (.02, 0), (.10, -9), (.22, 0)); ft.step('Right', .38, .54, ankle=ST_R, yaw=YR, lift=.03, off=18, land=3); c['feet'] = ft.out(); c.ft = ft; return t, c, False


# ---------------------------------------------------------------- the vial
PIN = dict(np.load('grasp_apo.npz')); VC, VD, VN, VE = G.vials()[0]; VB = SK.P[IX['Vial']] - VC                   # VB: from the middle of the glass to its bone


def pinch(phi=10.):
    """wrist, fingers, palm (chest space) of the left hand that holds the vial in its loop; phi: how far the fingers point into the chest"""
    h, a = np.radians(float(PIN['ph'])), np.radians(phi); f0, p0 = np.cos(h) * VE - np.sin(h) * VD, -VN; fd, pl = np.cos(a) * f0 + np.sin(a) * p0, np.cos(a) * p0 - np.sin(a) * f0; return VC - basis(fd, pl) @ basis(v3(1, 0, 0), v3(0, 0, -1)).T @ PIN['pc'], fd, pl


def carried(t, t0, t1, soft=.05):
    """the vial goes with the hand from t0 (out of the loop) to t1 (back in it); as firm as the grip was at t0"""
    f0 = int(round(t0 * FPS)); k = smooth(t0 - soft, t0, t) * smooth(t1 + soft, t1, t)
    def f(S):
        u, h, i = IX['UpperChest'], IX['LeftHand'], IX['Vial']; U, D_, X, Y = S.D[:, u], S.D[:, h], S.X[:, u], S.X[:, h]; r = SK.P[i] - SK.P[u]; x0 = X + mv(U, r); W, fd, pl = pinch(); Q = basis(fd, pl) @ basis(v3(1, 0, 0), v3(0, 0, -1)).T; x1 = Y + mv(D_, Q.T @ (SK.P[i] - W)); return x0 * (1 - k)[:, None] + x1 * k[:, None], between_rot(U, D_ @ Q.T, k), 1.
    return f


def cast_1():
    """takes a vial from the bandolier (0.24 s), coils up behind the raised shoulder and flings its content backhand at the enemy (0.60 s); then the vial goes back into its loop (1.14 s)"""
    T = 1.55; t = ts(T); g, gf, gp = pinch(); up = g - .055 * VD + v3(.0, -.035, .0); c = base(t, pos=[(0, None), (.20, (-.012, .020, -.034)), (.45, (-.034, .042, -.082)), (.50, (-.030, .032, -.086)), (.61, (.022, -.062, -.078)), (.74, (.026, -.072, -.068)), (.98, (.008, -.030, -.044)), (1.2, (-.010, .010, -.034)), (T, None)], hips=[(0, None), (.20, (2, -17, 1)), (.45, (-2, -30, 3)), (.50, (0, -28, 2)), (.61, (9, 4, -2)), (.72, (10, 9, -3)), (.98, (5, -4, 0)), (1.22, (1, -13, 1)), (T, None)], spine=[(0, None), (.20, (10, 2, 0)), (.45, (1, -22, 5)), (.51, (2, -21, 4)), (.62, (11, 17, -4)), (.73, (13, 21, -6)), (.98, (11, 9, -2)), (1.18, (9, 4, 0)), (T, None)],
             look=[(0, None), (.17, (17, 3, 5)), (.27, (12, 0, 4)), (.45, (2, -6, 8)), (.52, (0, -2, 5)), (.64, (11, 3, -5)), (.80, (8, 4, -5)), (.98, (6, 4, -2)), (1.12, (15, 4, 5)), (1.24, (8, 0, 3)), (T, None)], bristle=keys(t, [(0, 0), (.22, 1), (.45, 15), (.55, 9), (.66, 17), (.95, 5), (1.2, 0), (T, 0)]), jaw=keys(t, [(0, 2), (.45, 3), (.58, 15), (.74, 12), (.95, 3), (T, 2)]))
    cn(t, c, None, None, [(0, TIP0, KN0), (.20, TIP0, KN0), (.46, TIP0, KN0 + v3(-.015, .085, 0)), (.62, TIP0, KN0 + v3(.010, -.050, 0)), (.76, TIP0, KN0 + v3(.012, -.055, 0)), (1.2, TIP0, KN0), (T, TIP0, KN0)])
    c['left'] = lh(t, [(0,), (.10, (.115, -.310, 1.330), (-.93, .04, -.10), (-.05, .85, -.50), OPEN), (.19, g + v3(.012, -.030, 0), gf, gp, REL), (.235, g, gf, gp, REL), (.255, g - .008 * VD, gf, gp, REL), (.315, up, gf + v3(0, -.05, 0), gp, REL), (.45, (-.135, -.300, 1.545), (-.80, .26, .50), (.36, .92, -.10), REL), (.505, (-.120, -.330, 1.555), (-.88, .02, .42), (.30, .94, .10), REL), (.555, (.145, -.480, 1.555), (-.20, -.95, .22), (-.92, .22, .10), REL), (.605, (.455, -.430, 1.545), (.62, -.76, .16), (-.62, -.52, .52), REL), (.665, (.600, -.260, 1.520), (.90, -.38, .10), (-.12, -.40, .90), REL), (.78, (.610, -.170, 1.455), (.93, -.30, -.10), (.02, -.35, .93), REL), (.92, (.420, -.310, 1.380), (.45, -.80, .20), (-.70, -.20, .60), REL), (1.04, up + v3(.045, -.035, 0), gf + v3(.10, -.12, 0), gp, REL), (1.10, g - .050 * VD + v3(0, -.004, 0), gf, gp, REL), (1.15, g, gf, gp, REL), (1.175, g, gf, gp, REL), (1.25, g + v3(.035, -.060, -.010), gf + v3(.05, -.1, -.1), gp, OPEN), (1.42, (.082, -.300, 1.290), None, None, REL), (T,)],
                   spread=keys(t, [(0, 4), (.12, 11), (.2, 4), (1.18, 4), (1.26, 10), (T, 4)]), pose=(keys(t, [(0, 0), (.13, .45), (.18, .55), (.24, 1), (1.155, 1), (1.20, .55), (1.27, 0), (T, 0)]), PIN['pF'], PIN['pT']), clav=keys(t, [(0, (0, 0, 0)), (.24, (0, 4, 3)), (.46, (0, 14, 4)), (.62, (0, 0, 3)), (.78, (0, -5, 2)), (1.1, (0, 4, 3)), (T, (0, 0, 0))]))
    ft = Feet(PN, t, dict(Left=(ST_L, YL), Right=(ST_R, YR))); ft.heel('Left', (.26, 0), (.42, 16)); ft.step('Left', .45, .60, ankle=(.150, -.345, 0), yaw=22, lift=.05, off=20, land=-13); ft.heel('Right', (.50, 0), (.64, 26), (.80, 24), (.98, 6), (1.05, 0)); ft.pivot('Right', .50, .64, -22, heel=0.); ft.step('Left', .98, 1.17, ankle=ST_L, yaw=YL, lift=.04, off=18, land=4); ft.step('Right', 1.20, 1.36, ankle=ST_R, yaw=YR, lift=.025, off=14, land=4); c['feet'] = ft.out(); c.ft = ft; c['vial'] = carried(t, .245, 1.15); return t, c, False


def cast_2():
    """lifts the cane by its middle, strokes the amber with his long fingers while the quills rise, then thrusts the glowing knob at the enemy (1.03 s), holds it there and plants the cane again (1.66 s)"""
    T = 1.90; t = ts(T); UPX, UPR = v3(-.215, -.455, 1.255), KNR(.05, -.05, 1.); c = base(t, pos=[(0, None), (.12, (-.012, .016, -.052)), (.40, (-.018, .034, -.030)), (.78, (-.030, .050, -.040)), (.92, (-.036, .072, -.082)), (1.03, (.020, -.118, -.120)), (1.12, (.024, -.132, -.126)), (1.36, (.022, -.124, -.120)), (1.62, (-.002, -.010, -.050)), (T, None)], hips=[(0, None), (.12, (3, -14, 1)), (.40, (0, -14, 1)), (.78, (-2, -17, 2)), (.92, (-3, -28, 3)), (1.03, (12, -4, -2)), (1.12, (13, -2, -2)), (1.36, (12, -3, -2)), (1.62, (3, -11, 0)), (T, None)], spine=[(0, None), (.12, (10, 3, 0)), (.40, (3, 3, -3)), (.78, (1, 0, -4)), (.93, (-6, -10, -2)), (1.04, (15, 18, 2)), (1.13, (17, 20, 2)), (1.36, (15, 19, 2)), (1.62, (10, 7, 0)), (T, None)],
             look=[(0, None), (.14, (12, -4, 0)), (.38, (15, -8, -4)), (.60, (17, -10, -9)), (.82, (13, -8, -4)), (.94, (2, -3, 0)), (1.06, (6, 0, 5)), (1.38, (5, -1, 6)), (1.62, (8, -4, 0)), (T, None)], bristle=keys(t, [(0, 0), (.35, 5), (.80, 21), (.92, 11), (1.10, 25), (1.36, 20), (1.6, 4), (T, 0)]), jaw=keys(t, [(0, 2), (.5, 5), (.9, 6), (1.02, 17), (1.34, 13), (1.55, 3), (T, 2)]))
    cn(t, c, [(0, (-.31, -.27, 1.12), KNR(.03, .06, 1)), (.04, (-.31, -.28, 1.13), KNR(.03, .05, 1)), (.16, (-.310, -.390, 1.220), KNR(0, -.08, 1.)), (.34, UPX + v3(-.02, 0, -.01), UPR), (.46, UPX, UPR), (.80, UPX + v3(.006, .012, .024), KNR(.07, -.02, 1.)), (.92, (-.345, -.100, 1.440), KNR(.13, -.66, .74)), (1.03, (-.250, -.545, 1.500), KNR(.23, -.96, .16)), (1.12, (-.248, -.558, 1.500), KNR(.24, -.96, .16)), (1.36, (-.253, -.545, 1.500), KNR(.23, -.955, .19)), (1.50, (-.375, -.390, 1.320), KNR(.13, -.60, .78)), (1.66, (-.340, -.270, 1.130), KNR(.03, .05, 1.)), (T, (-.31, -.26, 1.12), KNR(.03, .06, 1.))],
       [(0, 1), (.045, 1), (.13, 0), (1.53, 0), (1.66, 1), (T, 1)], [(0, TIP0, KN0), (1.4, TIP0 + v3(-.01, -.03, .03), KN0 + v3(0, 0, .03)), (1.655, TIP0, KN0), (T, TIP0, KN0)]); s_ = (np.sin(t * 58) * smooth(1.05, 1.09, t) * smooth(1.38, 1.30, t))[:, None]; c['wx'] = c['wx'] + s_ * v3(.0022, .0015, .0030)
    c['right'] = rh(t, [(0, 0), (.03, 0), (.10, 1), (1.62, 1), (1.76, 0), (T, 0)], z=[(0, GZ), (.12, GZ), (.36, -.330), (1.42, -.330), (1.63, GZ), (T, GZ)], pole=keys(t, [(0, (0, 0, 0)), (.92, (-.3, .3, .3)), (1.05, (-.5, 0, 0)), (1.36, (-.5, 0, 0)), (T, (0, 0, 0))]))
    K = c['wx'] + c['wr'][..., 2] * (ZK + .330); a = 2 * np.pi * 1.6 * smooth(.30, .92, t); az, el = np.radians(20 + 34 * np.sin(a)), np.radians(26 + 30 * np.cos(a)); d = np.stack([np.cos(el) * np.cos(az), -np.cos(el) * np.sin(az), np.sin(el)], 1); fo = np.stack([-.42 - .10 * np.cos(a), -.66 + .14 * np.sin(a), .55 - .30 * np.cos(a)], 1); fo = nrm(fo - d * (fo * d).sum(1)[:, None]); w = smooth(.30, .43, t) * smooth(.90, .82, t); k = w[:, None]
    L = lh(t, [(0,), (.12, (.130, -.340, 1.330), (-.55, -.75, .20), (-.60, .10, -.70), OPEN), (.34, (.060, -.450, 1.560), (-.42, -.66, .55), (-.85, .20, -.30), OPEN), (.84, (.060, -.450, 1.560), (-.42, -.66, .55), (-.85, .20, -.30), OPEN), (.95, (.300, -.250, 1.460), (.10, -.80, .50), (-.80, -.40, -.30), REL), (1.05, (.530, .020, 1.440), (.84, .10, -.52), (.10, .55, -.83), OPEN), (1.36, (.540, .000, 1.420), (.85, .05, -.52), (.10, .55, -.83), (9, 12, 16, 20)), (1.62, (.170, -.290, 1.260), (-.40, -.80, -.35), (-.50, .30, -.80), REL), (T,)], spread=keys(t, [(0, 4), (.3, 12), (.85, 12), (1.05, 14), (1.36, 11), (T, 4)]))
    L['at'] = L['at'] * (1 - k) + (K + d * .082 - fo * .098) * k; L['fd'] = nrm(L['fd']) * (1 - k) + fo * k; L['pl'] = nrm(L['pl']) * (1 - k) - d * k; L['curl'] = L['curl'] * (1 - k) + np.stack([20 + 4 * j + 11 * np.sin(1.5 * a - .9 * j) for j in range(4)], 1) * k; c['left'] = L
    ft = Feet(PN, t, dict(Left=(ST_L, YL), Right=(ST_R, YR))); ft.heel('Left', (.70, 0), (.90, 20)); ft.step('Left', .915, 1.035, ankle=(.135, -.420, 0), yaw=8, lift=.05, off=24, land=-15); ft.heel('Right', (.94, 0), (1.06, 28), (1.36, 26), (1.48, 8), (1.55, 0)); ft.step('Left', 1.40, 1.60, ankle=ST_L, yaw=YL, lift=.045, off=18, land=4); c['feet'] = ft.out(); c.ft = ft; return t, c, False


def cast_3():
    """raises the cane in both hands, drives its claw into the ground ahead (0.70 s), bows over it with all quills on end, then lifts the poison out of the earth with an open palm (1.35 to 1.75 s)"""
    T = 2.60; t = ts(T); TA = v3(-.120, -.590, 0); KA = v3(-.105, -.465, 1.05); c = base(t, pos=[(0, None), (.14, (-.010, .018, -.050)), (.46, (-.006, .030, .012)), (.54, (-.006, .036, .010)), (.63, (-.003, -.035, -.165)), (.70, (0, -.085, -.280)), (.84, (0, -.060, -.320)), (1.14, (0, -.055, -.305)), (1.42, (.006, -.050, -.150)), (1.74, (.004, -.010, -.010)), (1.95, (.0, -.004, -.018)), (2.3, (-.006, .006, -.040)), (T, None)], hips=[(0, None), (.14, (4, -13, 1)), (.46, (-7, -8, 0)), (.55, (-9, -7, 0)), (.63, (6, -7, 0)), (.70, (18, -7, 0)), (.84, (23, -7, 0)), (1.14, (22, -7, 0)), (1.42, (14, -2, 0)), (1.74, (-3, 1, -1)), (1.95, (-2, 0, -1)), (2.3, (3, -10, 0)), (T, None)], spine=[(0, None), (.14, (12, 3, 0)), (.46, (-14, 0, 0)), (.55, (-17, 0, 0)), (.63, (6, 0, 0)), (.70, (23, 0, 0)), (.86, (31, 0, 0)), (1.14, (29, -1, 0)), (1.42, (15, 7, 3)), (1.74, (-9, 10, 3)), (1.95, (-6, 9, 2)), (2.3, (8, 5, 0)), (T, None)],
             look=[(0, None), (.14, (12, -2, 0)), (.48, (-14, 0, 0)), (.60, (-6, 0, 0)), (.74, (22, 0, 0)), (.92, (38, 0, 0)), (1.14, (36, 0, 0)), (1.36, (14, 0, 0)), (1.74, (-9, 2, -4)), (1.95, (-6, 2, -5)), (2.3, (4, -2, 0)), (T, None)], bristle=keys(t, [(0, 0), (.45, 9), (.62, 2), (.74, 26), (.95, 30), (1.14, 28), (1.45, 16), (1.76, 27), (2.0, 21), (2.35, 3), (T, 0)]), jaw=keys(t, [(0, 2), (.5, 9), (.66, 14), (.9, 4), (1.3, 5), (1.74, 17), (2.0, 13), (2.25, 3), (T, 2)]))
    cn(t, c, [(0, (-.31, -.27, 1.12), KNR(.03, .06, 1)), (.04, (-.31, -.28, 1.13), KNR(.03, .05, 1)), (.20, (-.260, -.420, 1.360), KNR(.06, -.10, 1.)), (.46, (-.070, -.400, 1.850), KNR(.04, .16, 1.)), (.56, (-.068, -.390, 1.870), KNR(.04, .20, 1.)), (.66, (-.075, -.480, 1.520), KNR(.02, .05, 1.)), (.74, (-.080, -.540, 1.420), KNR(.02, .05, 1.)), (T, (-.31, -.26, 1.12), KNR(.03, .06, 1.))],
       [(0, 1), (.045, 1), (.13, 0), (.61, 0), (.700, 1), (T, 1)], [(0, TIP0, KN0), (.13, TIP0, KN0), (.5, TA, KA + v3(0, -.04, 0)), (.70, TA, KA + v3(0, -.055, 0)), (.86, TA, KA + v3(0, .012, 0)), (1.14, TA, KA + v3(0, .010, 0)), (1.45, TA, KA + v3(-.040, .055, 0)), (1.95, TA, KA + v3(-.070, .110, 0)), (2.02, TA, KA + v3(-.075, .110, 0)), (2.16, (TA + TIP0) / 2 + v3(-.02, 0, .062), (KA + KN0) / 2 + v3(-.040, .050, .062)), (2.30, TIP0, KN0), (T, TIP0, KN0)]); s_ = (np.sin(t * 52) * smooth(.80, .86, t) * smooth(1.20, 1.08, t))[:, None]; c['spine'] = c['spine'] + s_ * v3(.5, 0, .4)
    c['right'] = rh(t, [(0, 0), (.03, 0), (.10, 1), (2.32, 1), (2.46, 0), (T, 0)], z=[(0, GZ), (T, GZ)])
    L = lh(t, [(0,), (.12, (.100, -.360, 1.300), (-.70, -.60, .20), (-.50, .20, -.80), OPEN), (.24, (.050, -.380, 1.360), (-.80, -.50, .10), (-.30, .30, -.80), REL), (1.13, (.050, -.380, 1.360), (-.80, -.50, .10), (-.30, .30, -.80), FIST), (1.24, (.230, -.420, 1.230), (.25, -.90, -.35), (-.30, .10, .95), REL), (1.34, (.330, -.420, 1.160), (.45, -.85, -.10), (-.15, -.05, .99), CLAW), (1.55, (.400, -.430, 1.420), (.50, -.82, .22), (-.20, .10, .97), CLAW), (1.76, (.420, -.330, 1.760), (.45, -.62, .62), (-.45, .50, .74), (20, 26, 32, 38)), (1.95, (.410, -.330, 1.780), (.44, -.60, .66), (-.48, .50, .72), (34, 42, 48, 52)), (2.18, (.240, -.330, 1.450), (-.30, -.80, .30), (-.50, .30, -.60), REL), (T,)], spread=keys(t, [(0, 4), (.12, 10), (.3, 4), (1.2, 6), (1.34, 13), (1.76, 13), (2.0, 7), (T, 4)]))
    c['left'] = dict(L, grip=keys(t, [(0, 0), (.20, 0), (.34, 1), (1.12, 1), (1.20, 0), (T, 0)]), z=-.215, release=.12)
    ft = Feet(PN, t, dict(Left=(ST_L, YL), Right=(ST_R, YR))); ft.heel('Left', (.30, 0), (.52, 22)); ft.step('Left', .54, .69, ankle=(.150, -.330, 0), yaw=14, lift=.05, off=22, land=-10); ft.heel('Right', (.56, 0), (.72, 34), (1.14, 34), (1.5, 12), (1.74, 0)); ft.step('Left', 1.98, 2.18, ankle=ST_L, yaw=YL, lift=.04, off=18, land=4); c['feet'] = ft.out(); c.ft = ft; return t, c, False


DT, FD = v3(-.285, -.725, 0), nrm(v3(-1., -.24, 0))                                                  # where the claw catches his fall; where the cane falls to


def death():
    """struck to the heart he catches himself on the cane with both hands, slides down the shaft to his knees, lays his head against his fists; the cane tips away, he falls after it. last of all the long fingers draw in like the legs of a dead spider"""
    T = 3.20; t = ts(T); K = lambda *a: keys(t, list(a)); E = v3(.065, -.715, -.950); c = base(t, pos=[(0, None), (.07, (-.012, .110, -.080)), (.20, (-.015, .085, -.140)), (.45, (-.020, -.050, -.175)), (.72, (-.020, -.130, -.290)), (.98, (-.020, -.215, -.500)), (1.06, (-.020, -.218, -.530)), (1.18, (-.020, -.214, -.516)), (1.48, (-.020, -.208, -.514)), (1.72, (-.015, -.222, -.526)), (1.90, (.005, -.300, -.548)), (2.07, (.030, -.470, -.640)), (2.22, (.055, -.630, -.820)), (2.32, E), (2.40, E + v3(0, -.004, .012)), (2.52, E), (T, E)],
             hips=[(0, None), (.07, (-12, -24, 3)), (.20, (4, -22, 0)), (.45, (18, -16, 0)), (.72, (20, -13, 0)), (.98, (14, -10, 0)), (1.07, (17, -10, 0)), (1.48, (11, -9, 0)), (1.72, (16, -6, 0)), (1.90, (28, 0, 0)), (2.07, (50, 4, 1)), (2.22, (76, 7, 2)), (2.32, (88, 8, 2)), (2.40, (86.5, 8, 2)), (2.52, (88, 8, 2)), (T, (88, 8, 2))], spine=[(0, None), (.065, (-28, 0, 4)), (.20, (10, 5, -3)), (.45, (29, 4, 0)), (.72, (31, 5, 0)), (1.0, (37, 4, 0)), (1.14, (30, 3, 0)), (1.44, (20, 3, 0)), (1.72, (41, 3, 2)), (1.90, (36, 4, 2)), (2.07, (18, 6, 0)), (2.30, (-3, 7, 0)), (2.38, (-7, 7, 0)), (2.50, (-3, 7, 0)), (T, (-3, 7, 0))],
             look=[(0, None), (.045, (14, 4, 0)), (.11, (-24, -14, 9)), (.24, (20, 0, 0)), (.48, (32, 0, 0)), (1.0, (50, -4, 0)), (1.14, (30, -4, 0)), (1.44, (8, -4, 3)), (1.74, (56, -6, 6)), (1.92, (62, -4, 6)), (T, (62, 0, 0))], jaw=K((0, 2), (.06, 17), (.2, 12), (.5, 5), (1.0, 7), (1.44, 14), (1.72, 4), (2.32, 3), (2.36, 9), (2.6, 7), (T, 7)), bristle=K((0, 0), (.04, -6), (.13, 24), (.32, 12), (.8, 15), (1.06, 22), (1.44, 12), (1.76, -12), (2.2, -4), (2.36, -10), (2.6, 2), (T, 2)))
    c['gaze'] = K((0, 1), (1.74, 1), (2.14, 0), (T, 0)); c['head'] = K((0, (0, 0, 0)), (1.72, (0, 0, 0)), (2.10, (-20, 34, 0)), (2.31, (-24, 66, 0)), (2.39, (-28, 69, 0)), (2.52, (-24, 70, 0)), (T, (-24, 70, 0))); c['air'] = K((0, 1), (2.2, 1), (2.6, 0), (T, 0)); c['still'] = K((0, 0), (.6, 0), (1.0, 7), (1.75, 7), (1.95, 3), (2.25, 6), (2.45, 14), (T, 16)); c['push'] = K((0, .012), (.60, .012), (1.0, .0025), (2.32, .0025), (2.55, .007), (T, .007)); c['layers'] = True; c['lie'] = smooth(2.10, 2.42, t); c['soft'] = 1.4; c['loose'] = K((0, 1), (2.2, 1), (2.7, 4), (T, 4)); c['firm'] = K((0, 0), (1.70, 0), (1.95, 45), (2.32, 45), (2.75, 0), (T, 0)); c['hang'] = K((0, .5), (1.70, .5), (2.0, .05), (2.35, .05), (2.75, .5), (T, .5))                       # heavy cloth on the ground comes to rest
    # the cane: caught ahead of him, then it falls away
    f = [(0, TIP0, KN0), (.07, TIP0, KN0 + v3(-.01, .095, 0)), (.19, TIP0, KN0 + v3(.0, .075, 0)), (.31, (TIP0 + DT) / 2 + v3(-.01, 0, .070), v3(-.250, -.340, 1.120)), (.43, DT, v3(-.170, -.560, 1.040)), (.72, DT, v3(-.170, -.600, 1.040)), (1.02, DT, v3(-.170, -.620, 1.040)), (1.48, DT, v3(-.170, -.600, 1.040)), (1.70, DT, v3(-.165, -.640, 1.040)), (T, DT, v3(-.165, -.640, 1.040))]
    tip, to = K(*[(a, b) for a, b, _ in f]), K(*[(a, b) for a, _, b in f]); th = np.zeros(len(t)); a, v, d = np.radians(5.), np.radians(60.), 1 / FPS / 20; T0 = 1.66                                                    # it is gone before his arm swings forward
    for i in np.where(t > T0)[0]:
        for _ in range(20): v += 14. * np.sin(a) * d; a += v * d
        th[i] = np.degrees(a)
    th = np.where(t > T0, np.minimum(th, 88.4), 5.); tl = t[np.argmax(th >= 88.4)]; bo = lambda a, w, h: h * np.clip(1 - ((t - a - w / 2) / (w / 2)) ** 2, 0, 1); th = np.radians(th - bo(tl, .15, 4.) - bo(tl + .15, .08, 1.2)); k = smooth(1.50, 1.70, t)[:, None]; w = nrm(nrm(to - tip) * (1 - k) + (v3(0, 0, 1.) * np.cos(th)[:, None] + FD * np.sin(th)[:, None]) * k); tip = tip + v3(-.095, -.01, 0) * smooth(1.76, 2.24, t)[:, None] + v3(0, 0, .013) * smooth(1.84, 2.19, t)[:, None]; c['stand'] = (tip, tip + w, 1.); c['tl'] = tl
    c['right'] = dict(sp='world', at=K((0, (-.3, -.6, .85)), (1.56, (-.32, -.60, .74)), (1.66, (-.38, -.54, .64)), (1.78, (-.43, -.49, .53)), (1.90, (-.46, -.57, .45)), (2.01, (-.52, -.80, .42)), (2.14, (-.595, -1.03, .24)), (2.26, (-.640, -1.130, .096)), (2.34, (-.650, -1.150, .078)), (2.62, (-.650, -1.150, .078)), (2.80, (-.647, -1.148, .100)), (3.04, (-.644, -1.146, .096)), (T, (-.644, -1.146, .096))), fd=K((0, (-.2, -.7, -.5)), (1.56, (-.2, -.7, -.5)), (1.68, (-.22, -.40, -.85)), (1.80, (-.18, -.12, -.97)), (1.92, (-.28, -.12, -.93)), (2.04, (-.50, -.45, -.55)), (2.14, (-.70, -.60, .08)), (2.27, (-.80, -.55, -.10)), (2.62, (-.80, -.55, -.10)), (3.04, (-.80, -.55, .04)), (T, (-.80, -.55, .04))), pl=K((0, (.6, 0, -.8)), (1.56, (.6, 0, -.8)), (1.80, (.95, .10, -.15)), (1.94, (.80, .35, -.35)), (2.2, (0, 0, -1)), (T, (0, 0, -1))), curl=K((0, REL), (1.4, REL), (1.5, FIST), (1.57, FIST), (1.70, REL), (1.94, REL), (2.08, OPEN), (2.30, (2, 3, 5, 8)), (2.46, (10, 12, 14, 18)), (2.62, (10, 12, 14, 18)), (3.04, (50, 56, 62, 68)), (T, (50, 56, 62, 68))), spread=K((0, 4), (2.3, 10), (2.6, 9), (3.04, 5), (T, 5)), knob=K((0, 1), (1.2, 1), (1.3, 0), (T, 0)), grip=K((0, 0), (.05, 1), (1.55, 1), (1.65, 0), (T, 0)), z=K((0, .020), (.07, .020), (.30, GZ), (.58, -.040), (1.0, -.215), (1.08, -.225), (1.46, -.235), (1.64, -.275), (T, -.275)), pole=K((0, (0, 0, 0)), (1.0, (-.4, .2, .1)), (1.55, (-.4, .2, .1)), (1.80, (-.3, .5, 0)), (2.2, (-1., -.3, .3)), (T, (-1., -.3, .3))))
    L = K((0, HL0), (.05, HL0 + v3(.03, -.03, .03)), (.13, (.40, -.44, 1.36)), (.31, (.10, -.60, 1.16)), (1.58, (.02, -.66, .66)), (1.72, (.10, -.70, .50)), (1.88, (.24, -.80, .36)), (2.05, (.36, -1.04, .22)), (2.20, (.41, -1.26, .105)), (2.33, (.43, -1.36, .078)), (2.7, (.43, -1.36, .078)), (2.88, (.43, -1.355, .100)), (3.1, (.43, -1.352, .094)), (T, (.43, -1.352, .094)))
    c['left'] = dict(sp='world', at=L, fd=K((0, FL0), (.13, (.25, -.85, .35)), (.31, (-.5, -.8, 0)), (1.6, (-.3, -.7, -.6)), (1.88, (.15, -.85, -.50)), (2.10, (.20, -.95, .10)), (2.24, (.12, -.98, -.10)), (2.7, (.12, -.98, -.10)), (3.1, (.10, -.98, .04)), (T, (.10, -.98, .04))), pl=K((0, PL0), (.13, (-.4, -.1, -.9)), (.31, (-.7, .2, -.6)), (1.6, (-.6, .2, -.7)), (1.88, (-.2, .4, -.8)), (2.16, (0, 0, -1)), (T, (0, 0, -1))), curl=K((0, REL), (.12, OPEN), (.35, REL), (1.5, FIST), (1.575, FIST), (1.74, REL), (1.95, OPEN), (2.28, (2, 3, 5, 8)), (2.42, (9, 11, 13, 17)), (2.70, (9, 11, 13, 17)), (3.10, (42, 50, 57, 64)), (T, (42, 50, 57, 64))), spread=K((0, 4), (.12, 12), (.35, 4), (1.7, 4), (2.3, 10), (2.7, 9), (3.1, 5), (T, 5)), grip=K((0, 0), (.24, 0), (.42, 1), (1.50, 1), (1.61, 0), (T, 0)), z=K((0, -.16), (.45, -.165), (.60, -.18), (1.0, -.365), (1.08, -.375), (1.5, -.385), (1.7, -.46), (T, -.46)), release=.14, pole=K((0, (0, 0, 0)), (1.6, (.3, .1, .1)), (2.2, (1., -.3, .3)), (T, (1., -.3, .3))))
    ft = Feet(PN, t, dict(Left=(ST_L, YL), Right=(ST_R, YR))); ft.step('Right', .05, .20, ankle=(-.140, .360, 0), yaw=-24, lift=.05, off=16, land=22); ft.step('Left', .26, .48, ankle=(.130, .360, 0), yaw=8, lift=.07, off=30, land=34); q0 = ft.out()
    for sd, m, a0 in (('Left', 1, .360), ('Right', -1, .360)):
        q = q0[sd]; k = smooth(1.86, 2.24, t); q['yaw'] = q['yaw'] * (1 - k) + k * m * 15.; e = K((0, a0), (.52, a0), (1.84, a0), (2.24, .770 + .008 * m), (2.32, .792 + .010 * m), (T, .792 + .010 * m)); q['at'] = np.stack([q['at'][:, 0] * (1 - k) + k * m * .125, np.where(t < .52, q['at'][:, 1], e), q['at'][:, 2] + .085 * np.sin(np.pi * np.clip((t - 1.86) / .46, 0, 1)) + .040 * smooth(1.86, 2.22, t)], 1); q['pitch'] = np.where(t < .52, q['pitch'], K((.52, float(np.interp(.52, t, q['pitch']))), (.78, 58), (1.0, 75), (1.86, 75), (2.26, 0), (T, 0))); q['tip'] = K((0, 0), (1.86, 0), (2.28, 137), (T, 139)); q['low'] = K((0, 0), (.60, 0), (1.0, 30), (1.84, 35), (2.16, 30), (2.32, 78), (T, 78))
    c['feet'] = q0; return t, c, False


CLIPS = dict(Idle=idle, Walk=walk, Walk_Cane=walk_cane, Run=run, Jump_Start=jump_start, Jump_Air=jump_air, Land=land, Block_Start=block_start, Block_Loop=block_loop, Block_Hit=block_hit, Block_End=block_end, Hit=hit, Cast_1=cast_1, Cast_2=cast_2, Cast_3=cast_3, Death=death);
MEET = dict(Jump_Start=('Idle', 'Jump_Air'), Land=('Jump_Air', 'Idle'), Block_Start=('Idle', 'Block_Loop'), Block_Hit=('Block_Loop', 'Block_Loop'), Block_End=('Block_Loop', 'Idle'), Hit=('Idle', 'Idle'), Cast_1=('Idle', 'Idle'), Cast_2=('Idle', 'Idle'), Cast_3=('Idle', 'Idle'), Death=('Idle', None))
PAIRS = [(a, 'Idle') for a in 'Land Block_End Hit Cast_1 Cast_2 Cast_3'.split()] + [('Jump_Start', 'Jump_Air'), ('Jump_Air', 'Land'), ('Block_Start', 'Block_Loop'), ('Block_Loop', 'Block_Hit'), ('Block_Hit', 'Block_Loop'), ('Block_Loop', 'Block_End')] + [('Idle', a) for a in 'Jump_Start Block_Start Hit Cast_1 Cast_2 Cast_3 Death'.split()]
SOFT = [i for i, q in enumerate(SK.names) if any(k in q for k in ('Quills', 'Coat', 'Flask', 'Bottle', 'Vial'))]; LEAVE = dict(Jump_Start=.22); SHADOW = (1.9, (0, 0, 1.0))
GROUND = dict(Walk=(0, WALK_V, 0), Walk_Cane=(0, CANE_V, 0), Run=(0, RUN_V, 0)); SPEED = dict(Walk=WALK_V, Walk_Cane=CANE_V, Run=RUN_V)
AUDIT = dict(tool=('cane', 'canebrass', 'knob'), shaft=('Cane', ZT + .02, ZK), arm=('arm_L', 'arm_R', 'hand_L', 'hand_R', 'sleeve_L', 'sleeve_R'), profile=PN.trunk, bands=BANDS, skull=((0, .030, .115), (.105, .140, .145)), soft=('Coat', 'Quills', 'Flask', 'Bottle', 'Vial'))


COATSET = dict(Jump_Air=dict(mend=True), Walk_Cane=dict(cane=.012), Block_Loop=dict(cane=.012), Jump_Start=dict(push=.03, its=10), Land=dict(push=.03, its=10), Death=dict(kneel=True, its=8))                                                                 # how the coat is laid in single clips, see followers
try: COATSET.update(__import__('json').loads(__import__('os').environ.get('COATSET', '{}')))
except ValueError: pass


def _solved(name): t, c, loop = CLIPS[name]()[:3]; c.update(COATSET.get(name, {})); S = solve(t, c, loop); return S if loop or name not in MEET else meet(S, *[None if k is None else POSES.d.get(k) for k in MEET[name]], slow=SOFT)


POSES = Poses('out/apo/poses.pkl', ['apo_anim.py', 'apo_rig.py', 'out/apo/skel.pkl', 'fighter.py', 'cloth.py', 'skel.py', 'cover.py', 'cover_apo.npz'], ['Idle', 'Jump_Air', 'Block_Loop'], _solved)


def bake(name):
    t, c, loop = CLIPS[name]()[:3]; c.update(COATSET.get(name, {})); P = POSES.load() if name in MEET else None; S = solve(t, c, loop); log = dict(PN.log)
    if P is not None: a, b = MEET[name]; meet(S, None if a is None else P[a], None if b is None else P[b], slow=SOFT); tuck(S, (a is not None, b is not None), c.get('mend', False), c.get('lay', 1.)); i = IX['Cane']; S.weapon = (S.X[:, i], S.D[:, i])
    return dict(name=name, S=S, loop=loop, t=t, c=c, log=log)
