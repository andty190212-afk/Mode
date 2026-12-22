"""every shape of the figure: skeleton, body, mane, hands, serpent, trousers, rock base.  python figure.py h part,part"""
import numpy as np, sys, time
from sdf import *
v3 = lambda *a: np.array(a, float)
rng = np.random.default_rng(7)
REG = []      # finger joints in world space, for creases
FRAMES = {}   # local frames of hands

# ------------------------------------------------------------------ skeleton (x right, y away, z up)
SR, ER, WR = v3(-1.04, 0.10, 3.60), v3(-1.85, -0.28, 3.46), v3(-1.76, -1.18, 3.12)
SL, EL, WL = v3(1.30, 0.10, 3.14), v3(1.80, -0.38, 2.22), v3(1.00, -1.40, 1.66)
HEAD_C = v3(0.02, -0.76, 3.52); HEAD_S = 0.62
HEAD_R = rotm(rx=4, ry=-4, rz=-7)          # pitch / roll / yaw
HIPR, KNR, ANR = v3(-.50, .12, 1.62), v3(-1.02, -.50, .98), v3(-1.10, -.12, .30)
HIPL, KNL, ANL = v3(.52, .12, 1.62), v3(1.02, -.34, .98), v3(1.20, .16, .30)

# ------------------------------------------------------------------ serpent path: x y z  radius  up(x y z)
SN = np.array([
 #   x      y      z     r     ux    uy    uz
 (-1.02, -.66,  4.62, .285,  .25,  .30, 1.0),
 (-0.66, -.44,  4.88, .285,  .10,  .30, 1.0),
 (-0.05, -.06,  5.10, .325,  .05,  .20, 1.0),
 ( 0.62,  .16,  5.02, .365,  .45,  .15,  .9),
 ( 1.18,  .20,  4.58, .39,   .85,  .05,  .5),
 ( 1.40,  .02,  3.98, .395, 1.0,  -.25,  .1),
 ( 1.27, -.46,  3.38, .39,   .75, -.75,  .3),
 ( 0.88, -.90,  2.88, .375,  .35, -1.0,  .30),
 ( 0.34, -1.12, 2.42, .365,  .05, -1.0,  .22),
 (-0.36, -1.10, 2.08, .355, -.25, -1.0,  .08),
 (-0.98, -.66,  1.96, .34,  -.95, -.60,  .0),
 (-1.18,  .10,  1.98, .325, -1.0,  .20,  .0),
 (-0.80,  .82,  2.04, .31,  -.60, 1.0,   .0),
 ( 0.02, 1.06,  2.04, .29,   .00, 1.0,   .0),
 ( 0.78,  .92,  1.90, .26,   .60, 1.0,   .0),
 ( 1.34,  .74,  1.62, .215,  .80,  .8,   .2),
 ( 1.74,  .80,  1.42, .165,  .30,  .5,   .8),
 ( 2.12,  .72,  1.56, .115, -.20,  .3,  1.0),
 ( 2.30,  .52,  1.92, .05,  -.80, -.1,   .5)])


def fus(m, p0, p1, r, bulge=v3(0, 0, 0), a=1.0, b=.8, up=None, k=.11, g=.0045, w=.035, belly=.45):
    """fusiform muscle from p0 to p1, swelling towards `bulge`"""
    p0, p1 = np.asarray(p0, float), np.asarray(p1, float)
    s = np.array([0, .16, .34, .52, .70, .86, 1.0])
    pr = np.array([.38, .72, .97, 1.0, .84, .58, .34])
    C = p0 + np.outer(s, p1 - p0) + np.outer(np.sin(np.pi * s ** (np.log(.5) / np.log(belly))), bulge)
    up = bulge if up is None else up
    if np.linalg.norm(up) < 1e-6: up = v3(0, 0, 1)
    m.sweep(C, r * a * pr, r * b * pr, up=up, k=k, g=g, w=w, n=19)


def torso(m):
    m.group('torso', k=.1)
    m.ell((.05, .16, 2.92), (1.02, .76, .86), rotm(ry=9), k=.2)
    m.ell((.0, .42, 3.40), (.96, .56, .54), rotm(ry=9), k=.25)             # hunched back
    m.ell((.0, -.10, 2.14), (1.0, .90, .74), k=.25)                         # belly
    m.ell((.0, .14, 1.74), (.90, .68, .52), k=.2)                           # pelvis
    # trapezius -> shoulders
    m.sweep([(-.12, .1, 3.80), (-.60, .14, 3.88), (-1.05, .14, 3.74)], [.33, .32, .30], k=.16)
    m.sweep([(.12, .1, 3.74), (.66, .12, 3.54), (1.2, .12, 3.30)], [.33, .32, .30], k=.16)
    # chest: slabs that run into the arms, with a sternum valley and a hanging lower edge
    for sx, z0, sh in ((-1, 2.98, SR), (1, 2.84, SL)):
        for i, (dz, r) in enumerate(((.20, .20), (.02, .25), (-.17, .23))):
            p0 = v3(sx * .10, -.62 + abs(dz) * .1, z0 + dz); p1 = sh + v3(-sx * .10, -.30, -.10 + dz * .35)
            fus(m, p0, p1, r, v3(sx * .03, -.17, -.02), a=1.0, b=.86, k=.14, g=.004, w=.03, belly=.36)
        m.ell((sx * .50, -.60, z0 - .27), (.40, .24, .20), rotm(ry=sx * 12), k=.14, g=.008, w=.035)
    m.sweep([(-.05, -.56, 3.32), (-.45, -.44, 3.44), (-.98, -.16, 3.70)], [.07, .075, .09], k=.09)     # clavicles
    m.sweep([(.07, -.56, 3.28), (.52, -.44, 3.30), (1.10, -.18, 3.36)], [.07, .075, .09], k=.09)
    # flank and belly rolls
    for z, r, y in ((2.46, .17, -.02), (2.20, .20, .0), (1.93, .19, .02)):
        th = np.radians(np.linspace(-150, 150, 17))
        C = np.stack([1.0 * np.sin(th) * (1 - .06 * (z < 2)), y - .86 * np.cos(th) * (1.02 if z < 2.4 else .94) + .04, z + .07 * np.cos(th * 1.3) + .02 * np.sin(3 * th)], 1)
        m.sweep(C, r * .62, r, up=C * (1, 1, 0), k=.13, g=.014, w=.035, raw=True)
    # back
    m.mirror(True)
    fus(m, (.17, .84, 3.66), (.20, .66, 1.90), .22, v3(.02, .12, 0), a=1.0, b=.7, k=.14, g=.0)                    # erectors
    fus(m, (.26, .90, 3.72), (.62, .74, 2.95), .24, v3(.05, .15, 0), a=1.1, b=.6, k=.12, g=.004)                 # scapula
    fus(m, (.10, 1.0, 3.05), (.86, .62, 3.46), .21, v3(0, .13, .02), a=1.0, b=.6, k=.10, g=.006)                 # lower trapezius
    fus(m, (.34, .80, 3.06), (1.02, .40, 3.24), .23, v3(.02, .15, 0), a=1.0, b=.7, k=.12, g=.004)                # teres / infraspinatus
    m.ell((.74, .22, 2.62), (.36, .62, .62), rotm(ry=-8), k=.22)                                       # flank filler, no slits
    m.ell((.40, .58, 2.42), (.42, .34, .55), k=.22)
    fus(m, (.98, .36, 3.10), (.46, .70, 2.10), .36, v3(.10, .09, -.05), a=1.1, b=.62, k=.20)             # lats
    fus(m, (.97, .02, 3.02), (.76, -.10, 2.36), .28, v3(.07, -.05, 0), a=1.1, b=.6, k=.20)               # serratus side
    m.mirror(False)
    m.sweep([(.0, 1.10, 3.78), (.02, 1.12, 3.30), (.02, 1.02, 2.75), (.0, .92, 2.15)], [.03, .045, .045, .03], op=SUB, k=.14)


def limb(m, name, S, E, W, ru, rf, out, k=.12):
    """upper arm + forearm built from muscle groups. out: direction the elbow points to"""
    m.group(name, k=k)
    ax = unit(E - S); af = unit(W - E); L = np.linalg.norm(E - S); Lf = np.linalg.norm(W - E)
    out = unit(out)
    n = unit(np.cross(ax, np.cross(-out, ax)))                 # flexor side
    lat = unit(np.cross(ax, n));
    if np.dot(lat, S - v3(0, .1, 3.0)) + np.dot(lat, v3(0, 0, 1)) < 0: lat = -lat
    m.sweep([S, S * .5 + E * .5, E], [ru * .98, ru * .82, ru * .78], k=.14)
    ins = S + ax * L * .66 + lat * ru * .62
    fus(m, S + (n * .52 + lat * .18 - ax * .55) * ru, ins, ru * .50, (n * .30 + lat * .34) * ru, k=.11, up=n + lat)       # deltoid heads
    fus(m, S + (lat * .55 - ax * .62) * ru, ins, ru * .52, lat * ru * .50, k=.11)
    fus(m, S + (-n * .55 + lat * .15 - ax * .50) * ru, ins, ru * .50, (-n * .34 + lat * .30) * ru, k=.11, up=lat - n)
    fus(m, S + ax * L * .16 + (n * .45 - lat * .28) * ru, E + n * ru * .34 - lat * ru * .1 + af * Lf * .06, ru * .56, n * ru * .36, k=.11)   # biceps
    fus(m, S + ax * L * .22 + (n * .40 + lat * .22) * ru, E + n * ru * .30 + lat * ru * .2 + af * Lf * .06, ru * .48, (n * .34 + lat * .18) * ru, k=.11)
    fus(m, S + ax * L * .02 - (n * .42 + lat * .34) * ru, E - n * ru * .28 - lat * ru * .15, ru * .58, (-n * .40 - lat * .18) * ru, k=.11)  # triceps
    fus(m, S + ax * L * .12 - (n * .42 - lat * .34) * ru, E - n * ru * .28 + lat * ru * .15, ru * .54, (-n * .36 + lat * .26) * ru, k=.11)
    m.ell(E + out * ru * .20, (ru * .56, ru * .56, ru * .60), k=.18)                                                        # olecranon
    # forearm
    m.sweep([E, E + (W - E) * .28, E + (W - E) * .62, W], [rf * .80, rf * .86, rf * .74, rf * .66], k=.10)
    n2 = unit(np.cross(af, np.cross(out, af))); s2 = np.cross(af, n2)
    if np.dot(s2, lat) < 0: s2 = -s2
    fus(m, E - ax * L * .30 + lat * ru * .55, E + af * Lf * .80 + s2 * rf * .42, rf * .52, (s2 * .52 - n2 * .10) * rf, k=.11, belly=.42)       # brachioradialis
    fus(m, E + (n2 * .30 + s2 * .15) * rf, W + (n2 * .30 + s2 * .15) * rf * .7, rf * .56, (n2 * .46 + s2 * .12) * rf, k=.11, belly=.34)       # extensors
    fus(m, E + (n2 * .10 - s2 * .45) * rf, W + (n2 * .05 - s2 * .36) * rf, rf * .56, (n2 * .14 - s2 * .44) * rf, k=.11, belly=.34)
    fus(m, E + (-n2 * .30 - s2 * .25) * rf, W + (-n2 * .30 - s2 * .1) * rf * .9, rf * .56, (-n2 * .42 - s2 * .18) * rf, k=.11, belly=.32)     # flexors
    fus(m, E + (-n2 * .34 + s2 * .15) * rf, W + (-n2 * .30 + s2 * .15) * rf * .9, rf * .50, (-n2 * .40 + s2 * .16) * rf, k=.11, belly=.36)


# ------------------------------------------------------------------ hands
def finger(m, name, base, d, n, lens, r, flex, k=.03, kb=.06, p=3.8, tip=1.0, g=.006):
    d = unit(d); n = unit(np.asarray(n) - np.dot(n, d) * d); lat = np.cross(d, n)
    m.group(name, k=kb, g=g, w=.03)
    pos = np.asarray(base, float); J = [pos]; D = []; N = []
    for L, f in zip(lens, flex):
        c, s = np.cos(np.radians(f)), np.sin(np.radians(f))
        d, n = c * d - s * n, s * d + c * n
        pos = pos + L * d; J.append(pos); D.append(d); N.append(n)
    rr = [r * 1.04, r, r * .95, r * .90]
    for i in range(3):
        a, b = J[i], J[i + 1]
        d, n = D[i], N[i]
        ra, rb = rr[i], rr[i + 1]
        end = b if i < 2 else b - d * rb * .55
        st = a if i else a - d * r * .25
        pts = [st, st + (end - st) * .30 - n * .03 * r, st + (end - st) * .62 - n * .03 * r, end]
        m.sweep(pts, [ra, ra * .93, rb * .93, rb], [ra * .95, ra * .90, rb * .89, rb * .94], up=n, p=p, k=k, g=.006 if i else 0, w=.022, n=9)
        m.ell((st + end) / 2 - n * ra * .42, (ra * .86, lens[i] * .42, ra * .66), frame(y=d, z=n), k=.03, p=2.6)       # pulp
        if i < 2:   # flat-topped knuckle: a slab, not a ball
            nn = unit(N[i] + N[i + 1]); dd = unit(D[i] + D[i + 1])
            m.ell(b + nn * r * .34, (rb * .92, rb * .78, rb * .72), frame(y=dd, z=nn), k=.035, p=3.0)
    d, n = D[2], N[2]
    m.ell(J[3] - d * r * .50, (rr[3] * 1.0 * tip, r * .72, rr[3] * .96), frame(y=d, z=n), p=3.8, k=.025)              # blunt tip
    m.ell(J[3] - d * r * .22 + n * rr[3] * .70, (rr[3] * .74, r * .64, rr[3] * .32), frame(y=d, z=n) @ rotm(rx=-6), p=3.4, k=.012, g=.007, w=.016)   # nail
    mm = 1 if m.only_mirror else 0
    REG.append(dict(name=name, J=[m._pt(j, mm) for j in J], D=[m._dir(d, mm) for d in D], N=[m._dir(n, mm) for n in N], r=r * m.S))
    return J


def palm(m, k=.10):
    m.group('palm', k=k)
    m.ell((.01, .50, -.01), (.56, .56, .21), p=3.0, k=.05)
    m.sweep([(0, -.25, 0), (0, .1, 0), (0, .45, .02)], [.33, .36, .46], [.29, .27, .21], up=(0, 0, 1), p=2.4, k=.10)
    m.ell((-.30, .34, -.14), (.24, .38, .20), rotm(rz=28), k=.07, g=.006, w=.03)     # thenar
    m.ell((.33, .38, -.12), (.19, .42, .17), rotm(rz=-6), k=.07, g=.006, w=.03)     # hypothenar
    for x, y, z in MCP:
        m.ell((x, y - .10, -.12), (.135, .15, .10), k=.05)                         # pads
    m.ell((.02, .55, -.34), (.17, .26, .13), op=SUB, k=.12)                        # hollow
    for x, y, z in MCP:
        m.sweep([(x * .35, .10, .19), (x * .8, .6, .20), (x, y, .14)], [.045, .05, .075], k=.08)      # tendons


MCP = [(-.41, .94, .0), (-.135, 1.02, .03), (.145, .98, .02), (.41, .86, -.03)]
FL = [(.50, .33, .30), (.55, .37, .31), (.51, .34, .30), (.41, .27, .26)]
FR = [.158, .164, .158, .142]


def hand(m, origin, F, Nd, scale, pose, left=False, name='hand'):
    """origin wrist; F finger dir; Nd dorsal dir. local: +y fingers, +z back of the hand, thumb at -x (right) """
    R = frame(y=F, z=Nd)
    m.push(R, origin, scale)
    if left: m.mirror(True); m.only_mirror = True
    FRAMES[name] = (m.M.copy(), left)
    palm(m)
    J = []
    for i in range(4):
        x, y, z = MCP[i]
        sp = np.radians(pose['spread'][i])
        J.append(finger(m, f'{name}_f{i}', (x, y, z), (np.sin(sp), np.cos(sp), pose.get('lift', 0)), (0, 0, 1), FL[i], FR[i], pose['flex'][i], g=pose.get('g', .006), kb=pose.get('kb', .06)))
    # thumb
    T = pose['thumb']
    m.group(name + '_th', k=.09)
    m.sweep([T[0], (np.array(T[0]) + T[1]) / 2, T[1]], [.18, .19, .175], k=.05)
    finger(m, name + '_t', T[1], np.array(T[2]) - T[1], pose['thumb_n'], (np.linalg.norm(np.array(T[2]) - T[1]), .34, .02), .178, (0, pose['thumb_flex'], 0), kb=.06, g=.004)
    if left: m.mirror(False); m.only_mirror = False
    m.pop()
    return J


FIST = dict(spread=(-2, 0, 1, 3), flex=[(66, 98, 62), (68, 100, 62), (70, 101, 62), (72, 102, 62)], g=.012, kb=.03,
            thumb=[(-.26, .16, -.12), (-.50, .50, -.34), (-.36, .86, -.58)], thumb_n=(-.8, .4, -.5), thumb_flex=48)
OPEN = dict(spread=(-20, -5, 10, 27), flex=[(8, 30, 28), (14, 34, 30), (18, 36, 32), (20, 38, 34)], lift=.05, g=.004,
            thumb=[(-.26, .14, -.10), (-.66, .44, -.22), (-1.00, .72, -.34)], thumb_n=(-.45, .35, .8), thumb_flex=26)


# ------------------------------------------------------------------ head
EYE_R = rotm(ry=-15)


def head(m):
    m.push(HEAD_R, HEAD_C, HEAD_S)
    m.group('head', k=.10)
    m.ell((0, .12, .15), (.86, .95, .78))
    m.ell((0, -.24, -.30), (.86, .66, .74), k=.2)
    m.ell((0, -.26, -.74), (.80, .64, .42), k=.2)
    m.ell((0, -.30, -1.04), (.68, .58, .26), k=.12, g=.02, w=.06)             # double chin
    m.ell((0, -.82, -.96), (.40, .24, .20), k=.14)                              # chin
    m.mirror(True)
    m.ell((.56, -.60, -.14), (.33, .27, .20), rotm(ry=-18), k=.16)             # cheekbone
    m.ell((.60, -.48, -.58), (.30, .32, .34), k=.16)                            # jowl
    m.mirror(False)
    m.ell((0, -.86, -.50), (.46, .22, .22), k=.14)                              # muzzle
    m.mirror(True)
    m.ell((.37, -1.06, .04), (.29, .25, .17), EYE_R, op=SUB, k=.09)            # socket
    m.ell((.38, -.755, .045), (.245, .185, .18), EYE_R, k=.04)                   # lids volume around the ball
    # brow: heavy, knitted low over the nose, flaring up and out
    m.sweep([(.0, -1.04, .06), (.13, -1.085, .10), (.33, -1.06, .225), (.56, -.92, .36), (.78, -.66, .46), (.92, -.40, .52)],
            [.09, .125, .125, .115, .085, .02], [.09, .12, .125, .11, .08, .02], k=.085, up=(0, -1, .3), n=26)
    m.sweep([(.04, -1.02, .22), (.18, -1.045, .32), (.38, -.98, .43), (.60, -.82, .55)], [.045, .07, .07, .03], k=.075, g=.014, w=.035)   # upper folds
    m.sweep([(.03, -.98, .36), (.15, -1.0, .45), (.32, -.95, .55)], [.035, .055, .03], k=.07, g=.012, w=.03)
    m.sweep([(.040, -1.19, .22), (.045, -1.20, .09), (.12, -1.15, -.015)], [.012, .022, .012], op=SUB, k=.055)                  # frown lines
    m.mirror(False)
    # nose: short, broad and flat with flared wings
    m.sweep([(0, -1.02, .02), (0, -1.09, -.08), (0, -1.14, -.19)], [.12, .135, .155], [.09, .09, .10], up=(0, -1, .3), k=.06)
    m.ell((0, -1.135, -.265), (.180, .150, .115), k=.07)
    m.sweep([(-.10, -1.155, -.035), (0, -1.185, -.055), (.10, -1.155, -.035)], [.010, .016, .010], op=SUB, k=.04)               # wrinkle across the bridge
    m.mirror(True)
    m.ell((.225, -1.03, -.285), (.150, .175, .115), rotm(rz=-20, ry=10), k=.05, g=.010, w=.03)
    m.ell((.120, -1.13, -.375), (.080, .11, .055), rotm(rz=-24), op=SUB, k=.03)
    # nasolabial fold + cheek roll
    m.sweep([(.34, -.95, -.20), (.50, -.88, -.36), (.64, -.74, -.60), (.62, -.66, -.86)], [.04, .11, .13, .06], k=.12, g=.012, w=.04)
    m.sweep([(.24, -.90, -.12), (.42, -.905, -.145), (.60, -.78, -.06)], [.03, .055, .03], k=.06)                              # eye bag
    m.mirror(False)
    # lips
    m.sweep([(-.54, -.81, -.72), (-.28, -1.00, -.605), (0, -1.075, -.575), (.28, -1.00, -.605), (.54, -.81, -.72)], [.03, .06, .075, .06, .03], k=.035)
    m.sweep([(-.54, -.78, -.79), (-.28, -1.01, -.745), (0, -1.10, -.735), (.28, -1.01, -.745), (.54, -.78, -.79)], [.04, .08, .10, .08, .04], k=.04, g=.008, w=.03)
    m.sweep([(-.70, -.68, -.86), (-.52, -.87, -.735), (-.26, -1.08, -.665), (0, -1.16, -.650), (.26, -1.08, -.665), (.52, -.87, -.735), (.70, -.68, -.86)],
            [.014, .022, .022, .022, .022, .022, .014], op=SUB, k=.028)
    m.sweep([(-.26, -1.02, -.87), (0, -1.10, -.855), (.26, -1.02, -.87)], [.012, .02, .012], op=SUB, k=.06)                     # chin crease
    # ears
    m.mirror(True)
    m.sweep([(.80, -.08, -.04), (1.02, -.02, .08), (1.32, .10, .30)], [.21, .20, .015], [.10, .06, .015], up=(.55, -.8, .0), k=.05)
    m.sweep([(.90, -.15, -.02), (1.04, -.11, .09), (1.18, -.02, .20)], [.10, .10, .01], [.06, .055, .02], up=(.55, -.8, .0), op=SUB, k=.03)
    m.mirror(False)
    # eyelid slits (single opening per eye)
    m.group('slit', op=SUB, k=.02)
    m.mirror(True)
    m.sweep([(.165, -1.0, -.035), (.26, -1.0, .020), (.37, -1.0, .055), (.48, -.96, .085), (.590, -.88, .110)], [.12] * 5, [.010, .062, .074, .058, .006], up=(-.25, 0, 1), k=.0)
    m.mirror(False)
    # neck
    m.group('neck', k=.12)
    m.ell((0, .35, -.75), (.85, .8, .62))
    # tusks
    m.group('tusks', k=.018, g=.01, w=.025)
    m.mirror(True)
    m.sweep([(.43, -.84, -.83), (.47, -.985, -.73), (.51, -1.05, -.56), (.505, -1.03, -.36)], [.08, .085, .06, .006], k=.01)
    m.mirror(False)
    m.pop()


def eyeballs():
    m = Model()
    m.push(HEAD_R, HEAD_C, HEAD_S)
    m.group('eyes', k=0)
    m.mirror(True); m.ell((.38, -.755, .045), (.225, .168, .16), EYE_R); m.mirror(False)
    m.pop()
    for g in SNAKE_EYES:
        m.push(SH_R, SH_C, SH_S)
        m.group('seyes', k=0)
        m.mirror(True); m.ell(*g); m.mirror(False)
        m.pop()
    return m


def mane(m):
    """flame-like locks growing from the brow, blown up and to one side"""
    r = np.random.default_rng(11)
    m.push(HEAD_R, HEAD_C, HEAD_S)
    m.group('manebase', k=.08)
    m.ell((0, .22, .42), (.94, .92, .80), k=.05)
    m.ell((0, .62, .10), (.84, .72, .84), k=.2)

    def lock(root, d, out, L, w, flow, wave, twist=0, p=1.02, th=.80, k=.05, fl=1.0, amp=.16):
        d = unit(d); out = unit(out - np.dot(out, d) * d); lat = np.cross(d, out)
        s = np.linspace(0, 1, 9)
        flow = np.asarray(flow, float); flow = flow - np.dot(flow, d) * d
        C = root + np.outer(s * L, d) + np.outer(L * s ** 2.1, flow) + np.outer(L * wave * np.sin(s * np.pi * 1.75 - .25), lat)
        prof = np.array([.92, 1.04, 1.04, .94, .78, .58, .38, .18, .012])
        m.sweep(C, w * prof, w * th * prof, up=out, p=p, twist=(0, twist), k=k, g=.008, w=.03, n=26, flute=(amp, fl, r.uniform(-.5, .5)))

    rows = [  # n, half-angle, base ring (rx, ry, y0, z0, zdrop), L, w, back tilt
        (9, 98, (.80, .98, .02, .40, .50), 1.62, .265, .06),
        (10, 100, (.86, .80, .14, .56, .60), 1.62, .26, .34),
        (11, 104, (.86, .56, .32, .80, .74), 1.62, .26, .75),
        (10, 108, (.84, .32, .60, .88, .92), 1.50, .26, 1.4),
        (9, 112, (.80, .10, .92, .70, 1.0), 1.36, .25, 2.6),
        (8, 100, (.64, -.05, 1.12, .30, .8), 1.20, .23, 4.5)]
    for ri, (n, ha, (rx, ry, y0, z0, zd), L, w, back) in enumerate(rows):
        m.group(f'mane{ri}', k=.05, g=.008, w=.03)
        for i in range(n):
            u = -1 + 2 * (i + (.0 if ri % 2 == 0 else .5)) / (n - (1 if ri % 2 == 0 else 0))
            u += r.uniform(-.04, .04)
            a = np.radians(u * ha)
            root = np.array([rx * np.sin(a), y0 - ry * np.cos(a * .85), z0 - zd * (1 - np.cos(a)) * .62])
            fan = a * .92
            d = np.array([np.sin(fan) * 1.0, back * .55 + .04, np.cos(fan) + .06])
            outw = np.array([np.sin(a) * .8, -np.cos(a * .8) - .2 + back * .3, .35])
            Lk = L * r.uniform(.80, 1.16) * (1.0 - .28 * abs(u) ** 2)
            flow = np.array([.26 - .30 * np.sin(fan), .04 + .05 * back, .10 + .42 * abs(np.sin(fan))]) * r.uniform(.6, 1.5)
            lock(root, d, outw, Lk, w * r.uniform(.86, 1.12), flow, r.choice([-1, -1, 1]) * r.uniform(.055, .115), twist=r.uniform(-22, 22))
            # thin companion strand
            if ri < 5:
                d2 = d + np.array([r.uniform(-.35, .35), r.uniform(-.1, .2), 0])
                off = np.array([np.cos(a), 0, -np.sin(a) * .6]) * r.uniform(-.18, .18)
                lock(root + off + unit(outw) * .03, d2, outw, Lk * r.uniform(.45, .72), w * r.uniform(.36, .52), flow * 1.4, r.choice([-1, 1]) * r.uniform(.05, .12), twist=r.uniform(-30, 30), k=.035, amp=.0)
    m.pop()


# ------------------------------------------------------------------ serpent head: +y snout, +z crest
SH_C = v3(-1.10, -.72, 4.56); SH_S = .52
SH_R = frame(y=(-.74, -.56, -.40), z=(-.30, -.10, 1.0))
SNAKE_EYES = [((.355, .50, .235), (.125, .20, .115), rotm(rx=-10, rz=-16))]


def snake_head(m):
    m.push(SH_R, SH_C, SH_S)
    m.group('shead', k=.12)
    m.ell((0, .02, .08), (.56, .74, .50))
    m.ell((0, .42, .20), (.42, .52, .26), k=.15)
    # long hooked snout
    m.sweep([(0, .30, .12), (0, .86, .13), (0, 1.32, -.04), (0, 1.66, -.42), (0, 1.80, -.92), (0, 1.74, -1.36), (0, 1.60, -1.62)],
            [.44, .36, .295, .25, .205, .135, .02], [.33, .275, .25, .225, .185, .125, .02], up=[(0, 0, 1), (0, .1, 1), (0, .5, .9), (0, 1, .4), (0, 1, 0), (0, 1, -.3), (0, 1, -.6)], p=1.85, k=.14, n=40)
    m.sweep([(0, .30, .42), (0, .86, .385), (0, 1.36, .19), (0, 1.80, -.25), (0, 1.985, -.86)], [.05, .06, .055, .045, .01], k=.08)      # keel
    m.mirror(True)
    m.ell((.40, -.12, -.26), (.24, .42, .46), rotm(rx=20), k=.10, g=.01, w=.05)        # jaw muscle
    # upper lip
    m.sweep([(.44, .04, -.20), (.42, .42, -.14), (.33, .86, -.13), (.235, 1.20, -.26), (.17, 1.44, -.52)], [.05, .075, .07, .06, .02], k=.06)
    # brow ridge running back into a horn
    m.sweep([(.13, 1.02, .22), (.27, .78, .33), (.40, .46, .42), (.50, .08, .54), (.60, -.38, .74), (.68, -.80, 1.02)], [.05, .10, .13, .125, .085, .008], k=.05, g=.006, w=.03, n=22)
    m.ell((.40, .54, .20), (.17, .27, .15), rotm(rx=-10, rz=-16), op=SUB, k=.06)       # socket
    m.ell((.345, .50, .235), (.145, .225, .135), rotm(rx=-10, rz=-16), k=.03)            # lids
    m.sweep([(.20, 1.30, .10), (.21, 1.42, .0)], [.05, .02], op=SUB, k=.03)              # nostril
    m.mirror(False)
    # lower jaw, wide open
    m.group('sjaw', k=.10)
    m.sweep([(0, -.22, -.36), (0, .10, -.74), (0, .42, -1.08), (0, .74, -1.27), (0, .96, -1.27)], [.46, .42, .33, .22, .08], [.24, .20, .16, .12, .05], up=[(0, .8, .6), (0, .8, .6), (0, .7, .75), (0, .2, 1), (0, -.2, 1)], p=2.2, k=.1, n=24)
    m.mirror(True)
    m.sweep([(.42, -.02, -.44), (.40, .22, -.74), (.32, .50, -1.0), (.20, .78, -1.14), (.06, .93, -1.17)], [.05, .065, .06, .05, .03], k=.05)
    m.mirror(False)
    # mouth hollow
    m.group('smouth', op=SUB, k=.05)
    m.sweep([(0, -.40, -.20), (0, .10, -.36), (0, .52, -.56), (0, .92, -.72)], [.18, .31, .30, .22], [.10, .20, .30, .34], up=(0, .4, 1), k=0, n=14)
    m.group('seyeslit', op=SUB, k=.015)
    m.mirror(True)
    m.sweep([(.52, .27, .265), (.50, .42, .275), (.46, .56, .255), (.40, .72, .195)], [.12] * 4, [.004, .055, .05, .004], up=(0, .15, 1), k=0)
    m.mirror(False)
    # crest of blade spikes
    r = np.random.default_rng(3)

    def spike(root, d, L, a, b, curl=.12, k=.03):
        d = unit(d); root = np.asarray(root, float)
        up = unit(np.cross(np.cross(d, (0, .25, 1)), d))
        s = np.linspace(0, 1, 7)
        C = root + np.outer(s * L, d) + np.outer(L * curl * s ** 2, up)
        pr = np.array([.70, 1.0, 1.02, .86, .60, .30, .01])
        m.sweep(C, a * pr, b * pr, up=up, p=1.2, k=k, g=.012, w=.03, n=18, flute=(.12, 1.0, 0))
    rows = [(.62, .40, (-.30, -.10, .10, .30), .55, 1.0, .80, .115, .8),
            (.36, .47, (-.40, -.20, .0, .20, .40), .80, .80, 1.02, .135, .85),
            (.04, .50, (-.50, -.30, -.10, .10, .30, .50), .95, .56, 1.20, .150, .9),
            (-.30, .44, (-.56, -.34, -.12, .12, .34, .56), 1.0, .36, 1.34, .160, .9),
            (-.62, .36, (-.52, -.27, .0, .27, .52), 1.0, .24, 1.36, .160, .7)]
    for ri, (y, z, xs, bk, upz, L, a, sp) in enumerate(rows):
        m.group(f'crest{ri}', k=.035, g=.012, w=.03)
        for x in xs:
            zz = z - .55 * x * x * 1.6
            spike((x, y + r.uniform(-.04, .04), zz - .06), (x * sp * 1.25 + r.uniform(-.05, .05), -bk, upz * (1 - .5 * abs(x))), L * r.uniform(.88, 1.12), a * r.uniform(.9, 1.1), a * .52)
    m.group('cheekfins', k=.035, g=.012, w=.03)
    m.mirror(True)
    spike((.50, -.22, .10), (.55, -1, .12), 1.0, .14, .07)
    spike((.52, -.30, -.14), (.52, -1, -.12), .92, .13, .065)
    spike((.46, -.36, -.38), (.42, -1, -.36), .80, .12, .06)
    m.mirror(False)
    m.pop()


def snake_teeth():
    """returns (teeth+tongue models)"""
    t = Model(); t.push(SH_R, SH_C, SH_S); t.group('teeth', k=0); t.mirror(True)
    def tooth(p, d, L, r, curl=(0, -.25, 0)):
        p = np.asarray(p, float); d = unit(d); s = np.linspace(0, 1, 5)[:, None]
        t.sweep(p + s * L * d + s ** 2 * L * np.asarray(curl), r * np.array([1, .92, .72, .42, .03]), k=0, n=11)
    up = catmull([(.40, .20, -.17), (.385, .46, -.155), (.32, .86, -.15), (.225, 1.20, -.30)], 40)
    for u, L, r in ((.06, .13, .040), (.22, .16, .046), (.38, .18, .050), (.54, .22, .054), (.72, .40, .072), (.88, .20, .05)):
        tooth(up[int(u * 39)], (-.05, -.05, -1), L, r)
    lo = catmull([(.385, .16, -.70), (.33, .44, -.96), (.21, .72, -1.11), (.09, .88, -1.14)], 40)
    for u, L, r in ((.05, .12, .040), (.25, .15, .046), (.45, .18, .050), (.66, .22, .054), (.86, .44, .074)):
        tooth(lo[int(u * 39)], (.02, .45, .9), L, r, (0, -.35, 0))
    t.mirror(False); t.pop()
    g = Model(); g.push(SH_R, SH_C, SH_S); g.group('tongue', k=.03)
    g.sweep([(0, -.10, -.42), (0, .22, -.62), (0, .52, -.80), (0, .82, -.84), (0, 1.06, -.98)], [.15, .17, .15, .10, .045], [.07, .07, .06, .045, .02], up=(0, .5, 1), p=2.3, k=.02, flute=(-.35, 2, 0))
    g.mirror(True); g.sweep([(.015, 1.00, -.94), (.07, 1.18, -1.08), (.13, 1.28, -1.28)], [.035, .026, .004], [.02, .015, .004], k=.02); g.mirror(False)
    g.pop()
    return t, g


def feet(m):
    for nm, K, A, yaw in (('fr', KNR, ANR, -24), ('fl', KNL, ANL, 26)):
        m.group(nm, k=.08)
        m.sweep([K, K * .5 + A * .5 + v3(0, .05, 0), A], [.34, .33, .27], k=.1)
        m.push(rotm(rz=yaw), (A[0], A[1], 0), 1.0)
        sg = 1 if nm == 'fl' else -1
        m.sweep([(0, .22, .20), (0, -.10, .26), (.02 * sg, -.50, .17), (.03 * sg, -.78, .12)], [.24, .27, .34, .34], [.20, .26, .17, .11], up=(0, 0, 1), k=.12)
        m.ell((0, .24, .17), (.24, .22, .18), k=.1)
        m.ell((.20, .02, .30), (.10, .12, .10), k=.08); m.ell((-.20, .02, .32), (.10, .12, .10), k=.08)
        tx = [-.27, -.09, .08, .23, .35]; tr = [.135, .105, .10, .095, .085]; ty = [-.86, -.90, -.86, -.78, -.68]
        for i in range(5):
            x = tx[i] * sg; q = tr[i]
            m.group(f'{nm}_t{i}', k=.04, g=.006, w=.03)
            b = v3(x, ty[i] + .16, .12); t = v3(x * 1.10, ty[i] - .20, .085)
            m.sweep([b, b * .5 + t * .5 + v3(0, 0, .035), t], [q, q * 1.0, q * .98], [q * .95, q * .92, q * .80], up=(0, 0, 1), p=2.6, k=.03, n=9)
            m.ell(t + v3(0, -.02, q * .55), (q * .72, q * .75, q * .34), rotm(rx=14), p=2.8, k=.012, g=.006, w=.015)
        m.pop()


def snake_curve(n=150):
    X = catmull(SN, n)
    return X


def dent(m):
    """flesh squeezed by the coil"""
    X = snake_curve(110)
    s = slice(38, 104)
    m.group('dent', op=SUB, k=.16)
    m.sweep(X[s, :3], X[s, 3] * .97, up=X[s, 4:7], raw=True, k=0)


def giant():
    REG.clear()
    m = Model()
    torso(m)
    limb(m, 'armR', SR, ER, WR, .46, .42, (-.6, .3, .7))
    limb(m, 'armL', SL, EL, WL, .52, .50, (1, .5, -.2))
    dent(m)
    head(m); mane(m)
    hand(m, WR, (.10, -.92, -.38), (-.95, -.16, .10), .80, FIST, name='fist')
    feet(m)
    hand(m, WL, (-.52, -.34, .80), (.16, .92, .42), .78, OPEN, left=True, name='open')
    return m


def leg_axis(sx):
    H, K, A = (HIPR, KNR, ANR) if sx < 0 else (HIPL, KNL, ANL)
    B = K * .36 + A * .64
    return H, K, A, B


def pants():
    m = Model(); r = np.random.default_rng(12)
    m.group('p', k=.05)
    m.ell((0, .13, 1.74), (.99, .78, .50), k=.1)
    for sx in (-1, 1):
        H, K, A, B = leg_axis(sx)
        m.sweep([H, H * .5 + K * .5, K + v3(0, .03, 0), K * .55 + B * .45, B], [.60, .555, .455, .435, .455], k=.12)
        m.ell(K + v3(0, -.20, .02), (.25, .22, .26), k=.12)
        m.sweep([B + (K - A) * .16, B + (K - A) * .06, B - (K - A) * .02], [.44, .505, .48], k=.05)      # loose cuff
    m.group('cut', op=SUB, k=.015)
    for sx in (-1, 1):
        H, K, A, B = leg_axis(sx); ax = unit(A - K); u = unit(np.cross(ax, (0, 1, .1))); w = np.cross(ax, u)
        m.sweep([B + ax * .45, B + ax * .10, B - ax * .22, B - ax * .34], [.62, .455, .40, .28], k=.02)
        m.ell(B + ax * .36, (.75, .75, .30), frame(x=u, z=ax), k=.02)
        for i in range(13):                                                                           # torn hem
            t = 2 * np.pi * (i + r.uniform(-.3, .3)) / 13; q = np.cos(t) * u + np.sin(t) * w; L = r.uniform(.07, .24)
            m.sweep([B + ax * .14 + q * .50, B + ax * (.08 - L * .5) + q * .50, B + ax * (.08 - L) + q * .50], [.085, .045, .004], [.12, .12, .12], up=q, p=1.3, k=.012)
    return m


def base():
    """broken rock outcrop"""
    m = Model(); r = np.random.default_rng(19)
    def rock(i, c, s, flat=1.0, top=None, k=.03, ncut=10, near=.62, far=.92):
        c = np.asarray(c, float); s = np.asarray(s, float) * np.ones(3); R = s.max() * 1.25
        m.group(f'rock{i}', k=k, g=.012, w=.03)
        m.ell(c, s * 1.12, rotm(rz=r.uniform(0, 360)), p=2.6, k=.01)
        for j in range(ncut):
            n = unit(r.normal(size=3) * (1, 1, flat)); m.plane(n, c + n * s * r.uniform(near, far), (*c, R), k=.018)
        if top is not None: m.plane(unit(v3(r.uniform(-.07, .07), r.uniform(-.07, .07), 1)), (c[0], c[1], top), (*c, R), k=.018)
    rock(0, (.02, -.10, -.42), (2.05, 1.60, .50), .3, .0, ncut=12)
    n = 1
    for i in range(17):
        t = 2 * np.pi * (i + r.uniform(-.25, .25)) / 17; q = r.uniform(.86, 1.06); s = r.uniform(.34, .62)
        rock(n, (2.0 * np.cos(t) * q, -.10 + 1.60 * np.sin(t) * q, -.44 + r.uniform(-.05, .16)), (s, s * r.uniform(.7, 1), s * r.uniform(.55, .95)), .7, r.uniform(-.12, .10) if r.random() < .5 else None); n += 1
    for c, s in (((-2.15, .75, .02), (.42, .36, .55)), ((2.05, .95, .10), (.44, .40, .72)), ((1.55, 1.35, .0), (.36, .34, .46)), ((-1.45, 1.25, .02), (.40, .34, .50)), ((2.30, -.35, -.10), (.34, .30, .34)), ((-2.30, -.40, -.12), (.32, .34, .32))):
        rock(n, c, s, .8); n += 1
    m.group('floor', op=INT, k=.03); m.plane((0, 0, -1), (0, 0, -.62), (0, 0, 0, 9), op=UNI)
    return m


def thorns(m, X, avoid=None):
    """overlapping leaf blades along the coil, pointing to the tail"""
    r = np.random.default_rng(5)
    P = X[:, :3]; T = tangents(P); U = X[:, 4:7]
    B = U - (U * T).sum(1)[:, None] * T; B /= np.linalg.norm(B, axis=1)[:, None]
    Nn = np.cross(T, B)
    arc = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=1))])
    total = arc[-1]; s = .46; ring = 0; items = []
    while s < total - .10:
        angs = (0, 66, -66) if ring % 2 == 0 else (33, -33, 100, -100)
        for th in angs:
            ss = s + r.uniform(-.04, .04)
            q = lambda A: np.array([np.interp(ss, arc, A[:, i]) for i in range(3)])
            c, t, bb, nn = q(P), unit(q(T)), unit(q(B)), unit(q(Nn))
            rad = np.interp(ss, arc, X[:, 3])
            a = np.radians(th + r.uniform(-7, 7)); rd = np.cos(a) * bb + np.sin(a) * nn
            size = np.clip(rad / .37, .35, 1.1) * r.uniform(.84, 1.16) * (1.0 if abs(th) < 70 else .8)
            L = .88 * size; w = .120 * size
            al = np.radians(r.uniform(16, 27))
            d = np.cos(al) * t + np.sin(al) * rd
            root = c + rd * (rad - .035 * size)
            items.append((root, d, rd, L, w))
        s += .43 * np.clip(np.interp(s, arc, X[:, 3]) / .37, .45, 1.1); ring += 1
    if avoid is not None:
        test = np.array([[i[0] + i[1] * i[3] * f + i[2] * .02 for f in (.35, .7, 1.0)] for i in items])
        dist = eval_points(test.reshape(-1, 3), avoid).reshape(-1, 3)
        hf = HEAD_R @ v3(0, -1, 0); c = HEAD_C + hf * .62 - v3(0, 0, .10); Q = HEAD_R
        def clear(i):                                           # keep the face open
            t = np.array([i[0] + i[1] * i[3] * q for q in np.linspace(.2, 1, 6)]); e = ((t - c) @ Q) / (.60, .75, .66)
            return (np.linalg.norm(e, axis=1) > 1).all()
        items = [i for i, dd in zip(items, dist) if dd.min() > .015 and clear(i)]
    m.group('thorns', k=.022, g=.010, w=.02)
    for root, d, rd, L, w in items:
        s = np.linspace(0, 1, 8)
        C = root + np.outer(s * L, d) + np.outer(L * .10 * s ** 2.2, rd)
        pr = np.array([.42, .86, 1.0, .92, .72, .46, .21, .008])
        m.sweep(C, w * pr, w * .72 * pr, up=rd, p=1.04, k=.012, g=.0, n=22, flute=(.13, 2.0, 0))
    print('thorns', len(items))


def snake(avoid=None):
    m = Model()
    X = snake_curve(150)
    m.group('sbody', k=.05)
    m.sweep(X[:, :3], X[:, 3], up=X[:, 4:7], raw=True)
    snake_head(m)
    if avoid is None:
        g = Model(); torso(g); limb(g, 'armR', SR, ER, WR, .46, .42, (-.6, .3, .7)); limb(g, 'armL', SL, EL, WL, .52, .50, (1, .5, -.2)); avoid = g.compile()
    thorns(m, X, avoid)
    return m


def save(name, V, F, N, **kw):
    np.savez(f'{name}.npz', V=V.astype(np.float32), F=F, N=N.astype(np.float32), **kw)


if __name__ == '__main__':
    h = float(sys.argv[1]) if len(sys.argv) > 1 else .025
    what = sys.argv[2].split(',') if len(sys.argv) > 2 else ['giant', 'pants', 'snake', 'eyes', 'teeth']
    for w in what:
        if w == 'teeth':
            t, g = snake_teeth(); save('teeth', *t.mesh(h * .4)); save('mouth_tongue', *g.mesh(h * .5)); continue
        mm = {'giant': giant, 'pants': pants, 'snake': snake, 'eyes': eyeballs, 'base': base}[w]()
        save(w, *mm.mesh(h if w != 'eyes' else h * .5))
