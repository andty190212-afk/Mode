"""Orrik the Apothecary, human form: a tall gaunt poisoner. beaked mask, hood, a mantle of banded quills, long teal coat, a cane shaped like a spider's leg.
metres; x = his left, -y = forward, z = up; T-pose"""
import numpy as np, time, pickle, sys
from sdf import *
import human, topo as tp
from orrik_model import tube, axis
from rovan_model import sheet, ringp
v3 = lambda *a: np.array(a, float); rad = np.radians
nz = lambda x: x / (np.linalg.norm(x, axis=-1, keepdims=True) + 1e-12)
# ------------------------------------------------------------------ joints
JT = dict(Hips=v3(0, .012, 1.105), Spine=v3(0, .014, 1.215), Chest=v3(0, .018, 1.340), UpperChest=v3(0, .024, 1.470), Neck=v3(0, .030, 1.700), Head=v3(0, .014, 1.800), Shoulder=v3(.030, .002, 1.652), UpperArm=v3(.182, .020, 1.640), LowerArm=v3(.487, .024, 1.640), Hand=v3(.777, .018, 1.640), UpperLeg=v3(.090, .012, 1.070), LowerLeg=v3(.100, .000, .585), Foot=v3(.106, .032, .105), Toes=v3(.114, -.108, .028), Jaw=v3(0, -.030, 1.888))
TOE = v3(.120, -.205, .022); HAND_L = .222; WRI = JT['Hand']; S0 = JT['UpperArm']
# ------------------------------------------------------------------ the mask
LENS = [(v3(.0470, -.0815, 1.9610), v3(.56, -.82, .12), .0255), (v3(.0290, -.0740, 2.0090), v3(.36, -.74, .57), .0105)]
BEAK = v3([0, -.040, 1.938], [0, -.115, 1.930], [0, -.190, 1.905], [0, -.255, 1.862], [0, -.300, 1.808], [0, -.318, 1.752]); BEAKW = [.0650, .0430, .0295, .0198, .0110, .0015]


def mask_model():
    """upper half: dome, brow, long beak bent down like that of an ibis"""
    m = Model(); m.group('dome', k=.030); m.ell((0, -.005, 1.950), (.0800, .0980, .0920)); m.ell((0, -.030, 1.905), (.0660, .0720, .0520), k=.03); m.sweep(BEAK, BEAKW, [.0660, .0500, .0350, .0235, .0132, .0018], up=(0, 0, 1), p=2.3, k=.03, n=220)
    m.group('keel', k=.012); m.sweep([(0, -.050, 2.026), (0, -.100, 1.992), (0, -.165, 1.952), (0, -.232, 1.900), (0, -.286, 1.835), (0, -.314, 1.767)], [.0040, .0085, .0076, .0062, .0044, .0010], [.0040, .0085, .0082, .0068, .0050, .0010], up=(0, 0, 1), k=.012, n=60)
    m.mirror(); m.group('bones', k=.012); m.sweep([(.0070, -.1360, 1.9560), (.0220, -.1180, 1.9780), (.0480, -.0930, 1.9930), (.0720, -.0570, 1.9960), (.0800, -.0250, 1.9940)], [.0060, .0095, .0105, .0085, .0040], [.0060, .0090, .0100, .0080, .0040], k=.012); m.sweep([(.0720, -.0250, 1.9330), (.0700, -.0680, 1.9250), (.0530, -.1080, 1.9150), (.0320, -.1580, 1.9000), (.0190, -.2050, 1.8800)], [.0090, .0125, .0105, .0070, .0015], k=.014); m.mirror(False)
    m.group('growth', k=.006)
    for i in range(5): y = -.1420 - .0215 * i; c = np.interp(y, BEAK[::-1, 1], BEAK[::-1, 2]); w = np.interp(y, BEAK[::-1, 1], BEAKW[::-1]); m.sweep([(-w * .92, y + .012, c - .004), (-w * .66, y - .002, c + w * .80), (0, y - .012, c + w * 1.24), (w * .66, y - .002, c + w * .80), (w * .92, y + .012, c - .004)], [.0004, .0024, .0027, .0024, .0004], k=.006, n=34)
    m.group('sockets', op=SUB, k=.006); m.mirror(); [m.ell(c + nz(n) * .006, v3(r * 1.10, r * 1.10, r * .70), frame(x=np.cross(n, (0, 0, 1)), z=n), k=.004) for c, n, r in LENS]; m.mirror(False)
    m.group('gape', op=SUB, k=.0035); m.sweep([(0, .030, 1.8380), (0, -.060, 1.8370), (0, -.120, 1.8330), (0, -.190, 1.8180), (0, -.240, 1.7930), (0, -.262, 1.7760)], [.110, .100, .090, .070, .050, .030], [.0560, .0560, .0560, .0560, .0520, .0360], up=(0, 0, 1), p=5., k=.0, n=50)
    m.group('nostril', op=SUB, k=.003); m.mirror(); m.sweep([(.0195, -.1480, 1.9470), (.0205, -.1660, 1.9360), (.0172, -.1850, 1.9235)], [.0022, .0034, .0014], k=.0); [m.sweep([v3(.0410 - .0070 * i, -.1180 - .0235 * i, 1.9210 - .0075 * i), v3(.0430 - .0070 * i, -.1250 - .0235 * i, 1.9020 - .0075 * i)], [.0026, .0018], k=.0) for i in range(3)]; m.mirror(False); return m


def jaw_model():
    """lower half of the beak, opens on the jaw bone"""
    m = Model(); m.group('jaw', k=.012); m.sweep([(0, -.010, 1.8700), (0, -.070, 1.8740), (0, -.125, 1.8700), (0, -.185, 1.8570), (0, -.235, 1.8290), (0, -.2620, 1.8060)], [.0560, .0500, .0350, .0220, .0125, .0012], [.0200, .0190, .0160, .0125, .0085, .0012], up=(0, 0, 1), p=2.4, k=.0, n=170); m.sweep([(0, -.030, 1.8500), (0, -.100, 1.8530), (0, -.160, 1.8470), (0, -.215, 1.8290)], [.0060, .0065, .0055, .0010], k=.012); m.mirror(); m.ell((.0450, -.0350, 1.8740), (.0150, .0230, .0180), k=.012); m.mirror(False)
    m.group('groove', op=SUB, k=.003); m.sweep([(0, -.050, 1.9000), (0, -.130, 1.8925), (0, -.190, 1.8755), (0, -.236, 1.8425)], [.0350, .0240, .0145, .0055], [.0110, .0100, .0080, .0040], up=(0, 0, 1), k=.0, n=30); m.mirror(); [m.sweep([v3(.0375 - .0078 * i, -.1050 - .0240 * i, 1.8760 - .0065 * i), v3(.0350 - .0078 * i, -.1100 - .0240 * i, 1.8600 - .0065 * i)], [.0019, .0014], k=.0) for i in range(3)]; m.mirror(False); return m


def lens_model(): m = Model(); m.mirror(); m.group('lens', k=.0); [m.ell(c, v3(r, r, r * .42), frame(x=np.cross(n, (0, 0, 1)), z=n), k=.0) for c, n, r in LENS]; m.mirror(False); return m


def rim_model():
    """brass goggles: ring, second ring below, screws"""
    m = Model(); m.mirror(); m.group('rim', k=.0015)
    for i, (c, n, r) in enumerate(LENS):
        F = frame(x=np.cross(n, (0, 0, 1)), z=n); a = np.linspace(0, 2 * np.pi, 49); ring = lambda q, h: c + (np.cos(a)[:, None] * F[:, 0] + np.sin(a)[:, None] * F[:, 1]) * r * q + F[:, 2] * r * h
        m.sweep(ring(1.08, .16), r * .13, r * .26, up=np.repeat(F[:, 2][None], 49, 0), raw=True, p=3.0, k=.0015); m.sweep(ring(1.17, .02), r * .12, r * .16, up=np.repeat(F[:, 2][None], 49, 0), raw=True, p=3.0, k=.0015)
        for q in np.arange(6 if i == 0 else 4) * 2 * np.pi / (6 if i == 0 else 4) + .4: o = c + (np.cos(q) * F[:, 0] + np.sin(q) * F[:, 1]) * r * 1.20; m.ell(o + F[:, 2] * r * .17, v3(.085, .085, .075) * r * (1 if i == 0 else 1.25), F, k=.0008)
    m.mirror(False); return m


# ------------------------------------------------------------------ hood
EDGE = ([1.690, 1.730, 1.755, 1.785, 1.820, 1.860, 1.905, 1.950, 1.990, 2.025, 2.055, 2.090], [-.200, -.105, -.074, -.058, -.052, -.052, -.055, -.066, -.084, -.104, -.120, -.135])   # height -> how far forward the hood reaches


def hood_body(m, d):
    m.sweep([(0, .0700, 1.9500), (0, .0200, 1.9530), (0, -.0400, 1.9530), (0, -.0950, 1.9480), (0, -.1450, 1.9400)], np.array([.0960, .1035, .1040, .1015, .0980]) + d, np.array([.1040, .1120, .1140, .1125, .1080]) + d, up=(0, 0, 1), p=2.2, n=50); m.ell((0, .0400, 1.9500), v3(.0980, .1060, .1080) + d, k=.02); m.sweep([(0, .0200, 1.9350), (0, .0300, 1.8600), (0, .0330, 1.7900), (0, .0280, 1.7350), (0, .0240, 1.6900), (0, .0240, 1.6400)], np.array([.1010, .0940, .0960, .1130, .1500, .1750]) + d, np.array([.1160, .1040, .0980, .1070, .1280, .1400]) + d, up=(0, -1, 0), p=2.15, k=.02, n=60); m.sweep([(0, .0700, 2.0000), (0, .1200, 2.0060), (0, .1560, 1.9900), (0, .1760, 1.9560)], np.maximum(np.array([.0640, .0420, .0200, .0030]) + d, .0015), up=(0, 0, 1), k=.03, n=40)


_rim = None
WID = ([1.7135, 1.7155, 1.7210, 1.7310, 1.7470, 1.7720, 1.8020, 1.8330], [0., .0130, .0275, .0425, .0555, .0650, .0705, .0760])   # half width of the opening below the jaw
_E = None


def hood_prog(d): m = Model(); m.group('h', k=.022); hood_body(m, d); return m.compile()


def edge_y(z):
    """how far back the hood is open at a height: at the throat it follows the wanted width, above it the free line EDGE"""
    global _E
    from scipy.interpolate import PchipInterpolator as Q
    if _E is None:
        P = hood_prog(-.0040); zz, w = map(np.array, WID); C = np.stack([w, 0 * w + .02, zz], 1); r = tp.cast(P, C, np.repeat(v3(0, -1, 0)[None], len(zz), 0), .3); y = .02 - r; up = [i for i, q in enumerate(EDGE[0]) if q > 1.90]; _E = (np.r_[zz[0] - .06, zz[0] - .02, zz, [EDGE[0][i] for i in up]], np.r_[y[0] - .080, y[0] - .030, y, [EDGE[1][i] for i in up]])
    return Q(*_E)(np.asarray(z, float))


def rim_path():
    """edge of the hood on its own surface, from the crown down to the throat (left half)"""
    global _rim
    if _rim is None:
        P = hood_prog(-.0040); zz, w = map(np.array, WID); from scipy.interpolate import PchipInterpolator as Q
        zt = np.linspace(2.04, 2.08, 60); C = np.stack([0 * zt, edge_y(zt), np.full(60, 1.95)], 1); r = tp.cast(P, C, np.repeat(v3(0, 0, 1)[None], 60, 0), .25); i = np.argmin(abs(1.95 + r - zt)); top = v3(0, C[i, 1], zt[i]); z = np.r_[np.linspace(top[2] - .0012, 2.030, 6), np.linspace(2.022, 1.850, 22)]; C = np.stack([0 * z, edge_y(z), z], 1); r = tp.cast(P, C, np.repeat(v3(1, 0, 0)[None], len(z), 0), .2); X = C + v3(1, 0, 0) * r[:, None]
        a = np.linspace(0, 1, 26)[:-1]; zl = zz[0] + (1.838 - zz[0]) * (1 - a) ** 1.6; wl = np.sqrt(np.maximum(Q(zz, w ** 2)(zl), 0)); L = np.stack([wl, edge_y(zl), zl], 1); _rim = np.vstack([top, X, L, v3(0, edge_y(zz[0]), zz[0])])
    return _rim


def rim_loop(n=240):
    """the whole closed edge with even steps"""
    X = rim_path(); L = np.vstack([X, (X * (-1, 1, 1))[::-1][1:]]); s = np.r_[0, np.cumsum(np.linalg.norm(np.diff(L, axis=0), axis=1))]; q = np.linspace(0, s[-1], n); L = np.stack([np.interp(q, s, L[:, k]) for k in range(3)], 1)[:-1]
    for _ in range(3): L = .25 * np.roll(L, 1, 0) + .5 * L + .25 * np.roll(L, -1, 0)
    return np.vstack([L, L[:1]])


def hood_model():
    """soft hood drawn over the mask, gathered around the neck, lying on the shoulders"""
    P0 = hood_prog(0.)
    def on(Q, lift):
        """lays a fold on the cloth"""
        Q = catmull(np.array(Q, float), 14); C = np.stack([0 * Q[:, 0], 0 * Q[:, 0] + .03, Q[:, 2]], 1); D = nz(Q - C); return C + D * (tp.cast(P0, C, D, .4) + lift)[:, None]
    m = Model(); m.group('hood', k=.022); hood_body(m, 0.); m.group('fold', k=.016); m.mirror(); u = np.linspace(0, 1, 14)
    for P, r in (([(.030, .135, 1.960), (.066, .098, 1.940), (.096, .046, 1.915), (.101, -.010, 1.892), (.095, -.050, 1.872)], .0070), ([(.012, .142, 1.915), (.062, .112, 1.885), (.097, .054, 1.848), (.100, .000, 1.820), (.076, -.046, 1.796)], .0090), ([(.008, .136, 1.850), (.060, .108, 1.822), (.098, .056, 1.785), (.104, .000, 1.765), (.070, -.054, 1.746)], .0090), ([(.010, .134, 1.795), (.072, .106, 1.765), (.118, .050, 1.735), (.124, -.012, 1.722), (.076, -.078, 1.706), (.030, -.100, 1.700)], .0085), ([(.036, .070, 2.046), (.066, .030, 2.026), (.086, -.020, 2.004), (.094, -.064, 1.985)], .0050), ([(.020, .150, 1.740), (.095, .115, 1.715), (.150, .030, 1.698), (.140, -.050, 1.694)], .0075)): m.sweep(on(P, -.0015), r * (.12 + .88 * np.sin(np.pi * np.clip(u, .02, .98)) ** .7), k=.016, n=30, raw=True)
    m.mirror(False); m.group('in', op=SUB, k=.004); hood_body(m, -.0080); z = np.linspace(1.655, 2.100, 300); E = np.stack([0 * z, edge_y(z), z], 1); q = np.r_[0, np.cumsum(np.linalg.norm(np.diff(E, axis=0), axis=1))]; E = np.stack([0 * z[:72]] + [np.interp(np.linspace(0, q[-1], 72), q, E[:, k]) for k in (1, 2)], 1)
    for _ in range(4): E[1:-1] = .25 * E[:-2] + .5 * E[1:-1] + .25 * E[2:]
    T = tangents(E); n = nz(np.cross((1., 0, 0), T)); n = n * np.sign(-n[:, 1:2]); B = (.032 + .030 * np.clip((E[:, 2] - 1.750) / .055, 0, 1))[:, None]; m.group('open', op=SUB, k=.003); m.sweep(E + n * B, .30, B[:, 0], up=n, p=16., k=.0, raw=True); m.ell((0, -.349, 1.905), (.30, .20, .24), p=9., k=.0); m.group('hem', op=SUB, k=.003); m.ell((0, 0, 1.480), (.6, .6, .204), p=8., k=0)
    L = rim_loop(); T = tangents(L); T[0] = T[-1] = nz(L[1] - L[-2]); o = L - (0, .02, 1.90); u = nz(np.cross(T, np.cross(o, T))); m.group('rim', k=.006); m.sweep(L, .0085, .0068, up=u, raw=True, p=2.4, k=.0); return m


def scarf_model():
    """dark cloth wound around the throat"""
    m = Model(); m.group('core', k=.012); m.sweep([(0, .032, 1.670), (0, .024, 1.760), (0, .010, 1.830), (0, .004, 1.880)], [.066, .058, .056, .056], [.064, .058, .058, .060], up=(0, -1, 0), k=.0)
    for i, (z, a, b, y, t) in enumerate(((1.716, .0810, .0830, .020, (.010, .010)), (1.744, .0750, .0790, .016, (-.010, .012)), (1.772, .0700, .0760, .010, (.009, .010)), (1.800, .0670, .0740, .004, (-.008, .008)), (1.826, .0640, .0700, .000, (.006, .006)))): m.group(f'wrap{i}', k=.005); m.sweep(ringp(z, a, b, c=(0, y), tilt=t), .0085, .0170, up=(0, 0, 1), raw=True, p=2.3, k=.0)
    return m


# ------------------------------------------------------------------ quills
QC = v3(0, .026, 1.708)


def quill_list():
    """(control points, radii, bundle): three rows around the back of the neck, longest behind the head"""
    g = np.random.default_rng(21); L = []
    for row, (n, w, R, sp, up, l, r) in enumerate([(29, 118, (.140, .134), .34, 1., .430, .0070), (27, 128, (.152, .146), .66, .80, .335, .0064), (21, 126, (.160, .153), 1.0, .66, .220, .0058)]):
        for ph in np.linspace(-w, w, n):
            ph = ph + g.normal(0, 1.6); s, k = np.sin(rad(ph)), np.cos(rad(ph)); q = v3(s, k, 0); b = QC + v3(s * R[0], k * R[1], -.008 * row); a = abs(ph) / w; e = nz(q * (sp + .30 * a) + v3(0, .06, up * (1 - .22 * a * a)) + g.normal(0, .035, 3)); ln = l * (1. - .40 * a ** 1.7 + g.uniform(-.09, .08)); o = nz(q + v3(0, 0, -.35)); L.append((np.array([b - e * .034, b + e * ln * .32, b + e * ln * .68 + o * ln * .030, b + e * ln + o * ln * .100]), np.array([.80, 1., .74, .06]) * r, 'C' if abs(ph) < 28 else ('L' if ph > 0 else 'R') + ('1' if abs(ph) < 76 else '2')))
    return L


def quills():
    VV, TT, AA, o = [], [], [], 0
    for i, (P, r, b) in enumerate(quill_list()): V, T = tube(P, r, 6, 10); T = tp.orient(V, T); t = np.r_[np.repeat(np.linspace(0, 1, 10), 6), 1.]; VV.append(V); TT.append(T + o); o += len(V); AA.append(np.column_stack([t, np.full(len(V), i)]))
    return np.concatenate(VV), np.concatenate(TT), np.concatenate(AA)


# ------------------------------------------------------------------ body and clothes
TC = np.array([(0, .014, 1.050), (0, .012, 1.150), (0, .014, 1.235), (0, .014, 1.330), (0, .012, 1.440), (0, .014, 1.535), (0, .020, 1.600), (0, .026, 1.655), (0, .030, 1.700)]); TA = np.array([.140, .130, .120, .127, .143, .154, .145, .104, .066]); TB = np.array([.100, .092, .085, .090, .102, .107, .095, .078, .066])


def bulk(m, d, arms=.150):
    """trunk of the man, d thicker"""
    m.sweep(TC, TA + d, TB + d, up=(0, -1, 0), p=2.35, n=64); m.mirror(); m.ell((.082, .090, 1.565), v3(.078, .030, .080) + d, k=.03); m.ell((.112, .044, 1.490), v3(.044, .054, .095) + d, rotm(ry=-12), k=.03); m.ell((.070, -.072, 1.530), v3(.074, .020, .050) + d, rotm(ry=14, rz=10), k=.03); m.ell((.196, .018, 1.642), v3(.052, .055, .052) + d, k=.03); m.sweep([(.055, .046, 1.716), (.110, .036, 1.692), (.176, .022, 1.672)], np.array([.030, .031, .028]) + d, k=.03); m.mirror(False)


def vest_model():
    """dark quilted waistcoat"""
    m = Model(); m.group('vest', k=.018); bulk(m, .0035); m.group('placket', k=.004, g=.002, w=.004); m.sweep([(0, -.100, 1.600), (0, -.124, 1.500), (0, -.112, 1.400), (0, -.096, 1.300), (0, -.092, 1.180)], .011, .006, up=(0, -1, 0), p=4., k=.0); return m


D0 = .0150


def coat_model():
    """fitted upper part of the long coat, open in front down to the belt, with broad lapels"""
    m = Model(); m.group('coat', k=.018); bulk(m, D0); m.group('folds', k=.020)
    for z, a0, a1, r in ((1.225, 25, 135, .007), (1.225, -30, -130, .007), (1.265, 60, 170, .008), (1.262, -65, -160, .008), (1.310, 40, 115, .006), (1.305, -45, -120, .006), (1.200, 150, 230, .006), (1.470, 98, 150, .008), (1.465, -100, -150, .008), (1.510, 70, 105, .007), (1.505, -72, -108, .007)):
        P = []
        for t in np.linspace(0, 1, 6): a = rad(a0 + (a1 - a0) * t); zz = z + .040 * (t - .5); P.append(v3(np.sin(a) * (np.interp(zz, TC[:, 2], TA) + D0) * .99, .013 - np.cos(a) * (np.interp(zz, TC[:, 2], TB) + D0) * .99, zz))
        m.sweep(P, r * np.array([.3, .8, 1, 1, .7, .2]), k=.02)
    m.group('in', op=SUB, k=.004); bulk(m, D0 - .0080); m.group('open', op=SUB, k=.004); z = [1.78, 1.690, 1.600, 1.500, 1.400, 1.290, 1.180, 1.08]; m.sweep([(0, -.150, q) for q in z], [.115, .092, .068, .050, .036, .026, .020, .018], .125, up=(0, -1, 0), p=8., n=50, k=.0)
    m.group('arm', op=SUB, k=.004); m.mirror(); m.cone((.196, .018, 1.642), (.40, .018, 1.642), .056, .066, k=.0); m.mirror(False); m.group('hem', op=SUB, k=.003); m.ell((0, 0, .960), (.6, .6, .175), p=8., k=0)
    X = lapel(); m.group('lapel', k=.004, g=.0025, w=.004); m.mirror(); m.sweep(X[0], [.012, .030, .044, .042, .031, .024, .021], .0062, up=X[1], p=3.2, n=60, k=.0); m.mirror(False); return m


def surf(d, pts, dirs=None, rmax=.45):
    """points on the surface of the trunk (d thicker) seen from its axis; pts: (azimuth from the front, height)"""
    m = Model(); m.group('t', k=.018); bulk(m, d); P = m.compile(); a, z = rad(np.asarray(pts, float)[:, 0]), np.asarray(pts, float)[:, 1]; C = np.stack([0 * z, 0 * z + .014, z], 1); D = np.stack([np.sin(a), -np.cos(a), 0 * a], 1); r = tp.cast(P, C, D, rmax); X = C + D * r[:, None]; e = .003; g = np.stack([eval_points(X + np.eye(3)[i] * e, P) - eval_points(X - np.eye(3)[i] * e, P) for i in range(3)], 1); return X, nz(g)


def lapel(): return surf(D0 + .0030, [(62, 1.690), (52, 1.655), (42, 1.590), (31, 1.500), (24, 1.400), (19.5, 1.290), (15.5, 1.180)])


def sleeve_model():
    """long sleeve with a wide cuff turned back"""
    m = Model(); y, z = S0[1:]; m.group('sleeve', k=.014); m.sweep([(.150, y, z + .002), (.215, y, z + .002), (.300, y, z), (.400, y + .001, z - .002), (.487, y + .003, z - .003), (.570, y + .002, z - .004), (.660, y, z - .006), (.735, y - .001, z - .008)], [.064, .065, .058, .052, .052, .055, .062, .070], [.068, .069, .061, .055, .056, .061, .070, .080], up=(0, 0, 1), p=2.15, n=70)
    m.group('folds', k=.018)
    for x, a, r, l, w in ((.215, .2, .0065, .13, 2.6), (.240, 2.5, .0065, .12, 2.4), (.250, 4.5, .0060, .13, 2.5), (.400, .8, .0075, .10, 2.3), (.415, 3.0, .0080, .10, -2.2), (.425, 5.1, .0080, .10, 2.4), (.470, 1.9, .0075, .11, -2.3), (.480, 4.0, .0075, .11, 2.4), (.520, .1, .0060, .10, 2.0)): q = np.linspace(0, 1, 9); X_ = x + l * q; R = np.interp(X_, [.2, .3, .4, .5, .62], [.064, .057, .051, .051, .058]); m.sweep(np.stack([X_, y - np.cos(a + w * q) * R, z - .002 + np.sin(a + w * q) * R * 1.07], 1), r * np.sin(np.pi * np.clip(q, .06, .94)) ** .7, k=.018, n=40)
    m.group('cuff', k=.004); m.sweep([(.625, y, z - .005), (.660, y, z - .006), (.700, y - .001, z - .008), (.752, y - .001, z - .010)], [.0660, .0700, .0755, .0830], [.0740, .0790, .0860, .0960], up=(0, 0, 1), p=2.15, k=.0); m.plane(nz(v3(-1, 0, .12)), (.640, y, z), (.69, y, z, .18), k=.004); m.plane(nz(v3(1, 0, -.10)), (.742, y, z), (.69, y, z, .18), k=.004)
    m.group('in', op=SUB, k=.004); m.sweep([(.560, y, z - .004), (.640, y, z - .005), (.700, y, z - .007), (.790, y, z - .010)], [.044, .054, .064, .080], [.050, .062, .073, .092], up=(0, 0, 1), p=2.15, k=.0); m.group('cut', op=SUB, k=.004); m.ell((.085, y, z), (.085, .2, .2), p=8., k=0); return m


def arm_model():
    """forearm wound with bandage, seen inside the cuff"""
    m = Model(); y, z = S0[1:]; m.group('arm', k=.012); m.sweep([(.570, y + .002, z), (.640, y, z), (.710, y - .001, z), (.770, y - .002, z), (.800, y - .002, z)], [.0400, .0370, .0310, .0275, .0275], [.0380, .0340, .0265, .0225, .0215], up=(0, 0, 1), p=2.15); return m


def hands_model(): m = Model(); J = human.hand(m, WRI, HAND_L, thin=.88, bony=1.0, nail='nails', nail_len=.085, wristr=.122); return m, J


def mantle_shape(m, d):
    bulk(m, D0 + d); y, z = S0[1:]; m.mirror(); m.sweep([(.120, y, z + .004), (.215, y, z + .003), (.300, y, z + .001), (.420, y, z - .002)], np.array([.064, .066, .062, .060]) + d, np.array([.068, .071, .067, .063]) + d, up=(0, 0, 1), p=2.15, k=.03); m.mirror(False)


NOTCH = [(0, 1.478, 1), (31, 1.470, 1), (62, 1.480, 0), (118, 1.470, 0), (148, 1.448, 0), (180, 1.440, 0), (-31, 1.470, 1), (-62, 1.480, 0), (-118, 1.470, 0), (-148, 1.448, 0)]


def flare(m, d):
    """the hem stands off the body"""
    y, z = S0[1:]; m.sweep([(0, .012, 1.410), (0, .012, 1.455), (0, .013, 1.500), (0, .014, 1.560)], np.array([.206, .202, .190, .160]) + d, np.array([.160, .156, .144, .120]) + d, up=(0, -1, 0), p=2.35, k=.02, n=20); m.mirror(); m.sweep([(.250, y, z + .001), (.305, y, z + .001), (.350, y, z), (.400, y, z)], np.array([.076, .083, .091, .096]) + d, np.array([.081, .088, .096, .101]) + d, up=(0, 0, 1), p=2.15, k=.02, n=20); m.mirror(False)


def mantle_model():
    """short cape on the shoulders, cut into long petals"""
    m = Model(); m.group('mantle', k=.022); mantle_shape(m, .0170); flare(m, .0); m.group('in', op=SUB, k=.004); mantle_shape(m, .0095); flare(m, -.0075); y, z = S0[1:]; m.group('hem', op=SUB, k=.005); m.ell((0, 0, .855), (.7, .7, .600), p=8., k=0); m.mirror(); m.sweep([(.185, 0, 1.38), (.225, 0, 1.455), (.270, 0, 1.490), (.330, 0, 1.500), (.440, 0, 1.500)], .4, .10, up=(0, 0, 1), p=8., k=.02, n=40); m.ell((.355 + .3, y, z), (.3, .3, .3), p=8., k=.0); m.mirror(False)
    m.group('front', op=SUB, k=.004); m.sweep([(0, -.200, 1.760), (0, -.200, 1.680), (0, -.200, 1.600), (0, -.200, 1.520), (0, -.200, 1.40)], [.030, .022, .030, .052, .090], .15, up=(0, -1, 0), p=4., k=.0, n=30); m.group('petal', op=SUB, k=.008); m.mirror()
    for a, zc, w in ((48, 1.505, .019), (74, 1.520, .017), (106, 1.512, .017), (132, 1.495, .020), (160, 1.485, .021)): q = v3(np.sin(rad(a)), -np.cos(rad(a)), 0); c = v3(0, .014, zc) + q * v3(.20, .155, 0); m.cone(c - v3(0, 0, .085) + q * .02, c + v3(0, 0, .040) - q * .02, w * 1.9, .004, k=.006)
    for a in (-62, -20, 22, 64): q = v3(0, np.sin(rad(a)), np.cos(rad(a))); c = v3(.345, y, z) + q * .088; m.cone(c + v3(.060, 0, 0), c - v3(.055, 0, 0), .034, .003, k=.006)
    m.mirror(False); return m


def trouser_model():
    m = Model(); H, K = JT['UpperLeg'], JT['LowerLeg']; m.group('seat', k=.03); m.sweep([(0, .014, 1.170), (0, .014, 1.110), (0, .016, 1.040), (0, .014, .985)], [.130, .138, .138, .108], [.092, .102, .106, .088], up=(0, -1, 0), p=2.5); m.mirror(); m.group('leg', k=.035)
    m.sweep([H + v3(-.008, .004, .010), H + v3(-.004, .002, -.100), H + v3(.004, .000, -.240), K + v3(.002, .002, .080), K + v3(.002, .004, -.010), K + v3(.002, .012, -.090), K + v3(.000, .014, -.180)], [.072, .078, .073, .063, .058, .0570, .048], [.096, .096, .084, .068, .062, .0610, .050], up=(0, -1, 0), p=2.2, n=50); m.group('fold', k=.020); g = np.random.default_rng(3)
    for z, a0, a1, r in ((1.010, -60, 30, .009), (.960, -150, -40, .007), (.900, 20, 120, .008), (.830, -80, 20, .006), (.750, -30, 80, .006), (.690, -120, 0, .008), (.640, -50, 70, .010), (.600, 90, 210, .009), (.565, -90, 40, .008), (.540, 60, 190, .007)):
        P = []; q = np.interp(z, [.40, .50, .58, .66, .83, .97, 1.08], [.052, .060, .059, .064, .076, .086, .086]); c = H + (K - H) * np.clip((1.07 - z) / .485, 0, 1.25)
        for t in np.linspace(0, 1, 6): a = rad(a0 + (a1 - a0) * t); P.append(v3(c[0] + np.sin(a) * q * .98, c[1] - np.cos(a) * q * 1.04 + .002, z + .030 * np.sin(t * 3.1) - .034 * t))
        m.sweep(P, r * np.array([.3, .8, 1, 1, .7, .2]), k=.018)
    m.mirror(False); return m


BL = dict(z=[.105, .150, .225, .330, .420, .490], a=[.0415, .0385, .0420, .0520, .0580, .0600], b=[.0520, .0465, .0480, .0585, .0630, .0640], y=[.024, .032, .032, .028, .020, .014])


def boot_model():
    """tall narrow boots: shaft with buckled straps, pointed toe with a brass cap"""
    m = Model(); K, A, T = JT['LowerLeg'], JT['Foot'], JT['Toes']; m.mirror(); m.group('shaft', k=.020); x = A[0]; X = lambda z: np.interp(z, [.105, .490], [x, x - .006]); at = lambda k, z: np.interp(z, BL['z'], BL[k]); zz = np.array([.500, .430, .335, .225, .150, .095]); m.sweep(np.stack([X(zz), at('y', zz), zz], 1), at('a', zz), at('b', zz), up=(0, -1, 0), p=2.2, n=50)
    m.group('wrinkle', k=.012)
    for z, a0, a1, r in ((.170, -70, 60, .006), (.195, 110, 250, .006), (.145, -40, 90, .005), (.250, 60, 200, .005), (.455, 100, 220, .006)): m.sweep([v3(X(z) + np.sin(rad(a)) * at('a', z), at('y', z) - np.cos(rad(a)) * at('b', z), z + .014 * np.sin(rad(a * 1.4))) for a in np.linspace(a0, a1, 6)], r * np.array([.3, .9, 1, 1, .8, .2]), k=.012)
    m.group('foot', k=.020); m.sweep([(x, .070, .056), (x, .030, .066), (x + .002, -.032, .064), (x + .005, -.098, .048), (x + .009, -.155, .038), (x + .013, -.215, .030)], [.0310, .0370, .0385, .0420, .0360, .0110], [.0460, .0580, .0500, .0350, .0260, .0120], up=(0, 0, 1), p=2.3, n=44); m.group('toecap', k=.004, g=.0030, w=.004); m.sweep([(x + .008, -.130, .042), (x + .010, -.165, .036), (x + .013, -.219, .029)], [.0425, .0355, .0110], [.0310, .0250, .0120], up=(0, 0, 1), p=2.3, k=.003); m.plane(nz(v3(0, 1, -.35)), (x, -.140, .05), (x, -.17, .04, .10), k=.004)
    m.group('sole', k=.003); m.sweep([(x, .096, .0120), (x, .060, .0120), (x + .001, .010, .0140), (x + .003, -.040, .0130), (x + .006, -.100, .0110), (x + .010, -.160, .0110), (x + .013, -.222, .0135)], [.0200, .0340, .0330, .0360, .0440, .0370, .0090], [.0120, .0120, .0110, .0110, .0110, .0110, .0095], up=(0, 0, 1), p=4.5, n=44); m.group('heel', k=.003); m.sweep([(x, .098, .021), (x, .038, .021)], [.031, .034], [.0210, .0210], up=(0, 0, 1), p=5); m.group('strap', k=.002)
    for z, tilt in ((.400, .010), (.305, -.010), (.200, .012)): t = np.linspace(0, 2 * np.pi, 41); m.sweep(np.stack([X(z) + at('a', z) * 1.055 * np.sin(t), at('y', z) - at('b', z) * 1.055 * np.cos(t), z + tilt * np.cos(t)], 1), .0028, .0100, up=(0, 0, 1), raw=True, p=4., k=.0)
    m.group('buckle', k=.0015)
    for z, tilt in ((.400, .010), (.305, -.010), (.200, .012)): f = rad(62); c = v3(X(z) + at('a', z) * 1.10 * np.sin(f), at('y', z) - at('b', z) * 1.10 * np.cos(f), z + tilt * np.cos(f)); n = nz(v3(np.sin(f) / at('a', z), -np.cos(f) / at('b', z), 0)); s = np.cross((0, 0, 1), n); t = np.linspace(0, 2 * np.pi, 5) + np.pi / 4; m.sweep(c + n * .001 + (np.cos(t) * .0190)[:, None] * s + (np.sin(t) * .0190)[:, None] * v3(0, 0, 1), .0026, .0028, up=n, raw=True, p=3.5, k=.0); m.sweep([c + n * .003 - v3(0, 0, .013), c + n * .004 + v3(0, 0, .013)], .0020, .0020, up=n, k=.0)
    m.group('cuffb', k=.004); t = np.linspace(0, 2 * np.pi, 49); m.sweep(np.stack([X(.487) + .0650 * np.sin(t), .014 - .0690 * np.cos(t), .487 + .018 * np.cos(t)], 1), .0055, .0150, up=(0, 0, 1), raw=True, p=3.); m.mirror(False); return m


# ------------------------------------------------------------------ belts, vials, brass
WZ = 1.165


def belt_model():
    m = Model(); m.group('belt', k=.003); m.sweep(ringp(WZ, .1590, .1200, c=(0, .013), tilt=(0, .004)), .0058, .0250, up=(0, 0, 1), raw=True, p=4.5, k=.0); m.group('belt2', k=.003); m.sweep(ringp(1.118, .1800, .1410, c=(0, .013), tilt=(.022, .004)), .0050, .0130, up=(0, 0, 1), raw=True, p=4., k=.0); X, N = strap_path(); m.group('strap', k=.003); m.sweep(X, .0190, .0042, up=N, raw=True, p=4., k=.0)
    m.group('loops', k=.002)
    for c, d, n, s in vials(): m.sweep([c - d * .010 - s * .018 - n * .010, c - d * .010 - s * .0150 + n * .004, c - d * .010 + n * .0150, c - d * .010 + s * .0150 + n * .004, c - d * .010 + s * .018 - n * .010], .0062, .0022, up=v3(*[nz(q) for q in (-s, -s + n, n, s + n, s)]), p=3., n=26, k=.0)
    m.group('pouch', k=.006); P, q = hip(-128); m.ell(P + q * .020 + v3(0, 0, -.045), (.040, .022, .042), frame(x=np.cross((0, 0, 1), q), z=(0, 0, 1)), p=3.2, k=.0); m.group('flap', k=.003, g=.002, w=.003); m.ell(P + q * .023 + v3(0, 0, -.024), (.042, .0225, .024), frame(x=np.cross((0, 0, 1), q), z=(0, 0, 1)), p=3.4, k=.0); return m


_strap = None


def strap_path():
    """closed bandolier: over his right shoulder, across the chest to the left hip and back up"""
    global _strap
    if _strap is None:
        X, N = surf(D0 + .0045, [(-62, 1.688), (-48, 1.630), (-30, 1.555), (-10, 1.475), (12, 1.395), (36, 1.315), (64, 1.245), (96, 1.200), (126, 1.215), (152, 1.290), (176, 1.390), (200, 1.490), (222, 1.580), (246, 1.665)]); top, n = surf(D0 + .0045, [(-90, 1.66)]); C = np.vstack([X, [(-.098, .024, 1.722)], X[:1]]); Nn = np.vstack([N, [nz(v3(-.35, 0, 1))], N[:1]]); m = 120; k = len(C); s = np.linspace(0, 1, m); Q = catmull(np.vstack([C]), m); U = nz(np.stack([np.interp(s, np.linspace(0, 1, k), Nn[:, i]) for i in range(3)], 1)); _strap = Q, U
    return _strap


def vials():
    """places on the bandolier: centre, axis down along the glass, outwards, sideways"""
    X, N = strap_path(); T = nz(np.gradient(X, axis=0)); out = []
    for s in (.243, .288, .333, .378, .423): i = s * (len(X) - 1); f = lambda A: np.array([np.interp(i, np.arange(len(X)), A[:, k]) for k in range(3)]); n, t = nz(f(N)), nz(f(T)); d = np.cross(t, n); d = d * np.sign(-d[2]); d = nz(d + v3(0, 0, -.25)); d = nz(d - n * (d @ n)); out.append((f(X) + n * .0145, d, n, nz(np.cross(d, n))))
    return out


def hip(ph, z=1.112, r=(.186, .147)): q = v3(np.sin(rad(ph)), -np.cos(rad(ph)), 0); return v3(0, .013, z) + q * v3(r[0], r[1], 0), nz(q * v3(1 / r[0], 1 / r[1], 0))


def phial(m, c, d, n, s=1.):
    m.sweep([c - d * .034 * s, c - d * .024 * s, c - d * .016 * s, c + d * .026 * s, c + d * .040 * s], np.array([.0056, .0066, .0118, .0122, .0096]) * s, up=n, p=2., n=30, k=.0); m.plane(d, c + d * .0385 * s, (*c, .1), k=.005 * s)


def phial_cap(m, c, d, n, s=1.):
    m.sweep([c - d * .050 * s, c - d * .026 * s], np.array([.0084, .0088]) * s, up=n, p=2., k=.0); m.plane(-d, c - d * .0455 * s, (*c, .1), k=.002); m.plane(d, c - d * .0270 * s, (*c, .1), k=.002); t = np.linspace(0, 2 * np.pi, 25); e = np.cross(d, n); m.sweep(c + d * .022 * s + (np.cos(t)[:, None] * n + np.sin(t)[:, None] * e) * .0126 * s, .0014 * s, .0030 * s, up=d, raw=True, p=3., k=.0); m.sweep(c - d * .046 * s + (np.cos(t)[:, None] * n + np.sin(t)[:, None] * e) * .0068 * s, .0018 * s, .0018 * s, up=d, raw=True, k=.001)


def glass_model():
    m = Model()
    for i, (c, d, n, s) in enumerate(vials()): m.group(f'v{i}', k=.0); phial(m, c, d, n)
    return m


HANG = [(-34, .052, .92), (-47, .074, 1.05), (-61, .058, .86)]                                  # small bottles that swing from the second belt: angle, length of the string, size


def hanger(i):
    ph, l, s = HANG[i]; P, q = hip(ph, 1.118 + .022 * np.sin(rad(ph)) - .010, (.190, .151)); P = P + q * .010; return P, q, l, s


def bottles_model():
    m = Model()
    for i in range(3): P, q, l, s = hanger(i); m.group(f'b{i}', k=.0); phial(m, P - v3(0, 0, l + .034 * s), v3(0, 0, -1), q, s)
    return m


FLASK = 138; FLR = .043


def flask_at(): P, q = hip(FLASK, 1.118 + .022 * np.sin(rad(FLASK)) - .010, (.192, .153)); return P + q * .012, q, v3(0, 0, -.108)


def flask_model(): m = Model(); P, q, o = flask_at(); c = P + o; m.group('flask', k=.012); m.ell(c, FLR, k=.0); m.sweep([c + v3(0, 0, FLR * .8), c + v3(0, 0, FLR * 1.45)], [.013, .012], up=q, k=.01); m.sweep([c - v3(0, 0, FLR * .7), c - v3(0, 0, FLR * 1.35)], [.026, .004], up=q, k=.02); return m


def cage_model():
    """bone ribs around the flask"""
    m = Model(); P, q, o = flask_at(); c = P + o; e = np.cross((0, 0, 1), q)
    for i in range(7): a = 2 * np.pi * i / 7 + .3; r = q * np.cos(a) + e * np.sin(a); m.group(f'rib{i}', k=.003); m.sweep([c + r * .010 + v3(0, 0, FLR * 1.34), c + r * FLR * .72 + v3(0, 0, FLR * .98), c + r * FLR * 1.13 + v3(0, 0, .002), c + r * FLR * .80 - v3(0, 0, FLR * .88), c + r * .008 - v3(0, 0, FLR * 1.52)], [.0035, .0046, .0052, .0040, .0016], [.0030, .0036, .0040, .0032, .0014], up=np.array([v3(0, 0, 1), r, r, r, v3(0, 0, -1)]), p=2.3, n=36, k=.0)
    m.group('sting', k=.004); m.sweep([c - v3(0, 0, FLR * 1.42), c - v3(0, 0, FLR * 1.85), c - v3(0, 0, FLR * 2.25) + q * .006], [.0085, .0055, .0007], up=q, k=.0); return m


def clasp_at(): X, n = surf(D0 + .0190, [(0, 1.618)]); return X[0], n[0]


def buttons_model():
    """everything of brass that belongs to the clothes"""
    m = Model(); X, N = surf(.0095, [(0, z) for z in (1.530, 1.475, 1.420, 1.365, 1.310, 1.255, 1.205)]); m.group('small', k=.001); [(m.ell(x, (.0068, .0068, .0036), frame(x=(1, 0, 0), z=n), k=.0), m.ell(x + n * .003, (.0038, .0038, .0022), frame(x=(1, 0, 0), z=n), k=.0006)) for x, n in zip(X, N)]
    Y, M = surf(D0 + .0055, [(s * a, z) for s in (1, -1) for a, z in ((38.5, 1.405), (34.5, 1.335), (31, 1.265))]); m.group('big', k=.0015)
    for x, n in zip(Y, M): F = frame(x=(1, 0, 0), z=n); m.ell(x, (.0112, .0112, .0045), F, k=.0); t = np.linspace(0, 2 * np.pi, 33); m.sweep(x + n * .0028 + (np.cos(t)[:, None] * F[:, 0] + np.sin(t)[:, None] * F[:, 1]) * .0092, .0016, .0016, up=n, raw=True, k=.0008); m.ell(x + n * .0040, (.0036, .0036, .0022), F, k=.0006)
    m.group('caps', k=.001); [phial_cap(m, c, d, n) for c, d, n, s in vials()]; c = v3(0, .013 - .1262, WZ + .004); m.group('plate', k=.002); t = np.linspace(0, 2 * np.pi, 7) + np.pi / 6; m.sweep(c + np.stack([np.cos(t) * .036, -.002 + 0 * t, np.sin(t) * .034], 1), .0042, .0045, up=(0, -1, 0), raw=True, p=3.5, k=.0); m.ell(c + v3(0, -.002, 0), (.0150, .0060, .0165), k=.0)
    for s in (1, -1):
        for a, l in ((52, .030), (12, .034), (-28, .031), (-62, .026)): d = v3(s * np.cos(rad(a)), 0, np.sin(rad(a))); m.sweep([c + d * .010 + v3(0, -.004, 0), c + d * l * .60 + v3(0, -.0085, .004), c + d * l + v3(0, -.004, -.002)], [.0028, .0024, .0016], up=(0, -1, 0), k=.0008, n=16)
    P, n = clasp_at(); m.group('clasp', k=.0015); F = frame(x=(1, 0, 0), z=n); t = np.linspace(0, 2 * np.pi, 41); m.sweep(P + (np.cos(t)[:, None] * F[:, 0] * .0205 + np.sin(t)[:, None] * F[:, 1] * .0245), .0036, .0042, up=n, raw=True, p=3., k=.0)
    for s in (1, -1):
        for a, l in ((40, .046), (8, .060), (-24, .052), (-54, .040)): d = F[:, 0] * s * np.cos(rad(a)) + F[:, 1] * np.sin(rad(a)); m.sweep([P + d * .020 + n * .001, P + d * l * .62 + n * .009 + F[:, 1] * .006, P + d * l - n * .001 - F[:, 1] * .004], [.0034, .0030, .0010], up=n, k=.001, n=18)
    ph = np.linspace(-141, 141, 90); m.group('torque', k=.002); C = np.stack([np.sin(rad(ph)) * .1520, .026 + np.cos(rad(ph)) * .1440, 1.6905 + .004 * np.cos(rad(ph))], 1)
    for j in range(3): a = ph / 180 * np.pi * 13 + 2 * np.pi * j / 3; o = nz(C - (0, .026, 1.69)); m.sweep(C + o * (np.cos(a) * .0052)[:, None] + np.sin(a)[:, None] * v3(0, 0, .0052), .0058, .0058, up=(0, 0, 1), n=180, k=.0)
    for s in (0, -1): e = C[s]; T = nz(C[s] - C[1 if s == 0 else -2]); m.ell(e + T * .004, .0125, k=.002); m.sweep([e + T * .010, e + T * .030 + v3(0, 0, -.006), e + T * .044 + v3(0, 0, -.020)], [.0080, .0055, .0008], up=(0, 0, 1), k=.002, n=14)
    return m


def gem_model(): m = Model(); P, n = clasp_at(); m.group('gem', k=.0); m.ell(P, (.0185, .0225, .0100), frame(x=(1, 0, 0), z=n), k=.0); return m


def trinket_model():
    """brass and strings of the hanging things"""
    m = Model()
    for i in range(3): P, q, l, s = hanger(i); c = P - v3(0, 0, l + .034 * s); m.group(f'b{i}', k=.001); phial_cap(m, c, v3(0, 0, -1), q, s); m.sweep([P + v3(0, 0, .010), P - v3(0, 0, l * .5), P - v3(0, 0, l - .010 * s)], .0016, up=q, k=.0); t = np.linspace(0, 2 * np.pi, 21); e = np.cross((0, 0, 1), q); m.sweep(P + (np.cos(t)[:, None] * v3(0, 0, 1) + np.sin(t)[:, None] * q) * .0065, .0015, .0015, up=e, raw=True, k=.0)
    P, q, o = flask_at(); c = P + o; e = np.cross((0, 0, 1), q); m.group('flaskcap', k=.0015); m.sweep([c + v3(0, 0, FLR * 1.30), c + v3(0, 0, FLR * 1.42), c + v3(0, 0, FLR * 1.62)], [.0165, .0172, .0100], up=q, k=.0, n=16); t = np.linspace(0, 2 * np.pi, 25)
    for k in range(3): a, b = (q, e) if k % 2 == 0 else (e, q); m.sweep(c + v3(0, 0, FLR * 1.62 + .0065 + .0125 * k) + (np.cos(t)[:, None] * v3(0, 0, 1) * 1.25 + np.sin(t)[:, None] * a) * .0070, .0017, .0017, up=b, raw=True, k=.0)
    return m


# ------------------------------------------------------------------ skirts of the coat
PANEL = [dict(a=(11, 187), nu=46, nv=26, L=([11, 40, 90, 140, 187], [.70, .77, .86, .93, .95]), ch=[15, 46, 80, 115, 150, 181], K=5, seed=1), dict(a=(173, 349), nu=46, nv=26, L=([173, 220, 270, 320, 349], [.945, .92, .85, .76, .70]), ch=[179, 210, 245, 280, 314, 345], K=5, seed=2)]
HANGZ = .050


def panel_point(i, ph, s, fold=True):
    """point of panel i: angle (degrees), distance below the waist (m)"""
    ph, s = np.broadcast_arrays(np.asarray(ph, float), np.asarray(s, float)); q = rad(ph); a = .1490 + .190 * s ** .86; b = .1095 + .198 * s ** .86; e = PANEL[i]['a']; w = np.clip(np.minimum(ph - e[0], e[1] - ph) / 14, 0, 1); qq = q if i == 0 else 2 * np.pi - q; f = (.0012 + .034 * s ** .95) * (.45 + .55 * w) * (np.sin(qq * 7.0 + 1.0 + .3 * i + .8 * np.sin(qq * 2.1)) + .35 * np.sin(qq * 14.6 + 2.0 * s * 3)) if fold else 0.; o = .0035 if i == 0 else 0.
    return np.stack([np.sin(q) * (a + f + o), .013 - np.cos(q) * (b + f + o), WZ - s + .02 * s * np.cos(qq * 3)], -1)


def panel(i):
    p = PANEL[i]; u = np.linspace(0, 1, p['nu']); v = np.linspace(0, 1, p['nv']) ** .95; ph = p['a'][0] + (p['a'][1] - p['a'][0]) * u; L = np.interp(ph, *p['L']) - .012 * np.abs(np.sin(rad(ph) * 7.0 + 1.1 * i)); P = panel_point(i, np.repeat(ph[None], len(v), 0), v[:, None] * L[None]); q = rad(ph); N = np.repeat(np.stack([np.sin(q), -np.cos(q), 0 * q], 1)[None], len(v), 0); V, T, A = sheet(P, N, .0050); return V, T, np.column_stack([A, np.tile(np.repeat(v, p['nu']) * np.tile(L, len(v)), 2), np.tile(np.tile(ph, len(v)), 2), np.full(len(V), i)])


def panel_chain(i, c): p = PANEL[i]; ph = p['ch'][c]; L = float(np.interp(ph, *p['L'])); return np.array([panel_point(i, ph, s, False) for s in np.linspace(HANGZ, L, p['K'] + 1)])


# ------------------------------------------------------------------ the cane (own space: z along the shaft, origin where the fist holds it)
CANE = v3(-1.10, .05, .985); KNOB, TIP = .066, -.985; KR = .0265


def cane_model():
    """a spider's leg in disguise: three bone plates with flared lips, a black claw at the end"""
    from orrik_model import bands
    m = Model(); m.push(t=CANE); m.push(s=.125); P, Q = v3(0, 0, -.48), v3(0, 0, -6.48); ax = axis(P, Q, (0, -1, 0)); d, u, at = ax; m.group('core', k=.02); m.sweep([at(-.02), at(.5), at(1.02)], [.092, .084, .078], up=u, n=20); bands(m, ax, [(.0, .37, .104, .112), (.33, .69, .098, .105), (.65, 1.0, .090, .096)], 'plate', low=-.5, slant=.22, g=.006, keel=.22, chips=1, seed=5); m.pop()
    m.group('claw', k=.006); m.sweep([(0, 0, -.800), (0, -.0035, -.850), (0, -.0045, -.915), (0, 0, TIP)], [.0098, .0098, .0066, .0012], [.0104, .0108, .0070, .0012], up=(0, -1, 0), p=2., n=30, k=.0); m.sweep([(0, .004, -.825), (0, .020, -.858), (0, .026, -.900)], [.0060, .0042, .0006], up=(1, 0, 0), k=.006, n=18); m.group('collar', k=.0015, g=.0015, w=.002); m.sweep([(0, 0, -.795), (0, 0, -.812), (0, 0, -.832)], [.0128, .0140, .0136], up=(0, -1, 0), p=2.2, k=.0); m.plane((0, 0, 1), (0, 0, -.800), (0, 0, -.81, .05), k=.002); m.plane(nz(v3(0, .35, -1)), (0, 0, -.828), (0, 0, -.81, .05), k=.002)
    m.group('grip', k=.0015); m.sweep([(0, 0, -.064), (0, 0, -.058), (0, 0, -.015), (0, 0, .024), (0, 0, .028)], [.0118, .0132, .0136, .0132, .0120], up=(0, -1, 0), p=2., k=.0); m.pop(); return m


def canebrass_model():
    m = Model(); m.push(t=CANE); t = np.linspace(0, 2 * np.pi, 33); m.group('collar', k=.0015); m.sweep([(0, 0, .024), (0, 0, .031), (0, 0, .037), (0, 0, .043)], [.0148, .0165, .0142, .0170], up=(0, -1, 0), n=30, k=.0)
    for z, r, h in ((.0265, .0158, .0028), (-.0620, .0150, .0034), (-.0700, .0142, .0020)): m.sweep(np.stack([r * np.cos(t), r * np.sin(t), np.full(33, z)], 1), .0020, h, up=(0, 0, 1), raw=True, p=3., k=.0)
    for i in range(6): a = 2 * np.pi * i / 6 + .52; r = v3(np.sin(a), -np.cos(a), 0); m.group(f'leg{i}', k=.0012); K = v3(0, 0, KNOB); m.sweep([r * .0125 + v3(0, 0, .038), K + r * KR * .98 - v3(0, 0, .0130), K + r * KR * 1.10 + v3(0, 0, .0015), K + r * KR * .82 + v3(0, 0, .0185)], [.0034, .0033, .0029, .0008], [.0030, .0028, .0024, .0008], up=np.array([r, r, r, nz(r + v3(0, 0, 1))]), p=2.2, n=30, k=.0)
    m.pop(); return m


def knob_model(): m = Model(); m.push(t=CANE); m.group('knob', k=.0); m.ell((0, 0, KNOB), (KR, KR, KR * 1.04), k=.0); m.pop(); return m


BONE, TEALC, BRASS, DARK, COAT, AMBER, SKIN, LEATHER = (.62, .52, .36), (.045, .20, .21), (.55, .36, .12), (.035, .036, .045), (.05, .23, .24), (1.0, .48, .06), (.36, .33, .30), (.10, .055, .03)
PARTS = dict(mask=(mask_model, .0024, BONE), jaw=(jaw_model, .0022, BONE), lens=(lens_model, .0022, AMBER), rim=(rim_model, .0014, BRASS), hood=(hood_model, .0030, COAT), scarf=(scarf_model, .0032, DARK), vest=(vest_model, .0045, DARK), coat=(coat_model, .0036, COAT), sleeve=(sleeve_model, .0034, COAT), arm=(arm_model, .0034, SKIN), hand=(lambda: hands_model()[0], .0026, SKIN), mantle=(mantle_model, .0034, COAT), trouser=(trouser_model, .0050, DARK), boot=(boot_model, .0036, LEATHER), belt=(belt_model, .0024, LEATHER), glass=(glass_model, .0018, AMBER), bottles=(bottles_model, .0018, AMBER), flask=(flask_model, .0028, AMBER), cage=(cage_model, .0020, BONE), buttons=(buttons_model, .0014, BRASS), gem=(gem_model, .0018, AMBER), trinket=(trinket_model, .0013, BRASS), cane=(cane_model, .0024, BONE), canebrass=(canebrass_model, .0014, BRASS), knob=(knob_model, .0020, AMBER))
MIRROR = ('sleeve', 'arm')
SHEETS = dict(quills=(lambda: [quills()[:2]], BONE), panels=(lambda: [panel(i)[:2] for i in (0, 1)], COAT))


def clay(only=None):
    try: D = pickle.load(open('out/apo/clay.pkl', 'rb'))
    except Exception: D = {}
    for k, (f, h, c) in PARTS.items():
        if only and k not in only: continue
        t = time.time(); V, F, N = f().mesh(h, verbose=False); T = np.concatenate([F[:, [0, 1, 2]], F[:, [0, 2, 3]]]); f_ = np.array([-1., 1, 1]); V, T, N = (np.vstack([V, V * f_]), np.vstack([T, T[:, ::-1] + len(V)]), np.vstack([N, N * f_])) if k in MIRROR else (V, T, N); D[k] = (V, T, N, c); print(f'{k:9s} {len(T):7d} tris  z {V[:, 2].min():.2f}..{V[:, 2].max():.2f}  {time.time() - t:.1f}s', flush=True)
    for k, (f, c) in SHEETS.items():
        if only and k not in only: continue
        VV, TT, o = [], [], 0
        for V, T in f(): VV.append(V); TT.append(T + o); o += len(V)
        V, T = np.concatenate(VV), np.concatenate(TT); D[k] = (V, T, tp.tnormals(V, T), c); print(k, len(T))
    pickle.dump(D, open('out/apo/clay.pkl', 'wb'))


if __name__ == '__main__': clay(sys.argv[1].split(',') if len(sys.argv) > 1 and sys.argv[1] != '-' else None)
