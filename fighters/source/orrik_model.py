"""Orrik the Apothecary, spider form. An original creature: bone shell, beaked mask, quill mane, a cage of ribs around amber venom.
every part is its own sculpt. x = his left, -y = forward, z = up"""
import numpy as np, time, pickle, sys
from sdf import *
import human, topo as tp
v3 = lambda *a: np.array(a, float)
rad = np.radians

# ------------------------------------------------------------------ legs (leg space: x away from the body, z up)
KNEE, ANK, TIP, COXA = v3(.78, 0, .72), v3(1.30, 0, -.63), v3(1.502, 0, -1.698), v3(-.26, 0, -.15)
AZ = [-56., -19., 13., 46.]; LS = [1.06, .98, 1.0, 1.08]
HIP = [v3(.36, -.52, 1.698 * LS[0]), v3(.47, -.16, 1.698 * LS[1]), v3(.47, .22, 1.698 * LS[2]), v3(.38, .58, 1.698 * LS[3])]
LEGS = [(s, i) for i in range(4) for s in 'LR']


def leg_frame(sd, i):
    c, q = np.cos(rad(AZ[i])), np.sin(rad(AZ[i])); R = np.array([[c, -q, 0], [q, c, 0], [0, 0, 1]]); m = v3(1 if sd == 'L' else -1, 1, 1); return lambda p: (np.asarray(p, float) * LS[i] @ R.T + HIP[i]) * m, lambda n: (np.asarray(n, float) @ R.T) * m


def axis(P, Q, u=None):
    """frame of a segment: at(t, h, s) = along, dorsal, sideways"""
    d = unit(Q - P); u = v3(-d[2], 0, d[0]) if u is None else unit(np.asarray(u, float) - d * np.dot(u, d)); u = u if u[2] + .3 * u[0] > 0 else -u; s = np.cross(d, u); return d, u, lambda t, h=0., y=0.: P + (Q - P) * t + u * h + s * y


def bands(m, ax, L, tag, low=-.04, slant=.35, p=2.2, g=.008, keel=.30, chips=2, seed=0):
    """overlapping shell plates: waisted, flared towards a cut and chipped lip, with a keel along the back"""
    d, u, at = ax; sd = np.cross(d, u); rg = np.random.default_rng(seed + len(L))
    for i, (t0, t1, w, h) in enumerate(L):
        c = at((t0 + t1) / 2); R = np.linalg.norm(at(t1) - at(t0)) + max(w, h) * 1.6; m.group(f'{tag}{i}', k=.006, g=g, w=.012); e = .10 * (t1 - t0) + .04; tm = (t0 + t1) / 2
        m.sweep([at(t0 - e, -.004), at(t0 + .02, .010), at(tm - .1 * (t1 - t0), .012), at(tm + .25 * (t1 - t0), .018), at(t1 - .01, .030), at(t1 + e, .040)], np.array([.80, .95, .90, .93, 1.06, 1.12]) * w, np.array([.80, .95, .90, .92, 1.03, 1.08]) * h, up=u, p=p, k=.004, n=48)
        if keel: m.sweep([at(t0 - e, h * .80), at(tm, h * .86), at(t1 + e, h * 1.02)], np.array([.20, .16, .24]) * w, np.array([.24, .30, .34]) * h * keel / .30, up=u, k=.05, n=30)
        m.plane(d + u * slant, at(t1), (*c, R), k=.012); m.plane(-d - u * .2, at(t0), (*c, R), k=.012); m.plane(-u, at(tm, low), (*c, R), k=.014)
        for j in range(chips):
            a = rad(rg.uniform(15, 165)); q = sd * np.cos(a) * w * 1.04 + u * np.sin(a) * h * 1.06; x = at(t1 - slant * np.sin(a) * h / np.linalg.norm(at(1) - at(0)), .022) + q; m.ell(x + d * .006, (rg.uniform(.012, .024), rg.uniform(.016, .030), .05), frame(x=d, z=q), op=SUB, k=.008)


def spine_(m, b, u, d, l, r, lean=.5, k=.02, flat=1.): m.sweep([b - u * r * .8, b + u * l * .42 + d * l * lean * .28, b + u * l * .80 + d * l * lean * .80, b + u * l + d * l * lean * 1.25], [r, r * .72, r * .34, .003], np.array([r, r * .72, r * .34, .003]) * flat, up=d, k=k, n=13)


def femur_model():
    m = Model(); ax = d, u, at = axis(v3(0, 0, 0), KNEE); m.group('core', k=.02); m.sweep([at(-.05), at(.08), at(.40), at(.72), at(.86)], [.074, .088, .080, .064, .052], [.080, .098, .108, .080, .060], up=u, p=2.2, n=40)
    bands(m, ax, [(.03, .50, .124, .150), (.40, .90, .108, .126)], 'plate', seed=3); m.group('fork', k=.03)
    for q in (1, -1): m.sweep([at(.66, .005, .066 * q), at(.82, .012, .086 * q), at(.95, .010, .096 * q), at(1.06, .004, .090 * q)], [.024, .026, .024, .012], [.070, .074, .082, .050], up=u, p=2.4, n=30)
    m.group('fins', k=.02)
    for t, l, r in ((.20, .10, .034), (.47, .16, .038), (.72, .20, .036)): spine_(m, at(t, .165 - .03 * t), u, d, l, r, .9)
    m.group('thorn', k=.03); m.sweep([at(.74, .080), at(.90, .118), at(1.06, .185), at(1.18, .33)], [.066, .056, .032, .003], [.050, .046, .030, .003], up=u, p=2.2, n=30); return m


def tibia_model():
    m = Model(); ax = d, u, at = axis(KNEE, ANK); m.group('core', k=.02); m.sweep([at(-.01), at(.07), at(.20), at(.44), at(.78), at(.90)], [.048, .048, .060, .064, .050, .042], [.070, .066, .070, .078, .056, .046], up=u, p=2.2, n=46); m.group('condyle', k=.03, g=.008, w=.012); m.ell(KNEE, (.104, .058, .104), k=.02); m.sweep([at(.02, .045), at(.09, .078), at(.17, .098)], [.034, .045, .050], [.030, .034, .026], up=u, k=.03)
    bands(m, ax, [(.095, .46, .096, .114), (.37, .71, .088, .099), (.63, .905, .076, .083)], 'plate', seed=8); m.group('fork', k=.02)
    for q in (1, -1): m.sweep([at(.80, 0, .046 * q), at(.92, .0, .060 * q), at(1.03, .0, .060 * q)], [.016, .018, .010], [.050, .052, .034], up=u, p=2.4, n=24)
    m.group('comb', k=.012)
    for i, t in enumerate(np.linspace(.24, .80, 6)): spine_(m, at(t, -.086 + .03 * t), -u, d, .105 - .010 * i, .021, .55, .012)
    return m


def claw_model():
    m = Model(); d, u, at = axis(ANK, TIP); m.group('knob', k=.02); m.ell(ANK, (.062, .040, .062)); m.group('blade', k=.025); m.sweep([at(.0, 0), at(.10, .012), at(.34, .055), at(.62, .058), at(.86, .024), at(1., 0)], [.050, .062, .050, .034, .016, .003], [.056, .078, .070, .046, .021, .003], up=u, p=2.0, n=40)
    m.group('collar', k=.006, g=.008, w=.01); m.sweep([at(.02), at(.10), at(.18, .012), at(.26, .03)], [.072, .082, .088, .086], [.082, .102, .110, .106], up=u, p=2.4); m.plane(d - u * .5, at(.19), (*at(.1), .4), k=.010); m.plane(-d, at(.03), (*at(.1), .4), k=.010)
    m.group('hook', k=.025); m.sweep([at(.24, -.03), at(.34, -.10), at(.48, -.135), at(.60, -.115)], [.032, .026, .015, .003], up=(0, 1, 0)); return m


def joint_model():
    """soft dark membranes inside the joints"""
    m = Model(); a1 = axis(v3(0, 0, 0), KNEE)[2]; a2 = axis(KNEE, ANK)[2]; a3 = axis(ANK, TIP)[2]
    m.group('hip', k=.03); m.sweep([COXA, COXA * .5, a1(0.), a1(.08)], [.120, .128, .112, .100], up=(0, 1, 0)); m.group('knee', k=.01); m.sweep([a1(.78), a1(.92), KNEE, a2(.05), a2(.12)], [.052, .056, .060, .054, .048], [.052, .070, .080, .070, .052], up=(1, 0, .4)); m.group('ankle', k=.01); m.sweep([a2(.86), a2(.95), ANK, a3(.05), a3(.10)], [.038, .034, .032, .034, .038], [.042, .046, .048, .046, .044], up=(1, 0, .2)); return m


# ------------------------------------------------------------------ the shield the legs hang from
def thorax_model():
    m = Model(); m.group('core', k=.08); m.sweep([(0, -.98, 1.84), (0, -.72, 1.82), (0, -.28, 1.76), (0, .24, 1.74), (0, .66, 1.79), (0, .94, 1.86)], [.13, .31, .43, .43, .31, .10], [.12, .22, .27, .27, .22, .10], p=2.4); ax = axis(v3(0, -.96, 1.80), v3(0, .95, 1.83), (0, 0, 1))
    bands(m, ax, [(.00, .26, .335, .265), (.19, .50, .460, .325), (.43, .75, .465, .330), (.68, .99, .335, .275)], 'shield', low=.0, slant=.8, p=2.4, g=.012); m.group('keel', k=.03); m.sweep([(0, -.90, 2.02), (0, -.40, 2.115), (0, .20, 2.135), (0, .72, 2.06), (0, .98, 1.94)], [.045, .060, .060, .045, .02], [.05, .06, .06, .05, .02], p=2.)
    m.mirror(); m.group('flange', k=.035)
    for a in (-37., -3., 30., 70.): o = v3(np.cos(rad(a)), np.sin(rad(a)), 0); b = v3(np.cos(rad(a)) * .36, np.sin(rad(a)) * .62 + .02, 1.87); m.sweep([b - o * .10, b + o * .07, b + o * .13 + v3(0, 0, .010), b + o * .20 + v3(0, 0, .03)], [.120, .115, .066, .004], [.052, .044, .026, .004], up=(0, 0, 1), p=2.2)
    m.group('belly', k=.02, g=.012, w=.02)
    for i in range(4): y = -.52 + .34 * i; m.sweep([(.02, y - .05, 1.505), (.16, y, 1.515), (.29, y + .06, 1.585)], [.13, .12, .05], [.045, .042, .02], up=(0, 0, 1))
    return m


# ------------------------------------------------------------------ abdomen: ribs around the venom
AXC = v3([0, .84, 1.88], [0, 1.20, 2.06], [0, 1.85, 2.24], [0, 2.50, 2.16], [0, 3.00, 1.84], [0, 3.24, 1.46], [0, 3.28, 1.14]); RS = np.array([.10, .36, .60, .56, .35, .16, .04]); AX = catmull(np.column_stack([AXC, RS]), 400); AT = tangents(AX[:, :3])


def ab(t, phi=None, r=1.0, add=0.):
    """point on the abdomen: t along its axis 0..1, phi around it (0 = his left, 90 = back)"""
    i = np.clip(t, 0, 1) * 399; p = np.array([np.interp(i, np.arange(400), AX[:, k]) for k in range(4)]); T = unit(np.array([np.interp(i, np.arange(400), AT[:, k]) for k in range(3)])); n = np.cross(v3(1, 0, 0), T); n = n if n[2] > 0 or abs(T[2]) > .8 else -n
    if phi is None: return p[:3], T, n, p[3]
    q = v3(1, 0, 0) * np.cos(rad(phi)) + n * np.sin(rad(phi)); return p[:3] + q * (p[3] * r + add), T, q, p[3]


def sac_model():
    m = Model(); m.group('sac', k=.08); m.sweep(AXC, RS * .90, RS * .88, up=(0, 0, 1) if False else (1, 0, 0), p=2.); m.mirror()
    for t, w in ((.20, .9), (.34, 1.), (.48, 1.), (.61, .95), (.73, .8)):
        for ph in (-68, -22, 24, 66): c, T, q, R = ab(t, ph, .56); m.ell(c, v3(.34 * w, .43, .40) * R, frame(x=T, z=q), k=.05, g=.022, w=.03)
    return m


def cage_model():
    m = Model(); ts = np.linspace(.06, .90, 12); C = [ab(t, 90, 1.02, .030)[0] for t in ts]; m.group('spine', k=.03); m.sweep(C, np.linspace(.055, .035, 12), up=(1, 0, 0), n=80); m.group('vertebrae', k=.018, g=.006, w=.012)
    for i, t in enumerate(ts):
        p, T, q, R = ab(t, 90, 1.02, .050); s = .72 + .9 * R - .25 * (i > 9); m.sweep([p - T * .085 * s, p + T * .02 * s + q * .012, p + T * .10 * s + q * .03], np.array([.055, .105, .070]) * s, np.array([.030, .046, .026]) * s, up=q, p=2.5, k=.01); m.sweep([p, p + q * .10 * s + T * .05 * s, p + q * .19 * s + T * .14 * s, p + q * .24 * s + T * .25 * s], np.array([.030, .024, .014, .003]) * s, np.array([.070, .050, .026, .003]) * s, up=T, k=.02)
    m.mirror(); m.group('ribs', k=.03)
    for i, t in enumerate(np.linspace(.13, .80, 9)):
        P, U = [], []
        for ph in (90, 62, 30, -4, -36, -62): p, T, q, R = ab(min(t + .030 * (1 - np.sin(rad(ph))), 1), ph, 1.06, .022); P.append(p); U.append(q)
        s = .62 + .75 * ab(t)[3]; m.sweep(P, np.array([.050, .052, .046, .038, .027, .004]) * s, np.array([.034, .032, .028, .024, .017, .004]) * s, up=np.array(U), p=2.3, n=36)
    m.mirror(False); m.group('waist', k=.03); m.sweep([(0, .74, 1.82), (0, .92, 1.91), (0, 1.08, 2.00)], [.15, .12, .17], p=2.2); m.group('tail', k=.03); m.sweep([(0, 3.10, 1.70), (0, 3.28, 1.42), (0, 3.34, 1.12), (0, 3.27, .82), (0, 3.06, .58)], [.150, .115, .078, .042, .004], up=(1, 0, 0), p=2.2)
    d, u, at = axis(v3(0, 3.20, 1.60), v3(0, 3.34, 1.05), (0, 1, .2)); bands(m, (d, u, at), [(-.05, .38, .150, .150), (.30, .72, .118, .118), (.64, 1.02, .088, .088)], 'tailring', low=-.5, slant=.15); return m


# ------------------------------------------------------------------ the man that is left
SHO, ELB, WRI = v3(.33, -.72, 2.74), v3(1.01, -.72, 2.74), v3(1.69, -.72, 2.74); HAND_L = .50
CP = v3([0, -.58, 1.90], [0, -.63, 2.14], [0, -.68, 2.40], [0, -.71, 2.63], [0, -.74, 2.81], [0, -.79, 2.94])


def chest_model():
    m = Model(); m.group('chest', k=.05); m.sweep(np.vstack([CP, [0, -.88, 3.10]]), [.235, .160, .205, .262, .225, .088, .080], [.190, .130, .160, .180, .150, .086, .082], up=(0, -1, 0), p=2.3); m.mirror(); m.group('ribs', k=.02)
    for i in range(6): z = 2.30 + .075 * i; w = .185 + .013 * i; m.sweep([(.012, -.845 - .010 * i, z - .045), (w * .55, -.838 - .010 * i, z), (w * .98, -.765 - .006 * i, z + .035), (w * 1.10, -.66, z + .05)], [.016, .019, .017, .008], up=(0, -1, 0), k=.015)
    return m


def coat_model():
    m = Model(); a = np.array([.318, .222, .250, .322, .285, .150]); b = np.array([.262, .186, .204, .232, .198, .142]); m.group('coat', k=.02); m.sweep(CP, a, b, up=(0, -1, 0), p=2.3); m.sweep(CP + v3(0, 0, 0), a - .030, b - .030, up=(0, -1, 0), p=2.3, op=SUB, k=.008)
    m.sweep([(0, -1.03, 3.02), (0, -1.02, 2.66), (0, -.99, 2.30), (0, -.97, 1.92)], [.170, .118, .052, .030], [.24, .22, .20, .20], up=(0, -1, 0), op=SUB, k=.012); m.plane((0, 0, -1), (0, 0, 1.93), (0, -.7, 2.4, 1.2), k=.01); m.mirror(); m.group('lapel', k=.012, g=.006, w=.01)
    m.sweep([(.052, -.868, 2.02), (.070, -.872, 2.26), (.125, -.905, 2.52), (.185, -.900, 2.74), (.190, -.84, 2.92)], [.030, .038, .056, .060, .036], [.013, .014, .016, .016, .013], up=(0, -1, 0), p=2.6); m.group('fold', k=.03)
    for z, s in ((2.14, 1.), (2.25, .8), (2.36, .95)): m.sweep([(.20 * s + .04, -.80, z), (.245, -.66, z + .035), (.215, -.50, z + .02), (.10, -.43, z - .02)], [.010, .016, .015, .006], up=(0, 0, 1), k=.03)
    return m


def collar_model():
    """tall torn collar standing open around the neck"""
    m = Model(); P, U, h = [], [], []; m.group('collar', k=.01)
    for ph in np.linspace(-148, 148, 17): q = v3(np.sin(rad(ph)), np.cos(rad(ph)), 0); k = (1 + np.cos(rad(ph))) / 2; P.append(v3(0, -.80, 3.055 + .05 * k) + q * (.235, .200, 0) + q * .02); U.append(unit(v3(0, 0, 1) + q * (.42 + .15 * k))); h.append(.105 + .125 * k)
    m.sweep(P, .0165, h, up=np.array(U), p=3.0, n=150); m.mirror()
    for ph in (28, 66, 104): q = v3(np.sin(rad(ph)), np.cos(rad(ph)), 0); k = (1 + np.cos(rad(ph))) / 2; c = v3(0, -.80, 3.055 + .05 * k) + q * (.255, .220, 0) + unit(v3(0, 0, 1) + q * .5) * (.115 + .125 * k); m.cone(c + v3(0, 0, .06) + q * .03, c - v3(0, 0, .075) - q * .03, .050, .006, op=SUB, k=.018)
    return m


STRIP = [(168, (.15, -1.10), .15, .96, .02), (128, (.62, -.40), .125, 1.0, .0), (93, (.66, .04), .12, 1.08, .0), (62, (.60, .47), .12, 1.0, .0), (20, (.26, 1.02), .15, .80, .0)]


def strip_curve(j, n=60):
    """centre line of a torn coat skirt: over the shield, then hanging between two legs"""
    ph, e, w, l, f = STRIP[j]; q = v3(np.sin(rad(ph)), np.cos(rad(ph)), 0); o = v3(0, -.60, 0) + q * (.268, .222, 0); e = v3(*e, 0); m = (o + e) / 2; z = 2.12 if j else 2.10; out = unit(e - o); P = [o + v3(0, 0, 2.03), m + v3(0, 0, z), e + v3(0, 0, 2.00), e + out * .070 + v3(0, 0, 1.76), e + out * .055 + v3(0, 0, 1.76 - .34 * l), e + out * .085 + v3(0, 0, 1.76 - .68 * l)]; return catmull(np.array(P), n)


def strip(j, nu=11, nv=22, th=.0075):
    """one skirt as a closed two sided sheet with folds; the free end is torn"""
    ph, e, w, l, f = STRIP[j]; C = strip_curve(j); T = tangents(C); g = np.random.default_rng(40 + j); fr = g.uniform(0, 6.28, 4); u = np.linspace(-1, 1, nu); end = 1 - .17 * np.abs(np.sin(u * 5.2 + fr[0])) - .12 * np.abs(np.sin(u * 11. + fr[1])) - .10 * u ** 2; side = nrm_(np.cross(T, v3(0, 0, 1)) + 1e-9 * v3(1, 0, 0)); s0 = nrm_(np.cross(C[20] - C[0], v3(0, 0, 1))); P = np.zeros((nv, nu, 3)); N = np.zeros_like(P)
    for i, v in enumerate(np.linspace(0, 1, nv)):
        k = v * end * 59; c = np.stack([np.interp(k, np.arange(60), C[:, a]) for a in range(3)], 1); tt = nrm_(np.stack([np.interp(k, np.arange(60), T[:, a]) for a in range(3)], 1)); nn = nrm_(np.cross(np.repeat(s0[None], nu, 0), tt)); nn = nn * np.where(nn[:, 2:3] + .4 * (nn @ unit(v3(*e, 0)))[:, None] < 0, -1, 1); wd = w * (.86 + .38 * v - .30 * v ** 4); fo = (.010 + .034 * v) * np.sin(u * 4.6 + fr[2] + 1.2 * v) + .012 * v * np.sin(u * 9. + fr[3]); P[i] = c + s0 * (u * wd)[:, None] + nn * (fo - .02 * u ** 2)[:, None] + v3(0, 0, .006); N[i] = nn
    dv, du = np.gradient(P, axis=0), np.gradient(P, axis=1); n = nrm_(np.cross(du, dv)); n *= np.sign((n * N).sum(-1).mean()); A = (P + n * th / 2).reshape(-1, 3); B = (P - n * th / 2).reshape(-1, 3); idx = lambda i, k: i * nu + k; Tt = []
    for i in range(nv - 1):
        for k in range(nu - 1): Tt += [(idx(i, k), idx(i, k + 1), idx(i + 1, k + 1)), (idx(i, k), idx(i + 1, k + 1), idx(i + 1, k))]
    Tt = np.array(Tt); a, b, c = A[Tt[:, 0]], A[Tt[:, 1]], A[Tt[:, 2]]; Tt = Tt if (np.cross(b - a, c - a) * n.reshape(-1, 3)[Tt[:, 0]]).sum() > 0 else Tt[:, ::-1]; o = len(A); E = np.concatenate([Tt, Tt[:, ::-1] + o]); ed = np.concatenate([Tt[:, [0, 1]], Tt[:, [1, 2]], Tt[:, [2, 0]]]); key = {tuple(x) for x in ed.tolist()}; bd = np.array([x for x in ed.tolist() if (x[1], x[0]) not in key]); E = np.concatenate([E, np.stack([bd[:, 1], bd[:, 0], bd[:, 0] + o], 1), np.stack([bd[:, 1], bd[:, 0] + o, bd[:, 1] + o], 1)]); return np.vstack([A, B]), E, np.tile(np.repeat(np.linspace(0, 1, nv), nu), 2), np.tile(np.tile(u, nv), 2)


nrm_ = lambda x: x / (np.linalg.norm(x, axis=-1, keepdims=True) + 1e-12)


def ring_path(z, a, b, n=97, c=(0, -.60)): t = np.linspace(0, 2 * np.pi, n); return np.stack([c[0] + a * np.sin(t), c[1] + b * np.cos(t), np.full(n, z)], 1)


def belt_model():
    m = Model(); m.group('belt', k=.004); C = ring_path(2.045, .296, .246); m.sweep(C, .013, .042, up=(0, 0, 1), raw=True, p=5.); m.group('strap', k=.006); m.sweep([(-.235, -.72, 2.10), (-.165, -.872, 2.24), (-.02, -.905, 2.44), (.125, -.925, 2.62), (.215, -.880, 2.78), (.235, -.74, 2.89), (.17, -.585, 2.86)], [.034, .036, .037, .037, .036, .035, .034], [.012] * 7, up=v3([-.6, -.8, .1], [-.4, -.9, .1], [0, -1, .1], [.2, -1, .15], [.5, -.8, .4], [.5, -.1, .9], [.2, .8, .6]), p=4., n=70); return m


VIAL = [(ph, 0) for ph in (152, 128, 104, 78)]


def vial_axis(ph, s): q = v3(np.sin(rad(ph)), np.cos(rad(ph)), 0); c = v3(0, -.60, 1.985) + q * (.338, .290, 0); return c * (s, 1, 1), unit(q * .10 - v3(0, 0, 1)) * (s, 1, 1), q * (s, 1, 1)


def glass_model():
    m = Model(); m.group('glass', k=.012)
    for ph, _ in VIAL:
        for s in (1, -1): c, d, q = vial_axis(ph, s); m.sweep([c - d * .060, c - d * .036, c - d * .018, c + d * .045, c + d * .085], [.014, .017, .030, .031, .026], up=q, p=2., n=30, k=.0); m.plane(d, c + d * .088, (*c, .2), k=.010)
    return m


def cap_model():
    m = Model()
    for i, (ph, _) in enumerate(VIAL):
        for s in (1, -1): c, d, q = vial_axis(ph, s); m.group(f'cap{i}{s}', k=.003); m.sweep([c - d * .090, c - d * .046], [.0215, .0225], up=q, p=2., k=.003); m.plane(-d, c - d * .078, (*c, .2), k=.004); m.plane(d, c - d * .050, (*c, .2), k=.004); C = c + d * .040 + (np.cos(np.linspace(0, 2 * np.pi, 33))[:, None] * q + np.sin(np.linspace(0, 2 * np.pi, 33))[:, None] * np.cross(d, q)) * .0325; m.group(f'band{i}{s}', k=.0); m.sweep(C, .0035, .0075, up=d, raw=True, p=4.)
    c = v3(0, -.862, 2.045); m.group('buckle', k=.003); t = np.linspace(0, 2 * np.pi, 5) + np.pi / 4; m.sweep(c + np.stack([np.cos(t) * .070, 0 * t, np.sin(t) * .058], 1), .0085, .010, up=(0, -1, 0), raw=True, p=4.); m.sweep([c + v3(0, -.006, -.045), c + v3(0, -.010, .045)], .006, .006, up=(0, -1, 0), p=4.); return m


def sleeve_model():
    m = Model(); y, z = SHO[1:]; m.mirror(); m.group('sleeve', k=.02); m.sweep([(.17, y, z - .01), (.33, y, z), (.58, y, z - .006), (.84, y, z - .004), (1.03, y, z), (1.17, y, z)], [.130, .142, .112, .100, .112, .140], [.140, .148, .116, .102, .116, .146], p=2.1); [m.sweep([(x, y - .120 * np.cos(a), z + .120 * np.sin(a)), (x + .05, y - .125 * np.cos(a + .9), z + .125 * np.sin(a + .9)), (x + .13, y - .110 * np.cos(a + 1.7), z + .110 * np.sin(a + 1.7))], [.006, .016, .006], k=.035) for x, a in ((.36, .2), (.46, 2.6), (.58, 4.4), (.70, 1.0), (.80, 3.4), (.88, 5.3), (.92, .3))]; m.sweep([(1.02, y, z), (1.24, y, z)], [.095, .130], op=SUB, k=.006)
    return m


def sleeve_cut(m):
    y, z = SHO[1:]; m.group('trim', op=SUB, k=.006)
    for i in range(7): a = 2 * np.pi * i / 7 + .3; q = v3(0, np.cos(a), np.sin(a)); m.mirror(); m.cone(v3(1.22, y, z) + q * .150, v3(1.085 + .03 * (i % 3), y, z) + q * .115, .055, .004, k=.006)
    m.mirror(False); return m


def forearm_model():
    m = Model(); y, z = SHO[1:]; m.mirror(); m.group('arm', k=.02); m.sweep([(.94, y, z), (1.10, y, z), (1.26, y, z), (1.50, y, z), (1.67, y, z), (1.74, y, z)], [.062, .066, .074, .056, .047, .046], [.062, .064, .068, .050, .040, .038], p=2.1); m.mirror(False); return m


def bracer_model():
    m = Model()
    for s in (1, -1): f = v3(s, 1, 1); d, u, at = axis(ELB * f, WRI * f, (0, 0, 1)); bands(m, (d, u, at), [(.20, .52, .098, .094), (.44, .72, .086, .080), (.66, .92, .072, .064)], f'br{s}', low=-.022, slant=.5); m.group(f'fin{s}', k=.015); [spine_(m, at(t, .085 - .03 * t), u, -d, l, .020, .9, .015) for t, l in ((.34, .11), (.58, .09), (.80, .07))]
    return m


def pauldron_model():
    m = Model()
    for s in (1, -1): f = v3(s, 1, 1); d, u, at = axis(SHO * f, ELB * f, (0, 0, 1)); bands(m, (d, u, at), [(-.20, .10, .215, .205), (.03, .25, .200, .188), (.19, .41, .176, .164)], f'pd{s}', low=.012, slant=.6, p=2.3); m.group(f'crest{s}', k=.02); [spine_(m, at(t, h), u, d, l, .034, 1.2, .02) for t, h, l in ((-.10, .195, .17), (.14, .185, .13), (.31, .165, .10))]
    return m


def hands_model(): m = Model(); J = human.hand(m, WRI, HAND_L, thin=.80, bony=1.0, nail='nails', nail_len=.17); return m, J


# ------------------------------------------------------------------ the mask
LENS = [(v3(.116, -1.178, 3.352), v3(.62, -.74, .26), .058), (v3(.176, -1.052, 3.440), v3(.86, -.30, .42), .034)]
BEAK = v3([0, -1.05, 3.300], [0, -1.24, 3.275], [0, -1.46, 3.185], [0, -1.64, 3.035], [0, -1.735, 2.870], [0, -1.765, 2.735])


def mask_model():
    m = Model(); m.group('dome', k=.06); m.ell((0, -.985, 3.31), (.158, .200, .176), k=.05); m.sweep(BEAK, [.142, .112, .078, .050, .026, .004], [.140, .114, .080, .053, .028, .004], up=(0, 0, 1), p=2.25, k=.07, n=90); m.sweep([(0, -.96, 3.20), (0, -.90, 3.06)], [.10, .085], [.11, .09], up=(0, -1, 0), k=.06)
    m.sweep([(0, -1.02, 3.476), (0, -1.20, 3.408), (0, -1.40, 3.300), (0, -1.60, 3.140), (0, -1.735, 2.930)], [.030, .026, .021, .015, .004], [.030, .028, .022, .016, .004], up=(0, 0, 1), k=.03, n=70); m.mirror(); m.group('bones', k=.035)
    m.sweep([(.036, -1.285, 3.372), (.092, -1.235, 3.424), (.168, -1.115, 3.432), (.205, -.985, 3.425), (.215, -.85, 3.46)], [.017, .025, .027, .023, .004], [.015, .022, .024, .020, .004], k=.035); m.sweep([(.150, -.98, 3.27), (.152, -1.12, 3.245), (.112, -1.26, 3.205), (.066, -1.42, 3.130)], [.030, .034, .025, .006], k=.04); m.mirror(False)
    m.group('growth', k=.02); [m.sweep([v3(0, -1.34 - .085 * i, 3.352 - .058 * i - .011 * i * i), v3(.046 - .008 * i, -1.325 - .085 * i, 3.318 - .058 * i - .011 * i * i), v3(.078 - .013 * i, -1.285 - .085 * i, 3.262 - .055 * i - .010 * i * i)], [.0075, .0070, .003], k=.02) for i in range(4)]; m.group('sockets', op=SUB, k=.02); m.mirror(); [m.ell(c + unit(n) * .012, v3(r * 1.10, r * 1.10, r * .72), frame(x=np.cross(n, (0, 0, 1)), z=n), k=.01) for c, n, r in LENS]; m.group('seam', op=SUB, k=.010); m.sweep([(.128, -1.12, 3.195), (.108, -1.26, 3.150), (.074, -1.45, 3.078), (.046, -1.61, 2.960), (.024, -1.715, 2.835), (.002, -1.76, 2.755)], [.007, .008, .007, .006, .004, .002], k=.004)
    m.group('slits', op=SUB, k=.008); [m.sweep([v3(.095 - .020 * i, -1.335 - .070 * i, 3.262 - .040 * i), v3(.099 - .020 * i, -1.350 - .072 * i, 3.205 - .040 * i)], [.0075, .0060], k=.004) for i in range(3)]; return m


def lens_model(): m = Model(); m.mirror(); m.group('lens', k=.0); [m.ell(c, v3(r, r, r * .42), frame(x=np.cross(n, (0, 0, 1)), z=n), k=.0) for c, n, r in LENS]; return m


def rim_model():
    m = Model(); m.mirror(); m.group('rim', k=.004)
    for c, n, r in LENS:
        F = frame(x=np.cross(n, (0, 0, 1)), z=n); a = np.linspace(0, 2 * np.pi, 49); C = c + (np.cos(a)[:, None] * F[:, 0] + np.sin(a)[:, None] * F[:, 1]) * r * 1.07 + F[:, 2] * r * .10; m.sweep(C, r * .15, r * .22, up=np.repeat(F[:, 2][None], 49, 0), raw=True, p=3.0, k=.002)
    return m


def fang_model():
    m = Model(); m.mirror(); m.group('fang', k=.02); m.sweep([(.098, -1.03, 3.165), (.160, -1.150, 3.040), (.176, -1.310, 2.915), (.128, -1.455, 2.835), (.050, -1.530, 2.805)], [.046, .050, .040, .024, .003], [.040, .044, .035, .021, .003], up=(0, 0, 1), n=36)
    for t, l in ((2, .050), (2.6, .046), (3.1, .036)): P = catmull(v3([.098, -1.03, 3.165], [.160, -1.150, 3.040], [.176, -1.310, 2.915], [.128, -1.455, 2.835], [.050, -1.530, 2.805]), 41)[int(t * 10)]; m.cone(P + v3(-.012, 0, .004), P + v3(-.012 - l, -.018, -.004), .015, .002, k=.012)
    return m


def fang2_model(): m = Model(); m.mirror(); m.group('fang2', k=.02); m.sweep([(.052, -1.05, 3.120), (.084, -1.150, 2.985), (.074, -1.265, 2.895), (.030, -1.335, 2.860)], [.031, .030, .021, .003], up=(0, 0, 1), n=26); return m


# ------------------------------------------------------------------ quills and feelers: plain swept tubes, no sculpt needed
def tube(P, r, ns=6, n=9, flat=1., up=(.31, .22, .92)):
    X = catmull(np.column_stack([np.asarray(P, float), r]), n); C, R = X[:, :3], np.maximum(X[:, 3], .0012); T, U, W = tp.transport(C, up); a = np.arange(ns) / ns * 2 * np.pi; V = (C[:, None] + R[:, None, None] * (np.cos(a)[None, :, None] * U[:, None] + np.sin(a)[None, :, None] * W[:, None] * flat)).reshape(-1, 3); F = []; j = np.arange(ns)
    for i in range(n - 1): p, q = i * ns, (i + 1) * ns; F += [np.stack([p + j, p + (j + 1) % ns, q + (j + 1) % ns], 1), np.stack([p + j, q + (j + 1) % ns, q + j], 1)]
    F.append(np.stack([np.full(ns, len(V)), (n - 1) * ns + j, (n - 1) * ns + (j + 1) % ns], 1)); V = np.vstack([V, C[-1] + T[-1] * R[-1]]); return V, np.concatenate(F)


def quill_list():
    """(control points, radii, bundle): three fans, from the crown to the shoulders"""
    g = np.random.default_rng(11); L = []
    for row, (n, w, c, e, dirn, l, r) in enumerate([(11, 74, v3(0, -.930, 3.350), v3(.120, .06, .130), v3(.50, .80, .62), .62, .0165), (14, 112, v3(0, -.880, 3.245), v3(.128, .05, .150), v3(.74, .72, .40), .90, .0190), (15, 104, v3(0, -.690, 2.860), v3(.215, .07, .130), v3(.86, .84, .26), 1.12, .0215)]):
        for i, ph in enumerate(np.linspace(-w, w, n)):
            s, k = np.sin(rad(ph)), np.cos(rad(ph)); b = c + v3(s, 1, k) * e; d = unit(v3(s, 1, k * .9 + .12) * dirn + g.normal(0, .045, 3)); q = l * (1.0 - .22 * (abs(ph) / w) ** 2 + g.uniform(-.10, .10)); L.append((np.array([b - d * (.10, .14, .16)[row], b + d * q * .30, b + d * q * .66 + v3(0, .01, -.030 * q), b + d * q + v3(0, .02, -.115 * q)]), np.array([.78, 1.0, .72, .06]) * r, ('Top', 'Back', 'Mane')[row] + ('' if abs(ph) < w * .34 else '_L' if ph > 0 else '_R')))
    return L


PALP = [(np.array([(.066, -1.050, 3.110), (.120, -1.150, 2.900), (.158, -1.205, 2.640), (.140, -1.235, 2.390), (.178, -1.300, 2.170)]), np.array([.022, .020, .016, .011, .003])), (np.array([(.030, -1.020, 3.090), (.052, -1.110, 2.900), (.066, -1.150, 2.700), (.050, -1.165, 2.520)]), np.array([.017, .015, .010, .003]))]

BONE, TEAL, BRASS, DARK, COAT, AMBER, SKIN, LEATHER = (.62, .52, .36), (.045, .20, .21), (.55, .36, .12), (.035, .036, .045), (.05, .23, .24), (1.0, .48, .06), (.36, .33, .30), (.10, .055, .03)
PARTS = dict(femur=(femur_model, .0095, BONE), tibia=(tibia_model, .0085, BONE), claw=(claw_model, .0075, DARK), joint=(joint_model, .010, DARK), thorax=(thorax_model, .012, BONE), sac=(sac_model, .016, AMBER), cage=(cage_model, .0095, BONE), chest=(chest_model, .009, DARK), coat=(coat_model, .0075, COAT), collar=(collar_model, .0055, COAT), sleeve=(lambda: sleeve_cut(sleeve_model()), .008, COAT), forearm=(forearm_model, .009, DARK),
             bracer=(bracer_model, .007, BONE), pauldron=(pauldron_model, .008, TEAL), hand=(lambda: hands_model()[0], .0068, SKIN), mask=(mask_model, .0055, BONE), lens=(lens_model, .005, AMBER), rim=(rim_model, .0038, BRASS), belt=(belt_model, .005, LEATHER), glass=(glass_model, .0045, AMBER), cap=(cap_model, .0035, BRASS), fang=(fang_model, .0055, TEAL), fang2=(fang2_model, .005, TEAL))


def clay(only=None):
    try: D = pickle.load(open('out/orrik/clay.pkl', 'rb'))
    except Exception: D = {}
    for k, (f, h, c) in PARTS.items():
        if only and k not in only: continue
        t = time.time(); V, F, N = f().mesh(h, verbose=False); T = np.concatenate([F[:, [0, 1, 2]], F[:, [0, 2, 3]]]); D[k] = (V, T, N, c); print(f'{k:9s} {len(T):7d} tris  z {V[:, 2].min():.2f}..{V[:, 2].max():.2f}  y {V[:, 1].min():.2f}..{V[:, 1].max():.2f}  {time.time() - t:.1f}s', flush=True)
    VV, TT, o = [], [], 0; D.pop('tails', None)
    for j in range(len(STRIP)):
        V, T, _, _ = strip(j)
        for f in (1, -1): VV.append(V * (f, 1, 1)); TT.append((T if f > 0 else T[:, ::-1]) + o); o += len(V)
    V, T = np.concatenate(VV), np.concatenate(TT); D['strips'] = (V, T, tp.tnormals(V, T), COAT); print('strips', len(T))
    for k, L, c, ns in (('quills', [(P, r) for P, r, b in quill_list()], BONE, 6), ('palps', [(P * (s, 1, 1), r) for P, r in PALP for s in (1, -1)], TEAL, 7)):
        VV, TT, o = [], [], 0
        for P, r in L: V, T = tube(P, r, ns); T = tp.orient(V, T); VV.append(V); TT.append(T + o); o += len(V)
        V, T = np.concatenate(VV), np.concatenate(TT); D[k] = (V, T, tp.tnormals(V, T), c); print(k, len(T))
    pickle.dump(D, open('out/orrik/clay.pkl', 'wb'))


if __name__ == '__main__': clay(sys.argv[1].split(',') if len(sys.argv) > 1 else None)
