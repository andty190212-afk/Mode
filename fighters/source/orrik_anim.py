"""every movement of Orrik, spider form. in place, 30 fps"""
import numpy as np, sys, pickle
from skel import *
import orrik_model as G, orrik_rig as R, orrik_asm as A, human
FPS = 30; SK = R.skeleton(); LEGS = [f'{s}{i + 1}' for s, i in A.LEGS]; UP = v3(0, 0, 1)
FOOT = {f'{s}{i + 1}': G.leg_frame(s, i)[0](G.TIP) * (1, 1, 0) for s, i in A.LEGS}                   # neutral stance on the ground
DIRR = {k: nrm(SK.tail[SK.ix[f'Leg{k}_Claw']] - SK.P[SK.ix[f'Leg{k}_Claw']]) for k in LEGS}
LCLAW = {k: np.linalg.norm(SK.tail[SK.ix[f'Leg{k}_Claw']] - SK.P[SK.ix[f'Leg{k}_Claw']]) for k in LEGS}
OUTW = {k: nrm((SK.P[SK.ix[f'Leg{k}_Claw']] - SK.P[SK.ix[f'Leg{k}_Coxa']]) * (1, 1, 0)) for k in LEGS}
mir = v3(-1, 1, 1)
stretch = {}; REACH = {}


def claw_dir(k, tip, D, lean=1.0):
    """claw follows the reach of the leg: upright when the foot is close, slanted when it is far"""
    c = SK.P[SK.ix[f'Leg{k}_Coxa']]; h = tip - c; h = h.copy(); h[:, 2] = 0; r = np.linalg.norm(h, axis=1); r0 = np.linalg.norm((FOOT[k] - c) * (1, 1, 0)); a = np.radians(11) + np.radians(34) * lean * np.tanh((r - r0) / .8); o = h / r[:, None]; return o * np.sin(a)[:, None] - UP * np.cos(a)[:, None]


def leg(S, k, tip, cd=None, pole=None):
    p = f'Leg{k}_'; tip = np.broadcast_to(np.asarray(tip, float), (S.F, 3)).copy(); cd = claw_dir(k, tip, None) if cd is None else nrm(np.broadcast_to(np.asarray(cd, float), (S.F, 3))); ank = tip - cd * LCLAW[k]; B, x = S.frame(p + 'Coxa')
    v = mv(T_(B), ank - x); r = SK.P[SK.ix[p + 'Claw']] - SK.P[SK.ix[p + 'Coxa']]; yaw = np.arctan2(v[:, 1], v[:, 0]) - np.arctan2(r[1], r[0]); yaw = (yaw + np.pi) % (2 * np.pi) - np.pi; hz = np.hypot(v[:, 0], v[:, 1]); yaw = yaw * smooth(.05, .7, hz); yaw = np.radians(62) * np.tanh(yaw / np.radians(62)); S.turn(p + 'Coxa', rot(UP, yaw))
    side = np.cross(UP, OUTW[k]); po = mv(B, UP) + .25 * mv(B, OUTW[k]) if pole is None else pole; REACH[k] = st = S.ik(p + 'Femur', p + 'Tibia', p + 'Claw', ank, po, side, soft=.97); stretch[k] = max(stretch.get(k, 0), st.max())
    i2, i3 = SK.ix[p + 'Tibia'], SK.ix[p + 'Claw']; n = mv(S.D[:, i2], side); S.D[:, i3] = basis(cd, n) @ basis(DIRR[k], side).T; f, kn = SK.ix[p + 'Femur'], SK.ix[p + 'Knee']; S.D[:, kn] = S.D[:, f] @ partial(T_(S.D[:, f]) @ S.D[:, i2], .5); S.X[:, kn] = S.X[:, i2]; S.done[kn] = True; return S


# ---------------------------------------------------------------- fingers
FING = ('Index', 'Middle', 'Ring', 'Little')


def fingers(S, side, curl, thumb=(20, 25, 25), spread=0., opp=30.):
    """curl: (F,4) or (4,) mean flexion in degrees; every joint takes its share"""
    m = 1 if side == 'Left' else -1; curl = np.broadcast_to(np.asarray(curl, float), (S.F, 4)); ax = v3(0, m, 0)          # flexion turns +x down (left hand)
    for j, f in enumerate(FING):
        for i, (n, g) in enumerate((('Proximal', .95), ('Intermediate', 1.15), ('Distal', .80))):
            Q = rot(ax, np.radians(curl[:, j] * g));
            if i == 0 and spread: Q = rot(v3(0, 0, -m), np.radians(np.full(S.F, spread * (1.5 - j)))) @ Q
            S.turn(f'{side}{f}{n}', Q)
    th = np.broadcast_to(np.asarray(thumb, float), (S.F, 3)); d = nrm(SK.P[SK.ix[side + 'ThumbDistal']] - SK.P[SK.ix[side + 'ThumbProximal']]); fl = nrm(np.cross(d, v3(m * .75, .15, .55))) * 1.0
    S.turn(side + 'ThumbMetacarpal', rot(nrm(SK.P[SK.ix[side + 'Hand']] - SK.P[SK.ix[side + 'MiddleProximal']]) * -m, np.radians(np.full(S.F, opp))) @ rot(fl, np.radians(th[:, 0]))); S.turn(side + 'ThumbProximal', rot(fl, np.radians(th[:, 1]))); S.turn(side + 'ThumbDistal', rot(fl, np.radians(th[:, 2])))


def hand_rot(side, fdir, palm):
    """world rotation of a hand whose fingers point along fdir and whose palm faces `palm`"""
    m = 1 if side == 'Left' else -1; return basis(fdir, palm) @ basis(v3(m, 0, 0), v3(0, 0, -1)).T


# ---------------------------------------------------------------- the whole figure
class Ctl(dict):
    """controls of one clip; everything has a calm default"""
    def __getattr__(self, k): return self.get(k)


HAND = dict(Left=v3(.50, -1.40, 2.52), Right=v3(-.43, -1.33, 2.36)); FDIR = dict(Left=v3(-.32, -.92, -.20), Right=v3(.40, -.88, -.06)); PALM = dict(Left=v3(-.12, -.14, -1), Right=v3(.18, -.22, -1)); ELBOW = dict(Left=v3(1, .35, -.50), Right=v3(-1, .35, -.50)); CURL = np.array([14, 20, 27, 34.])
span = lambda t, loop: t[-1] + 1 / FPS if loop else t[-1]


def upper(S, c, loop):
    """the man on top: spine, head, two long arms held like a puppeteer's"""
    t, F = S.t, S.F; z = np.zeros((F, 3)); g = lambda k, d=z: np.broadcast_to(d if c.get(k) is None else c[k], (F, 3)); b = S.D[:, SK.ix['Body']]; T = span(t, loop); n = max(1, round(T / 2.0)); calm = partial(T_(b), c.get('steady', .65)); S.turn('Spine', partial(calm, .5) @ pyr(g('spine') * .5)); S.turn('Chest', partial(calm, .5) @ pyr(g('spine') * .5 + g('chest'))); S.turn('Neck', pyr(g('head') * .45)); S.turn('Head', pyr(g('head') * .55)); ch = SK.ix['Chest']; D0, X0 = S.D[:, ch], S.X[:, ch]
    for side, m in (('Left', 1), ('Right', -1)):
        S.turn(side + 'Shoulder', pyr(g('sh_' + side))); wr = X0 + mv(D0, g('hand_' + side, HAND[side]) - SK.P[ch]); fd, pl, po = (nrm(mv(D0, nrm(g(k + side, d[side])))) for k, d in (('fdir_', FDIR), ('palm_', PALM), ('elbow_', ELBOW))); S.ik(side + 'UpperArm', side + 'LowerArm', side + 'Hand', wr, po, v3(0, 0, -m), end=hand_rot(side, fd, pl), twist=.55)
        w = np.stack([np.sin(2 * np.pi * n * t / T - j * .85 + (m < 0) * 1.6) for j in range(4)], 1) * np.reshape(np.broadcast_to(c.get('play', 1.), (F,)), (-1, 1)) * (9, 10, 11, 12); cu = np.broadcast_to(CURL if c.get('curl_' + side) is None else c['curl_' + side], (F, 4)) + w; fingers(S, side, np.clip(cu, -12, 95), thumb=np.stack([12 + .20 * cu[:, 0], 14 + .30 * cu[:, 0], 12 + .35 * cu[:, 0]], 1), opp=18, spread=c.get('spread', 5.))


CAPS = [(f'Leg{k}_Femur', SK.P[SK.ix[f'Leg{k}_Femur']], SK.P[SK.ix[f'Leg{k}_Knee']], .12, .10, 1) for k in LEGS] + [('Body', (0, -.55, 1.72), (0, .62, 1.72), .24, .24)]


def followers(S, c, loop):
    """quills, feelers, fangs and the torn skirts of the coat"""
    t, F = S.t, S.F; T = span(t, loop); wd = None if c.get('wind') is None else np.broadcast_to(c['wind'], (F, 3)); kw = dict(loop=loop, wind=wd); om = 2 * np.pi / T; q = lambda n, ph=0., a=1.: a * np.sin(om * n * t + ph); n1 = max(1, round(T / 2.8)); n2 = max(1, round(T / 1.3)); fl = np.broadcast_to(c.get('flare', 0.), (F,)); rattle = np.sin(t * 74.) * np.clip(fl, 0, 1.3) * smooth(.25, .6, fl)
    for j, b in enumerate(R.BUND):
        sd = 1 if b.endswith('_L') else -1 if b.endswith('_R') else 0; mane = b.startswith('Mane'); up = np.stack([26 * fl * (.75 if mane else 1) + q(n1, j * .7, .9) + rattle * 1.1, q(n1, j + .5, .7) - sd * 10 * fl, -sd * 13 * fl + q(n1, j * 1.3, .7)], 1); chain(S, [R.qn(b, 1), R.qn(b, 2)], (210., 130.), (11., 8.), 20, base=[pyr(up), pyr(np.stack([6 * fl + q(n1, j * .7 - .7, 1.2) + rattle * 1.7, 0 * t, 0 * t], 1))], **kw)
    fo = np.broadcast_to(c.get('fang', 0.), (F,))
    for i, s in enumerate('LR'):
        m = 1 if s == 'L' else -1; S.turn('Fang_' + s, pyr(np.stack([-10 * fo + q(n2, i * .6, 1.3), m * (24 * fo + 1.5 + q(n2, i * .6 + .9, 2.0)), 0 * t], 1))); S.turn('FangInner_' + s, pyr(np.stack([-14 * fo + q(n2, i + 1.7, 2.6), m * (20 * fo + q(n2, i + 2.4, 3.0)), 0 * t], 1)))
        for a in (0, 1): k = 3 - a; chain(S, [f'Palp{a + 1}_{j + 1}_{s}' for j in range(k)], (120., 70., 48.), (8., 6., 5.), 34, base=[pyr(np.stack([q(n1, i * .8 + a + j * .7, 2.0 + 1.5 * j), 0 * t, q(n1, i + a * 2 + j * .8, 2.0 + 1.5 * j)], 1)) for j in range(k)], **kw)
    ch, ou = [], []
    for s in 'LR':
        for j in range(len(G.STRIP)): b = f'Skirt{j + 1}_1_{s}'; ch.append([b, f'Skirt{j + 1}_2_{s}']); p = SK.P[SK.ix[b]] - v3(0, .10, 0); ou.append(nrm(p * (1.5, 1, 0)))
    tm_ = c.get('skirt', 1.); drape(S, ch, ou, k=(30. * tm_, 16. * tm_), c=(4.2, 3.0), g=9.8, loop=loop, wind=wd, caps=CAPS, floor=.03, push=.006, inner=(.02, .05), hang=.75, base=[[pyr(np.stack([q(n1, j + (i > 4), 1.6), 0 * t, q(n1, j * 1.4 + i, 1.6)], 1)), np.eye(3)] for i, j in enumerate(list(range(5)) * 2)])


def solve(t, c, loop=False):
    """controls -> bones"""
    S = Solve(SK, t); F = S.F; z = np.zeros((F, 3)); g = lambda k: np.broadcast_to(z if c.get(k) is None else c[k], (F, 3)); S.turn('Root'); S.turn('Body', pyr(g('body_rot')), move=g('body')); T = span(t, loop); om = 2 * np.pi * max(1, round(T / 3.6)) / T; br = lambda ph, a: a * np.sin(om * t + ph); ab = g('abdomen')
    chain(S, ['Abdomen1', 'Abdomen2', 'Abdomen3', 'Tail'], (75., 58., 50., 60.), (9., 7.5, 6.5, 6.), 18, loop=loop, base=[pyr(ab * .42 + np.stack([br(0, -.9), 0 * t, 0 * t], 1)), pyr(ab * .32 + np.stack([br(-.6, -1.2), br(.8, .7), 0 * t], 1)), pyr(ab * .26 + np.stack([br(-1.2, -1.5), br(.3, 1.0), 0 * t], 1)), pyr(g('tail') + np.stack([br(-1.8, -3.0), br(-.3, 2.5), 0 * t], 1))])
    for k in LEGS: q = c['legs'].get(k, {}); leg(S, k, q.get('tip', FOOT[k]), q.get('dir'), q.get('pole'))
    upper(S, c, loop); followers(S, c, loop); assert S.done.all(), [SK.names[i] for i in np.where(~S.done)[0]]; return S


def arms(t, c, **K):
    """key frames of the arms on top of the calm pose. Left / Right: (time, wrist, finger direction, palm, curl); None keeps the calm value"""
    for side, L in K.items():
        for n, d, i in (('hand_', HAND, 1), ('fdir_', FDIR, 2), ('palm_', PALM, 3)): v = keys(t, [(k[0], d[side] if len(k) <= i or k[i] is None else np.asarray(k[i], float)) for k in L]); c[n + side] = v if n == 'hand_' else nrm(v)
        c['curl_' + side] = keys(t, [(k[0], CURL if len(k) <= 4 or k[4] is None else np.broadcast_to(np.asarray(k[4], float), (4,))) for k in L])
    return c


IX = SK.ix; SHADOW = (3.9, (0, .5, 1.2))                                                          # field of the shadow map in the demo
tm = lambda T: np.arange(int(round(T * FPS))) / FPS                                              # loop: the last frame is one step before the first
ts = lambda T: np.arange(int(round(T * FPS)) + 1) / FPS
sn = lambda t, T, n=1, ph=0.: np.sin(2 * np.pi * n * t / T + ph)


# ---------------------------------------------------------------- walking
VEL = .66; CYC = 2.4; DUTY = .73                                                                 # speed (model units / s), cycle, share of the cycle a foot stands
PH = dict(L4=.00, L3=.205, L2=.41, L1=.615, R4=.525, R3=.73, R2=.935, R1=.14)                    # touchdown order: a wave from the rear legs forward, sides alternate
WIDE = {1: v3(.02, -.40, 0), 2: v3(.05, -.24, 0), 3: v3(.06, .16, 0), 4: v3(-.04, .48, 0)}; WALK = {k: FOOT[k] + WIDE[int(k[1])] * (1 if k[0] == 'L' else -1, 1, 1) for k in LEGS}      # legs fan out while walking, so neighbours never touch


def steps(k, t0, t1, T=CYC, duty=DUTY):
    """steady gait: (touch down, lift off) moments of leg k that matter between t0 and t1"""
    n0 = int(np.floor(t0 / T)) - 2; return [((n + PH[k]) * T, (n + PH[k] + duty) * T) for n in range(n0, int(np.ceil(t1 / T)) + 2)]


def tread(t, k, stances, path, H=.62, home=None):
    """stances: (down, up, foothold in the world). returns tip relative to the body, lift 0..1, load 0..1"""
    F = len(t); W = np.zeros((F, 3)); up = np.zeros(F); load = np.ones(F); st = sorted(stances, key=lambda q: q[0]); hit = np.zeros(F)
    for i, (d, u, p) in enumerate(st):
        m = (t >= d) & (t <= u); W[m] = p; load[m] = np.minimum(smooth(0, .16, t[m] - d) if d > -90 else 1, smooth(0, .16, u - t[m]) if u < 90 else 1)
        if i + 1 < len(st):
            d2, _, p2 = st[i + 1]; m = (t > u) & (t < d2); q = (t[m] - u) / (d2 - u); e = smooth(.08, .94, q); W[m] = p + (p2 - p) * e[:, None]; b = np.sin(np.pi * q ** .82) ** 1.15; W[m, 2] += H * b; up[m] = b; load[m] = 0
        if d > -90: hit += np.where(t >= d, np.exp(-(t - d) * 6.) * np.sin((t - d) * 17.), 0) * (t - d < 2)
    s, th = path(t); return mv(rot(UP, -th), W - s), up, load, hit


def locomotion(t, stances, path, loop, H=.62, weight=1.0, extra=None):
    """legs, and the heavy body they carry: it leans over the legs that stand, sags where legs are lifted, shakes at every footfall"""
    F = len(t); c = Ctl(legs={}); c.way, c.turn = path(t); num = np.zeros((F, 3)); den = np.zeros(F); hz = np.zeros(F); roll = np.zeros(F); pit = np.zeros(F); air = np.zeros(F)
    for k in LEGS:
        tip, up, ld, hit = tread(t, k, stances[k], path, H); o = nrm((tip - SK.P[SK.ix[f'Leg{k}_Coxa']]) * (1, 1, 0)); cd = nrm(claw_dir(k, tip, None) - o * (.62 * up)[:, None] + v3(0, .25, 0) * up[:, None]); c['legs'][k] = dict(tip=tip, dir=cd); num += FOOT[k] * ld[:, None]; den += ld; hz += hit; roll += (1 - ld) * np.sign(FOOT[k][0]); pit += (1 - ld) * -np.sign(FOOT[k][1] - .1) ; air += 1 - ld
    cen = num / den[:, None]; cen = cen - (np.mean([WALK[k] for k in LEGS], 0) if loop else np.mean([FOOT[k] for k in LEGS], 0)); B = np.stack([.42 * cen[:, 0], .26 * cen[:, 1], -.05 - .035 * air], 1); rt = np.stack([1.15 * pit, 0 * t, 1.25 * roll], 1); s = 3.6; B, rt = blur(B, s, loop), blur(rt, s, loop); B[:, 2] -= .034 * hz; c['body'] = B * weight + v3(0, 0, -.05) * (1 - weight); c['body_rot'] = rt * weight; return c


def walk_body(c, t, T, loop=True, k=1.0):
    F = len(t); r = c['body_rot']; c['spine'] = np.stack([2.0 * k - .5 * r[:, 0], -1.6 * k * sn(t, T, 1, .4), -.6 * r[:, 2]], 1); c['chest'] = np.stack([1.0 * k + 1.0 * sn(t, T, 2, .6) * k, -1.5 * k * sn(t, T, 1, .1), .8 * k * sn(t, T, 1, 1.3)], 1); c['head'] = np.stack([-1.5 * k - .9 * sn(t, T, 2, .1) * k, 2.4 * k * sn(t, T, 1, .5), -.5 * k * sn(t, T, 1, 1.5)], 1); c['abdomen'] = np.stack([2.2 * k * sn(t, T, 2, .9), 4.5 * k * sn(t, T, 1, 2.0), 2.5 * k * sn(t, T, 1, 2.6)], 1); c['body_rot'] = r + np.stack([.6 * k * sn(t, T, 2, .3), 1.6 * k * sn(t, T, 1, .9), 0 * t], 1); return c


def sway(c, t, T, k=1.0):
    """arms ride along with the heavy steps, a little late"""
    for side, m in (('Left', 1), ('Right', -1)): c['hand_' + side] = HAND[side] + np.stack([.030 * k * sn(t, T, 1, 1.1), m * .055 * k * sn(t, T, 1, .4), .035 * k * sn(t, T, 2, -.5 + .6 * (m < 0))], 1)
    return c


fwd = lambda s: np.stack([0 * s, -s, 0 * s], 1)
mid = lambda k, s, th=0., H=WALK: rot(UP, np.array([th]))[0] @ H[k] + v3(0, -s, 0)


def walk():
    t = tm(CYC); path = lambda t: (fwd(VEL * t), 0 * t); st = {k: [(d, u, mid(k, VEL * (d + u) / 2)) for d, u in steps(k, 0, CYC)] for k in LEGS}; c = locomotion(t, st, path, True); walk_body(c, t, CYC); sway(c, t, CYC); c['wind'] = v3(0, 6.5, 0); return t, c, True


def walk_start(T=1.8):
    """leaves the calm stance and arrives exactly at the first frame of Walk"""
    t = ts(T); ta, tb = .35, 1.35; sp = lambda t: VEL * smooth(ta, tb, t); tt = np.linspace(-1, T + 6, 7001); S_ = np.cumsum(sp(tt)) * (tt[1] - tt[0]); end = np.interp(T, tt, S_); path = lambda t: (fwd(np.interp(t, tt, S_)), 0 * t); st = {}
    for k in LEGS:
        L = [(d + T, u + T, None) for d, u in steps(k, -T - 1, CYC)]; L = [(d, u, mid(k, end + VEL * ((d + u) / 2 - T))) for d, u, _ in L if d - CYC * (1 - DUTY) > .28]; first = L[0][0] - CYC * (1 - DUTY); st[k] = [(-99, max(first, .30), FOOT[k])] + L
    c = locomotion(t, st, path, False); q = smooth(.3, 1.3, t); w = Ctl(legs={}, body_rot=np.zeros((len(t), 3))); walk_body(w, t - T, CYC); i = idle_pose(t)
    for k in ('spine', 'chest', 'head', 'abdomen'): c[k] = i.get(k, np.zeros((len(t), 3))) * (1 - q)[:, None] + w[k] * q[:, None]
    c['body_rot'] = c['body_rot'] * q[:, None] + w['body_rot'] * q[:, None] + keys(t, [(0, (0, 0, 0)), (.30, (-2.2, 0, 0)), (.75, (2.8, 0, 0)), (1.2, (.6, 0, 0)), (T, (0, 0, 0))]); c['body'] = i['body'] * (1 - q)[:, None] + c['body'] * q[:, None] + keys(t, [(0, (0, 0, 0)), (.30, (0, .13, -.05)), (.75, (0, -.12, -.03)), (T, (0, 0, 0))])
    w = sway(Ctl(), t - T, CYC)
    for h in ('hand_Left', 'hand_Right'): c[h] = i[h] * (1 - q)[:, None] + w[h] * q[:, None]
    c['wind'] = v3(0, 6.5, 0) * q[:, None]; return t, c, False


def walk_stop(T=2.0):
    """starts at the first frame of Walk and settles: the mass keeps going and swings back"""
    t = ts(T); ta, tb = .15, 1.10; tt = np.linspace(-7, T + 1, 8001); v = VEL * (1 - smooth(ta, tb, tt)); S_ = np.cumsum(v) * (tt[1] - tt[0]); S_ -= np.interp(0, tt, S_); end = S_[-1]; path = lambda t: (fwd(np.interp(t, tt, S_)), 0 * t); st = {}; order = []
    for k in LEGS:
        L = [(d, u, mid(k, VEL * (d + u) / 2)) for d, u in steps(k, -CYC, CYC) if d <= 0.0001]; d, u, p = L[-1]; sw = CYC * (1 - DUTY)
        if u < 0: st[k] = [(d, u, p), (d + CYC, 99, mid(k, end, 0., FOOT))]                                 # was in the air: lands where it will rest
        else: st[k] = [(d, u, p), (None, 99, mid(k, end, 0., FOOT))]; order.append((u, k))
    for j, (u, k) in enumerate(sorted(order)): up = min(u, .10 + .145 * j); d, _, p = st[k][0]; st[k] = [(d, up, p), (up + .50, 99, mid(k, end, 0., FOOT))]
    c = locomotion(t, st, path, False); q = 1 - smooth(.2, 1.3, t); w = Ctl(legs={}, body_rot=np.zeros((len(t), 3))); walk_body(w, t, CYC); i = idle_pose(t - T); wave = np.where(t > .5, np.exp(-(t - .5) * 2.6) * np.sin((t - .5) * 5.6), 0)
    for k in ('spine', 'chest', 'head', 'abdomen'): c[k] = i.get(k, np.zeros((len(t), 3))) * (1 - q)[:, None] + w[k] * q[:, None]
    c['body_rot'] = c['body_rot'] * smooth(T, T - .5, t)[:, None] + w['body_rot'] * q[:, None] + np.stack([5.2 * wave, 0 * t, .8 * wave], 1); e = smooth(1.2, T, t)[:, None]; c['body'] = c['body'] * (1 - e) + i['body'] * e + np.stack([0 * t, -.30 * wave, -.05 * wave], 1); c['spine'] = c['spine'] + np.stack([4.5 * wave, 0 * t, 0 * t], 1); c['abdomen'] = c['abdomen'] + np.stack([-8 * wave, 0 * t, 0 * t], 1)
    w = sway(Ctl(), t, CYC)
    for h in ('hand_Left', 'hand_Right'): c[h] = i[h] * (1 - q)[:, None] + w[h] * q[:, None] + np.stack([0 * t, -.16 * wave, -.06 * wave], 1)
    c['wind'] = v3(0, 6.5, 0) * q[:, None]; return t, c, False


TURN = np.radians(19.)                                                                           # rad / s


def turning(sg):
    T, duty = 2.0, .74; t = tm(T); om = sg * TURN; path = lambda t: (np.zeros((len(t), 3)), om * t); st = {k: [(d, u, mid(k, 0, om * (d + u) / 2)) for d, u in steps(k, 0, T, T, duty)] for k in LEGS}; c = locomotion(t, st, path, True, H=.55, weight=.9); walk_body(c, t, T, k=.55); c['head'] = c['head'] + v3(0, 9 * sg, 2 * sg); c['chest'] = c['chest'] + v3(0, 5 * sg, 1.5 * sg); c['spine'] = c['spine'] + v3(0, 4 * sg, 1 * sg); c['abdomen'] = c['abdomen'] + v3(0, 6 * sg, 0)
    sway(c, t, T, .6); c['wind'] = v3(-sg * 3., 0, 0); return t, c, True


# ---------------------------------------------------------------- standing poses
def idle_pose(t, T=4.0):
    c = Ctl(legs={}); b = sn(t, T); c['body'] = np.stack([.030 * sn(t, T, 1, 1.2), .015 * sn(t, T, 1, .3), -.055 + .038 * b], 1); c['body_rot'] = np.stack([.5 * sn(t, T, 1, .6), .45 * sn(t, T, 1, 1.9), .8 * sn(t, T, 1, 1.2)], 1); c['chest'] = np.stack([-1.0 - 1.1 * sn(t, T, 1, -.4), 0 * t, .5 * sn(t, T, 1, 1)], 1); c['head'] = np.stack([2.0 + 1.2 * sn(t, T, 1, -1.0), 2.4 * sn(t, T, 1, .5), .8 * sn(t, T, 1, 2)], 1); c['spine'] = np.zeros((len(t), 3)); c['abdomen'] = np.zeros((len(t), 3)); 
    for side, m in (('Left', 1), ('Right', -1)): c['hand_' + side] = HAND[side] + np.stack([.030 * (sn(t, T, 1, .5 * m) - np.sin(.5 * m)), .025 * (sn(t, T, 1, 1.4) - np.sin(1.4)), .045 * sn(t, T, 1, 0 if m > 0 else np.pi)], 1)
    return c


def idle(T=4.0): t = tm(T); return t, idle_pose(t, T), True


def act(T, **K):
    """one-shot clip: starts and ends in the first idle pose, K adds key frames on top of it"""
    t = ts(T); i0 = idle_pose(np.array([0., 0.])); c = Ctl(legs={})
    for k in ('body', 'body_rot', 'chest', 'head', 'spine', 'abdomen'): c[k] = np.repeat(i0[k][:1], len(t), 0) + (keys(t, K[k]) if k in K else 0)
    for k in K:
        if k not in c and k != 'legs': c[k] = keys(t, K[k])
    return t, c


def inertia(c, t, k=150., z=.55, on=('body', 'body_rot', 'spine', 'chest', 'head', 'abdomen')):
    """the keyed body is only a wish: real mass follows it with a spring"""
    for j, n in enumerate(on):
        w = k * (1 - .07 * j); c[n] = spring(np.asarray(c[n], float), w, 2 * z * np.sqrt(w))
    return c


def shake(t, at, amp, w=26., d=6.): return np.where(t >= at, amp * np.exp(-(t - at) * d) * np.sin((t - at) * w), 0)


def swipe(m, K, D, T, body, rot_, spine, head, hits, extra=None, wide=None):
    """one front leg strikes; m = 1 left leg, -1 right leg"""
    t, c = act(T, body=body, body_rot=rot_, spine=spine, head=head, abdomen=[(a, (-b[0] * 1.2, -b[1] * .8, 0)) for a, b in rot_]); k = 'L1' if m > 0 else 'R1'; q = v3(m, 1, 1); tip = keys(t, [(a, np.asarray(p, float) * q) for a, p in K]); d = nrm(keys(t, [(a, np.asarray(p, float) * q) for a, p in D])); c['legs'][k] = dict(tip=tip, dir=d)
    for a, z in hits: c['body'] = c['body'] + np.stack([0 * t, 0 * t, shake(t, a, -z)], 1)
    inertia(c, t)
    if extra: arms(t, c, **extra)
    return t, c, False


N1 = tuple(FOOT['L1']); D1 = tuple(DIRR['L1'])


def swipe_1():
    """right front claw: wide horizontal reap from the right to the left"""
    K = [(0, N1), (.22, (1.75, -1.62, .55)), (.62, (2.95, -.95, 1.75)), (.80, (3.05, -.72, 1.95)), (.90, (2.62, -2.15, 1.35)), (.97, (1.20, -3.05, .95)), (1.04, (-.65, -3.10, .85)), (1.13, (-1.95, -2.55, 1.05)), (1.30, (-2.15, -2.20, 1.25)), (1.62, (-.60, -2.30, 1.15)), (1.95, (1.35, -2.00, .42)), (2.12, N1), (2.4, N1)]
    D = [(0, D1), (.35, (.60, -.10, -.80)), (.80, (.78, .30, -.55)), (.92, (.62, -.55, -.55)), (.99, (.05, -.86, -.52)), (1.06, (-.55, -.70, -.45)), (1.2, (-.80, -.35, -.48)), (1.62, (-.20, -.45, -.87)), (2.12, D1), (2.4, D1)]
    return swipe(-1, K, D, 2.4, [(0, (0, 0, 0)), (.60, (.20, .22, -.10)), (.82, (.24, .26, -.13)), (.98, (.02, -.34, -.10)), (1.12, (-.14, -.30, -.12)), (1.5, (-.05, -.08, -.03)), (2.1, (0, 0, 0))], [(0, (0, 0, 0)), (.60, (-3.0, -9, 4.5)), (.82, (-3.5, -11, 5.5)), (.98, (4.0, 7, -3.0)), (1.14, (3.0, 14, -4.5)), (1.55, (.5, 4, -1)), (2.1, (0, 0, 0))],
                 [(0, (0, 0, 0)), (.70, (-4, -8, 0)), (.98, (7, 6, 0)), (1.2, (4, 9, 0)), (1.9, (0, 0, 0))], [(0, (0, 0, 0)), (.60, (-3, 10, 0)), (.98, (6, -2, 0)), (1.2, (2, 4, 0)), (1.9, (0, 0, 0))], [(2.10, .05)], dict(Left=[(0,), (.62, (.10, -1.26, 2.70), (-.75, -.62, .10), (-.2, -.3, -1), 30), (.84, (.06, -1.20, 2.72), (-.78, -.58, .12), (-.2, -.3, -1), 34), (1.04, (1.02, -1.28, 2.46), (.62, -.78, -.05), (.30, -.55, -.75), 4), (1.35, (1.10, -1.08, 2.40), (.70, -.65, -.25), (.2, -.4, -.9), 10), (2.05,)], Right=[(0,), (.62, (-1.02, -.92, 2.86), (-.50, -.62, .60), (-.4, -.75, -.5), 8), (.84, (-1.08, -.84, 2.92), (-.52, -.55, .66), (-.4, -.80, -.45), 6), (1.02, (-.16, -1.62, 2.44), (.70, -.70, -.05), (.30, -.25, -.9), 22), (1.35, (.02, -1.50, 2.36), (.82, -.55, -.10), (.2, -.2, -1), 28), (2.05,)]))


def swipe_2():
    """left front claw: rising backhand from low right to high left"""
    K = [(0, N1), (.18, (1.10, -1.95, .50)), (.52, (-1.00, -2.30, .55)), (.68, (-1.15, -2.15, .48)), (.78, (-.20, -3.00, .55)), (.86, (1.35, -3.10, 1.10)), (.94, (2.65, -2.45, 2.10)), (1.04, (3.05, -1.50, 2.75)), (1.22, (2.95, -1.05, 2.80)), (1.55, (2.45, -1.45, 1.70)), (1.86, (1.65, -1.85, .40)), (2.0, N1), (2.3, N1)]
    D = [(0, D1), (.52, (-.65, -.25, -.72)), (.70, (-.72, -.18, -.67)), (.80, (-.10, -.85, -.52)), (.88, (.55, -.80, -.25)), (.98, (.85, -.48, .22)), (1.2, (.86, -.40, .30)), (1.55, (.75, -.20, -.63)), (2.0, D1), (2.3, D1)]
    return swipe(1, K, D, 2.3, [(0, (0, 0, 0)), (.52, (-.16, .16, -.17)), (.70, (-.18, .18, -.20)), (.86, (.04, -.28, -.02)), (1.02, (.12, -.20, .07)), (1.4, (.05, -.05, 0)), (2.0, (0, 0, 0))], [(0, (0, 0, 0)), (.52, (3.5, -9, -3.0)), (.70, (4.0, -11, -3.5)), (.86, (-1.0, 7, 2.0)), (1.02, (-5.0, 13, 4.5)), (1.45, (-1, 5, 1)), (2.0, (0, 0, 0))],
                 [(0, (0, 0, 0)), (.62, (6, -7, 0)), (.90, (-3, 8, 0)), (1.1, (-5, 9, 0)), (1.8, (0, 0, 0))], [(0, (0, 0, 0)), (.60, (-4, 9, 0)), (.90, (-3, -4, 0)), (1.15, (-6, 3, 0)), (1.8, (0, 0, 0))], [(2.0, .05)], dict(Right=[(0,), (.52, (-.62, -1.18, 2.30), None, None, 26), (.72, (-.66, -1.12, 2.26), None, None, 30), (.96, (-1.04, -.86, 2.66), (-.78, -.52, .20), (-.2, -.7, -.7), 6), (1.3, (-1.02, -.88, 2.60), (-.72, -.60, .05), (-.2, -.6, -.8), 10), (1.9,)], Left=[(0,), (.52, (.02, -1.30, 2.22), (-.80, -.58, -.12), (-.1, -.2, -1), 30), (.72, (-.04, -1.26, 2.18), (-.84, -.52, -.14), (-.1, -.2, -1), 34), (.92, (.88, -1.36, 3.02), (.45, -.70, .58), (.45, -.70, -.55), 4), (1.2, (1.00, -1.04, 3.18), (.45, -.45, .78), (.5, -.75, -.35), 8), (1.9,)]))


def swipe_3():
    """both front claws rise and tear down crosswise with the whole weight of the body"""
    T = 2.9; t, c = act(T, body=[(0, (0, 0, 0)), (.35, (0, .10, -.16)), (.95, (0, .34, .26)), (1.12, (0, .36, .28)), (1.27, (0, -.42, -.24)), (1.45, (0, -.40, -.27)), (1.85, (0, -.18, -.10)), (2.5, (0, 0, 0))], body_rot=[(0, (0, 0, 0)), (.35, (3, 0, 0)), (.95, (-13, 0, 0)), (1.12, (-14.5, 0, 0)), (1.27, (8, 0, 0)), (1.45, (7, 0, 0)), (1.9, (2, 0, 0)), (2.5, (0, 0, 0))],
                       spine=[(0, (0, 0, 0)), (.9, (-7, 0, 0)), (1.12, (-9, 0, 0)), (1.28, (12, 0, 0)), (1.6, (8, 0, 0)), (2.4, (0, 0, 0))], head=[(0, (0, 0, 0)), (.9, (3, 0, 0)), (1.28, (8, 0, 0)), (1.6, (4, 0, 0)), (2.4, (0, 0, 0))], abdomen=[(0, (0, 0, 0)), (.95, (16, 0, 0)), (1.12, (18, 0, 0)), (1.3, (-14, 0, 0)), (1.8, (-5, 0, 0)), (2.5, (0, 0, 0))])
    for m, k, dl in ((1, 'L1', .0), (-1, 'R1', .035)):
        q = v3(m, 1, 1); K = [(0, N1), (.35, (1.60, -1.70, .35)), (.75, (2.35, -1.70, 2.35)), (1.00, (2.30, -1.55, 3.35)), (1.14, (2.25, -1.45, 3.45)), (1.22 + dl, (1.55, -2.75, 2.10)), (1.29 + dl, (.15, -3.05, .75)), (1.36 + dl, (-.75, -2.80, .25)), (1.60, (-.80, -2.72, .22)), (1.95, (.35, -2.45, .70)), (2.25 + dl * 2, N1), (T, N1)]
        D = [(0, D1), (.75, (.72, -.10, .10)), (1.0, (.55, .05, .60)), (1.14, (.50, .10, .66)), (1.22 + dl, (.10, -.90, .20)), (1.29 + dl, (-.35, -.75, -.55)), (1.38 + dl, (-.45, -.35, -.82)), (1.65, (-.40, -.30, -.86)), (2.25 + dl * 2, D1), (T, D1)]; c['legs'][k] = dict(tip=keys(t, [(a, np.asarray(p, float) * q) for a, p in K]), dir=nrm(keys(t, [(a, np.asarray(p, float) * q) for a, p in D])))
    c['body'] = c['body'] + np.stack([0 * t, 0 * t, shake(t, 1.33, -.10) + shake(t, 2.27, -.045)], 1); c['flare'] = keys(t, [(0, 0), (.8, .5), (1.15, .7), (1.35, 1.0), (2.2, .1), (T, 0)]); inertia(c, t, 190.); c['spread'] = 10.; c['fang'] = keys(t, [(0, 0), (.9, .8), (1.2, 1.), (1.6, .3), (T, 0)]); arms(t, c, **{side: [(0,), (.35, (m * .55, -1.22, 2.30), None, None, 30), (.95, (m * 1.05, -.82, 3.34), (m * .30, -.35, .88), (m * .35, -.88, -.30), 6), (1.14, (m * 1.08, -.74, 3.40), (m * .30, -.25, .92), (m * .35, -.90, -.25), 4), (1.32, (m * .10 + .03, -1.62, 2.24), (-m * .42, -.70, -.60), (-m * .25, .10, -1), 40), (1.6, (m * .04 + .03, -1.56, 2.14), (-m * .50, -.62, -.62), (-m * .25, .10, -1), 44), (2.35,)] for side, m in (('Left', 1), ('Right', -1))}); return t, c, False


def pierce():
    """a front leg rises over the head like a spear and drives straight down"""
    T = 3.0; t, c = act(T, body=[(0, (0, 0, 0)), (.40, (.16, .12, -.10)), (1.00, (.26, .26, .16)), (1.28, (.28, .29, .19)), (1.40, (.02, -.36, -.26)), (1.55, (.03, -.34, -.28)), (2.05, (.06, -.16, -.12)), (2.30, (.12, .08, -.02)), (2.8, (0, 0, 0))], body_rot=[(0, (0, 0, 0)), (.40, (1, -4, 2)), (1.00, (-10, -7, 5)), (1.28, (-11.5, -8, 5.5)), (1.40, (9, 4, -2)), (1.56, (8, 3, -2)), (2.05, (5, 2, -1)), (2.30, (-2, -1, 1)), (2.8, (0, 0, 0))],
                       spine=[(0, (0, 0, 0)), (1.0, (-6, -5, 0)), (1.28, (-7, -6, 0)), (1.41, (11, 3, 0)), (2.0, (7, 2, 0)), (2.7, (0, 0, 0))], head=[(0, (0, 0, 0)), (1.0, (6, 6, 0)), (1.28, (8, 6, 0)), (1.42, (9, 0, 0)), (2.0, (6, 0, 0)), (2.7, (0, 0, 0))], abdomen=[(0, (0, 0, 0)), (1.2, (14, 5, 0)), (1.42, (-13, -4, 0)), (2.0, (-6, -2, 0)), (2.7, (0, 0, 0))])
    q = v3(-1, 1, 1); K = [(0, N1), (.35, (1.45, -1.55, .70)), (.75, (1.30, -1.72, 2.26)), (1.05, (1.05, -1.90, 3.42)), (1.28, (.98, -1.86, 3.56)), (1.34, (.82, -2.42, 2.55)), (1.40, (.62, -2.66, .30)), (1.43, (.60, -2.67, -.16)), (1.95, (.60, -2.67, -.17)), (2.12, (.66, -2.55, .55)), (2.35, (1.10, -2.15, 1.15)), (2.62, N1), (T, N1)]
    D = [(0, D1), (.45, (.25, .30, -.92)), (.80, (.15, .05, -.60)), (1.05, (.05, -.55, .10)), (1.28, (.02, -.50, .20)), (1.33, (-.02, -.65, -.65)), (1.39, (-.03, -.22, -.97)), (1.44, (-.03, -.16, -.98)), (1.95, (-.05, -.12, -.99)), (2.2, (.10, -.05, -.99)), (2.62, D1), (T, D1)]
    c['legs']['R1'] = dict(tip=keys(t, [(a, np.asarray(p, float) * q) for a, p in K]), dir=nrm(keys(t, [(a, np.asarray(p, float) * q) for a, p in D]))); tw = np.where((t > 1.5) & (t < 1.98), np.sin((t - 1.5) / .48 * np.pi * 4) * np.sin((t - 1.5) / .48 * np.pi), 0); c['body'] = c['body'] + np.stack([.03 * tw, 0 * t, shake(t, 1.42, -.13) + shake(t, 2.62, -.05)], 1); c['flare'] = keys(t, [(0, 0), (1.2, .4), (1.45, .9), (2.4, .1), (T, 0)]); inertia(c, t, 190.); arms(t, c, Right=[(0,), (.45, (-.80, -1.05, 2.62), None, None, 20), (1.05, (-.72, -.98, 3.52), (.05, -.30, .95), (.10, -.95, -.25), 4), (1.28, (-.70, -.92, 3.58), (.05, -.22, .97), (.10, -.97, -.20), 4), (1.42, (-.36, -1.74, 2.20), (.10, -.80, -.58), (.05, .50, -.86), 34), (2.0, (-.36, -1.66, 2.20), (.10, -.80, -.55), (.05, .45, -.88), 30), (2.6,)], Left=[(0,), (1.05, (.60, -1.06, 2.42), (-.45, -.85, .10), (-.2, -.3, -1), 22), (1.42, (.98, -.96, 2.58), (.62, -.68, .20), (.3, -.7, -.65), 6), (2.0, (.92, -1.05, 2.50), (.5, -.8, .0), (.2, -.5, -.85), 12), (2.6,)]); return t, c, False


def hold(t, a, b, r=.25): return smooth(a - r, a, t) * smooth(b + r, b, t)


def poison_breath():
    """draws in air, then breathes the poison out in a slow sweep"""
    T = 3.6; t, c = act(T, body=[(0, (0, 0, 0)), (.80, (0, .24, .10)), (1.05, (0, .26, .11)), (1.28, (0, -.30, -.16)), (2.60, (0, -.26, -.15)), (3.2, (0, 0, 0))], body_rot=[(0, (0, 0, 0)), (.80, (-6, 0, 0)), (1.05, (-7, 0, 0)), (1.28, (6, 0, 0)), (2.6, (5, 0, 0)), (3.2, (0, 0, 0))],
                       spine=[(0, (0, 0, 0)), (.85, (-11, 0, 0)), (1.05, (-12, 0, 0)), (1.28, (12, 7, 0)), (1.7, (12, 9, 0)), (2.45, (12, -9, 0)), (2.7, (10, -8, 0)), (3.3, (0, 0, 0))], chest=[(0, (0, 0, 0)), (.85, (-7, 0, 0)), (1.05, (-8, 0, 0)), (1.28, (7, 5, 0)), (2.5, (7, -5, 0)), (3.3, (0, 0, 0))], head=[(0, (0, 0, 0)), (.85, (-14, 0, 0)), (1.05, (-15, 0, 0)), (1.28, (-4, 8, 0)), (1.7, (-4, 10, 0)), (2.45, (-4, -10, 0)), (2.7, (-3, -8, 0)), (3.3, (0, 0, 0))],
                       abdomen=[(0, (0, 0, 0)), (.9, (10, 0, 0)), (1.3, (-12, 0, 0)), (2.6, (-9, 0, 0)), (3.3, (0, 0, 0))], jaw=[(0, (0, 0, 0)), (.55, (4, 0, 0)), (1.05, (3, 0, 0)), (1.24, (17, 0, 0)), (2.55, (15, 0, 0)), (2.9, (0, 0, 0)), (T, (0, 0, 0))]); q = hold(t, 1.3, 2.55, .15); c['chest'] = c['chest'] + np.stack([.8 * np.sin(t * 46), .5 * np.sin(t * 39), 0 * t], 1) * q[:, None]; c['flare'] = keys(t, [(0, 0), (1.0, .35), (1.3, 1.), (2.5, .9), (3.2, 0)]); c['wind'] = v3(0, 1, 0) * (9 * q)[:, None]; inertia(c, t, 170., .62); c['fang'] = keys(t, [(0, 0), (.8, .3), (1.05, .4), (1.24, 1.15), (2.55, 1.05), (3.0, .1), (T, 0)]) + .06 * np.sin(t * 50) * q; c['spread'] = 9.; arms(t, c, **{side: [(0,), (.85, (m * .92, -.72, 2.40), (m * .55, -.75, .35), (m * .2, -.8, -.6), 24), (1.05, (m * .96, -.66, 2.38), (m * .60, -.70, .38), (m * .2, -.8, -.6), 28), (1.28, (m * .74, -1.52, 2.34), (m * .18, -.96, .18), (-m * .55, -.05, -.84), 4), (2.55, (m * .78, -1.48, 2.38), (m * .20, -.95, .20), (-m * .55, -.05, -.84), 6), (3.25,)] for side, m in (('Left', 1), ('Right', -1))}); return t, c, False


def poison_slam():
    """gathers the poison between raised hands and slams both palms down: it spreads from the point of impact"""
    T = 3.1; t, c = act(T, body=[(0, (0, 0, 0)), (.35, (0, .06, -.10)), (.95, (0, .20, .20)), (1.22, (0, .22, .22)), (1.37, (0, -.30, -.62)), (2.0, (0, -.27, -.60)), (2.7, (0, 0, 0))], body_rot=[(0, (0, 0, 0)), (.95, (-6, 0, 0)), (1.22, (-7, 0, 0)), (1.37, (13, 0, 0)), (2.0, (12, 0, 0)), (2.7, (0, 0, 0))], spine=[(0, (0, 0, 0)), (.95, (-10, 0, 0)), (1.22, (-11, 0, 0)), (1.38, (30, 0, 0)), (2.0, (28, 0, 0)), (2.7, (0, 0, 0))], chest=[(0, (0, 0, 0)), (1.22, (-4, 0, 0)), (1.38, (13, 0, 0)), (2.0, (12, 0, 0)), (2.7, (0, 0, 0))], head=[(0, (0, 0, 0)), (.95, (-8, 0, 0)), (1.38, (-22, 0, 0)), (2.0, (-24, 0, 0)), (2.7, (0, 0, 0))], abdomen=[(0, (0, 0, 0)), (1.1, (-6, 0, 0)), (1.40, (22, 0, 0)), (2.0, (20, 0, 0)), (2.8, (0, 0, 0))], tail=[(0, (0, 0, 0)), (1.1, (-10, 0, 0)), (1.45, (38, 0, 0)), (2.0, (30, 0, 0)), (2.8, (0, 0, 0))])
    c['body'] = c['body'] + np.stack([0 * t, 0 * t, shake(t, 1.38, -.09)], 1); q = hold(t, 1.45, 2.05, .2); c['body_rot'] = c['body_rot'] + np.stack([.4 * np.sin(t * 40), 0 * t, .5 * np.sin(t * 33)], 1) * q[:, None]; c['flare'] = keys(t, [(0, 0), (1.15, .5), (1.40, 1.25), (2.0, 1.), (2.8, 0)]); inertia(c, t, 230., .66); c['spread'] = 10.; c['fang'] = keys(t, [(0, 0), (1.2, .5), (1.4, 1.), (2.1, .6), (2.8, 0)])
    arms(t, c, **{side: [(0,), (.40, (m * .24, -1.30, 2.36), (-m * .30, -.80, .45), (-m * .90, -.1, -.2), 36), (.95, (m * .20, -1.02, 3.72), (-m * .10, -.25, .95), (-m * .90, -.40, .05), 26), (1.22, (m * .20, -.94, 3.78), (-m * .10, -.18, .97), (-m * .90, -.40, .05), 22), (1.38, (m * .42, -1.66, 2.03), (-m * .12, -.92, -.10), (0, .10, -1), 2), (2.05, (m * .42, -1.63, 2.04), (-m * .12, -.92, -.10), (0, .10, -1), 3), (2.75,)] for side, m in (('Left', 1), ('Right', -1))}); return t, c, False


def poison_spray():
    """raises the great abdomen and pumps the poison out over his own back"""
    T = 3.4; pu = hold(t := ts(T), 1.25, 2.45, .2); pump = pu * np.sin((t - 1.25) * 2 * np.pi / .40); t, c = act(T, body=[(0, (0, 0, 0)), (.45, (0, .04, -.12)), (1.10, (0, -.22, -.10)), (2.45, (0, -.22, -.10)), (3.1, (0, 0, 0))], body_rot=[(0, (0, 0, 0)), (.45, (-3, 0, 0)), (1.10, (13, 0, 0)), (2.45, (13, 0, 0)), (3.1, (0, 0, 0))], spine=[(0, (0, 0, 0)), (1.1, (-7, 0, 0)), (2.45, (-7, 0, 0)), (3.1, (0, 0, 0))], head=[(0, (0, 0, 0)), (1.1, (-3, 0, 0)), (2.45, (-3, 0, 0)), (3.1, (0, 0, 0))], abdomen=[(0, (0, 0, 0)), (.45, (-10, 0, 0)), (1.12, (44, 0, 0)), (2.45, (44, 0, 0)), (3.15, (0, 0, 0))])
    c['abdomen'] = c['abdomen'] + np.stack([9 * pump, 2.5 * np.sin(t * 9) * pu, 0 * t], 1); c['body'] = c['body'] + np.stack([0 * t, -.035 * pump, .03 * pump], 1); c['flare'] = keys(t, [(0, 0), (1.2, .7), (2.4, .8), (3.1, 0)]); inertia(c, t, 170., .62); c['tail'] = np.stack([keys(t, [(0, 0), (.45, -14), (1.12, 62), (2.45, 62), (3.15, 0)]) + 12 * pump, 6 * np.sin(t * 7) * pu, 0 * t], 1); c['fang'] = keys(t, [(0, 0), (1.2, .5), (2.4, .5), (T, 0)]); arms(t, c, **{side: [(0,), (.45, (m * .60, -1.10, 2.50), None, None, 24), (1.12, (m * .86, -1.32, 2.16), (m * .35, -.90, -.25), (m * .1, -.1, -1), 4), (2.45, (m * .86, -1.32, 2.16), (m * .35, -.90, -.25), (m * .1, -.1, -1), 6), (3.1,)] for side, m in (('Left', 1), ('Right', -1))}); return t, c, False


def roar():
    """threat: the body rises, the front legs spread, the ring of smoke swells"""
    T = 3.2; t, c = act(T, body=[(0, (0, 0, 0)), (.45, (0, .06, -.20)), (.85, (0, .22, .22)), (2.05, (0, .22, .22)), (2.7, (0, 0, 0))], body_rot=[(0, (0, 0, 0)), (.45, (4, 0, 0)), (.85, (-12, 0, 0)), (2.05, (-12, 0, 0)), (2.7, (0, 0, 0))], spine=[(0, (0, 0, 0)), (.45, (9, 0, 0)), (.85, (-9, 0, 0)), (2.05, (-9, 0, 0)), (2.7, (0, 0, 0))], head=[(0, (0, 0, 0)), (.45, (9, 0, 0)), (.88, (-10, 0, 0)), (2.05, (-9, 0, 0)), (2.7, (0, 0, 0))], jaw=[(0, (0, 0, 0)), (.60, (0, 0, 0)), (.90, (18, 0, 0)), (2.0, (16, 0, 0)), (2.4, (0, 0, 0))], abdomen=[(0, (0, 0, 0)), (.9, (17, 0, 0)), (2.0, (17, 0, 0)), (2.8, (0, 0, 0))])
    q = hold(t, .95, 2.0, .15); c['body_rot'] = c['body_rot'] + np.stack([.7 * np.sin(t * 52), .4 * np.sin(t * 37), .6 * np.sin(t * 45)], 1) * q[:, None]; c['head'] = c['head'] + np.stack([1.4 * np.sin(t * 58), 1.2 * np.sin(t * 47), 0 * t], 1) * q[:, None]
    for m, k, dl in ((1, 'L1', 0.), (-1, 'R1', .07)):
        s = v3(m, 1, 1); K = [(0, N1), (.12, (N1[0], N1[1], .03)), (.45, (1.40, -1.72, .15)), (.90 + dl, (2.45, -2.35, 2.75)), (1.4, (2.52, -2.30, 2.85)), (2.0 + dl, (2.45, -2.35, 2.75)), (2.34 + dl, (N1[0] + .06, N1[1] - .02, .62)), (2.46 + dl, (N1[0], N1[1], .16)), (2.55 + dl, N1), (T, N1)]; D = [(0, D1), (.90 + dl, (.45, -.72, -.10)), (2.0 + dl, (.45, -.72, -.10)), (2.55 + dl, D1), (T, D1)]; c['legs'][k] = dict(tip=keys(t, [(a, np.asarray(p, float) * s) for a, p in K]) + np.stack([0 * t, 0 * t, .05 * np.sin(t * 9 + m)], 1) * q[:, None], dir=nrm(keys(t, [(a, np.asarray(p, float) * s) for a, p in D])))
    c['body'] = c['body'] + np.stack([0 * t, 0 * t, shake(t, 2.58, -.07)], 1); c['flare'] = keys(t, [(0, 0), (.6, .2), (.95, 1.3), (2.0, 1.2), (2.8, 0)]); inertia(c, t, 170., .6); c['fang'] = keys(t, [(0, 0), (.6, .1), (.92, 1.3), (2.0, 1.2), (2.5, 0), (T, 0)]) + .10 * np.sin(t * 48) * q; c['spread'] = 12.; arms(t, c, **{side: [(0,), (.45, (m * .30, -1.22, 2.30), (-m * .55, -.75, .10), (-m * .4, -.1, -.9), 52), (.92 + dl, (m * 1.20, -1.02, 2.98), (m * .66, -.62, .42), (m * .15, -.92, .10), 2), (2.0 + dl, (m * 1.22, -.98, 2.94), (m * .68, -.60, .40), (m * .15, -.92, .10), 4), (2.65,)] for side, m, dl in (('Left', 1, 0.), ('Right', -1, .05))}); return t, c, False


def hit():
    T = 1.1; t, c = act(T, body=[(0, (0, 0, 0)), (.10, (.06, .34, -.12)), (.22, (.05, .30, -.16)), (.70, (0, .02, -.02)), (T, (0, 0, 0))], body_rot=[(0, (0, 0, 0)), (.10, (-7, 5, 4)), (.24, (-5, 4, 3)), (.72, (0, 0, 0))], spine=[(0, (0, 0, 0)), (.10, (-13, 7, 0)), (.28, (6, -2, 0)), (.75, (0, 0, 0))], head=[(0, (0, 0, 0)), (.08, (-16, 10, 5)), (.26, (10, -3, -2)), (.75, (0, 0, 0))], abdomen=[(0, (0, 0, 0)), (.15, (12, -5, 0)), (.4, (-6, 2, 0)), (.85, (0, 0, 0))])
    c['body'] = c['body'] + np.stack([0 * t, 0 * t, shake(t, .05, -.05)], 1); inertia(c, t, 420., .6)
    arms(t, c, Left=[(0,), (.13, (.86, -1.30, 2.84), (.45, -.70, .55), (.3, -.8, -.4), 4), (.36, (.66, -1.36, 2.46), None, None, 22), (.85,)], Right=[(0,), (.10, (-.72, -1.42, 2.72), (-.30, -.80, .50), (-.3, -.8, -.4), 4), (.33, (-.56, -1.30, 2.24), None, None, 26), (.85,)]); c['fang'] = keys(t, [(0, 0), (.10, 1.), (.5, .1), (T, 0)]); c['flare'] = keys(t, [(0, 0), (.12, .8), (.6, .1), (T, 0)])
    for k, a, b in (('L1', .10, .42), ('R2', .16, .48)): q = np.clip((t - a) / (b - a), 0, 1); c['legs'][k] = dict(tip=FOOT[k] + np.stack([0 * t, .14 * np.sin(np.pi * q), .30 * np.sin(np.pi * q)], 1))
    return t, c, False


ABD, TAIL_ = -7., 92.


def death():
    """the legs give way one after another, the shell drops, then the legs curl in the way a dead spider's do"""
    T = 4.8; t, c = act(T, body=[(0, (0, 0, 0)), (.25, (.05, .32, .10)), (.80, (-.12, .12, -.22)), (1.20, (.14, .05, -.38)), (1.62, (.05, -.02, -1.20)), (1.82, (.05, -.04, -1.25)), (T, (.05, -.04, -1.25))], body_rot=[(0, (0, 0, 0)), (.25, (-9, 4, 2)), (.80, (3, -3, -6)), (1.20, (4, 2, 7)), (1.62, (5, 3, 9)), (1.90, (3, 3, 7)), (T, (3, 3, 7))], spine=[(0, (0, 0, 0)), (.25, (-14, 5, 0)), (.85, (8, -4, 0)), (1.65, (16, 4, 4)), (2.4, (34, 8, 8)), (T, (36, 8, 9))], chest=[(0, (0, 0, 0)), (1.65, (6, 0, 0)), (2.5, (17, 0, 5)), (T, (18, 0, 5))], head=[(0, (0, 0, 0)), (.22, (-18, 6, 4)), (.85, (8, -4, 0)), (1.65, (12, 4, 4)), (2.5, (27, 9, 9)), (T, (28, 9, 9))],
                       abdomen=[(0, (0, 0, 0)), (.3, (14, 0, 0)), (1.2, (6, 3, 0)), (1.58, (17, 5, 0)), (1.78, (ABD, 5, 0)), (1.98, (ABD + 4.5, 5, 0)), (2.22, (ABD, 5, 0)), (T, (ABD, 5, 0))], tail=[(0, (0, 0, 0)), (.3, (25, 0, 0)), (1.2, (20, 0, 0)), (1.6, (TAIL_ + 14, 0, 0)), (2.25, (TAIL_ + 24, 0, 0)), (2.75, (TAIL_ + 26, 0, 0)), (3.3, (TAIL_, 0, 0)), (T, (TAIL_, 0, 0))])
    c['body'] = c['body'] + np.stack([0 * t, 0 * t, shake(t, 1.66, -.06, 24, 7)], 1); inertia(c, t, 210., .75); c['play'] = smooth(1.9, .6, t); c['flare'] = keys(t, [(0, 0), (.25, .9), (1.2, .3), (2.0, -.10), (T, -.30)]); c['fang'] = keys(t, [(0, 0), (.25, 1.2), (1.5, .6), (2.6, .25), (T, .20)])
    for j, k in enumerate(('R2', 'L3', 'L1', 'R4', 'R1', 'L2', 'R3', 'L4')):
        n = FOOT[k]; o = nrm(n * (1, 1, 0)); a = .72 + .10 * j; b = 1.50 + .05 * j; hipx = SK.P[SK.ix[f'Leg{k}_Coxa']] * (1, 1, 0); spl = n + o * .30; cur = hipx + (n - hipx) * .58; e0, e1 = 2.15 + .07 * j, 3.20 + .10 * j; tip = keys(t, [(0, n), (a, n), (b, spl), (e0, spl), (e1, cur + v3(0, 0, .14)), (e1 + .3, cur + v3(0, 0, .05)), (T, cur + v3(0, 0, .05))]); st = smooth(a, a + .12, t) * smooth(b, b - .12, t); tip[:, 2] += .20 * st * np.sin(np.pi * np.clip((t - a) / (b - a), 0, 1)); q = smooth(e0, e1, t)[:, None]; w = smooth(a, b, t)[:, None]; cd = nrm((claw_dir(k, tip, None) * (1 - w) + (o * .60 + v3(0, 0, -.75)) * w) * (1 - q) + (-o * .80 + v3(0, 0, -.42)) * q); c['legs'][k] = dict(tip=tip, dir=cd)
    arms(t, c, Left=[(0,), (.25, (.88, -1.20, 3.02), (.35, -.60, .70), (.3, -.85, -.35), 6), (.85, (.62, -1.34, 2.56), None, None, 18), (1.60, (.72, -1.30, 3.02), (.40, -.85, .20), (.1, -.3, -1), 10), (2.40, (.62, -1.34, 2.70), (.15, -.95, -.25), (0, -.1, -1), 34), (T, (.62, -1.32, 2.73), (.15, -.95, -.28), (0, -.1, -1), 44)], Right=[(0,), (.25, (-.80, -1.30, 2.90), (-.30, -.65, .65), (-.3, -.85, -.35), 6), (.85, (-.52, -1.22, 2.26), None, None, 26), (1.60, (-.68, -1.36, 2.98), (-.40, -.85, .15), (-.1, -.3, -1), 10), (2.45, (-.44, -1.40, 2.70), (.10, -.96, -.22), (0, -.1, -1), 38), (T, (-.44, -1.38, 2.73), (.10, -.96, -.25), (0, -.1, -1), 48)]); return t, c, False


CLIPS = dict(Idle=idle, Walk=walk, Walk_Start=walk_start, Walk_Stop=walk_stop, Turn_Left=lambda: turning(1), Turn_Right=lambda: turning(-1), Swipe_1=swipe_1, Swipe_2=swipe_2, Swipe_3=swipe_3, Pierce=pierce, Poison_Breath=poison_breath, Poison_Slam=poison_slam, Poison_Spray=poison_spray, Roar=roar, Hit=hit, Death=death)


def bake(name): t, c, loop = CLIPS[name](); stretch.clear(); S = solve(t, c, loop); return dict(name=name, S=S, loop=loop, t=t, c=c, stretch=max(stretch.values()))
