"""colours of Rovan. MODE '' = everyday form, 'R' = ritual form: glazed porcelain skin, cobalt brushwork, cracks mended with glowing gold, the coat turned to midnight blue.
every painter returns colour (sRGB), roughness, metal, relief in metres and, if there is any, light of its own"""
import numpy as np
from paint import *
from sdf import catmull
import rovan_model as G
MODE = ''; unit = G.nz
HOLES = ('socket', 'open', 'crease', 'nostril', 'mouth', 'earhole', 'face', 'in', 'armR', 'armL', 'hem', 'cut', 'sternum', 'throat', 'neckline', 'hole')
IVORY, NAVY, NAVY2, GOLD, SAF, SLATE = rgb(.870, .825, .735), rgb(.085, .115, .225), rgb(.150, .200, .345), rgb(.840, .620, .265), rgb(.870, .520, .125), rgb(.150, .165, .210)
NIGHT, COB, PORC, GLOW = rgb(.052, .062, .125), rgb(.055, .150, .470), rgb(.915, .925, .940), rgb(1., .70, .24)
rit = lambda: MODE == 'R'
which = lambda X, S: np.array(S['names'])[groups_at(S['prog'], X, [i for i, k in enumerate(S['names']) if k in HOLES])]
ln = lambda d, w, s=.0006: ss(w + s, w - s, np.abs(d))                                                            # soft line of half width w


def attr(S, k=0): A = S['attr'][S['weld']][:, k]; return (A[S['tris'][S['tri']]] * S['w']).sum(1)


def aof(S, lo=.68): return (lo + (1 - lo) * (1. if S['ao'] is None else S['ao'])) * np.ones(len(S['tri']))


# ------------------------------------------------------------------ patterns
def scales(a, b, R, rows=3):
    """rows of overlapping arcs along a, growing from b = 0 upwards; 1 on the lines"""
    r = np.full(len(a), 9.); dy = R * .52
    for j in range(rows):
        q = .5 * (j % 2); cx = (np.round(a / (2 * R) - q) + q) * 2 * R; d = np.hypot(a - cx, b - j * dy); m = (d < R) & (r > 8) & (b > j * dy - 1e-9); r = np.where(m, d, r)
    t = r / R; return np.where(t < 1, np.maximum.reduce([ss(.86, .92, t), ln(t - .62, .055, .03), ln(t - .30, .055, .03)]), 0.)


def crescent(u, v, R, off, k=.84):
    """signed depth inside a crescent (metres): positive inside"""
    return np.minimum(R - np.hypot(u, v), np.hypot(u - off[0], v - off[1]) - R * k)


def crack(X, f=13., seed=3, dens=.0):
    """edges of shards in some places only"""
    Y = X + np.stack([fbm(X, 9, 3, 11), fbm(X, 9, 3, 12), fbm(X, 9, 3, 13)], 1) * .035; c = cells(Y, f, seed); w = .022 + .024 * ss(-.2, .3, fbm(X, 25, 2, 14)); return ss(w * 1.5, w * .6, c[:, 1] - c[:, 0]) * ss(-.02, .10, fbm(X, 5.5, 3, 21 + seed) + dens)


# ------------------------------------------------------------------ skin and porcelain
def skin(X, n, S, r=.014, ink=None, dens=0., f=13.):
    P = S['prog']; cr = crevice(P, X, n, r, 3); a = fbm(X, 13, 4, 2); b = fbm(X, 55, 3, 5); ao = aof(S, .70)
    if rit():
        c = mix(PORC, rgb(.800, .845, .915), np.clip(.35 + .9 * a, 0, 1) * .55); c = mix(c, rgb(.430, .530, .760), np.clip(cr * 1.25, 0, 1) * .70); ro = .17 + .10 * cr + .05 * b; h = .00008 * b; me = np.zeros(len(X)); em = np.zeros((len(X), 3), np.float32)
        if ink is not None: q = np.clip(ink, 0, 1) * (.80 + .35 * b); c = mix(c, COB * (.85 + .5 * fbm(X, 30, 3, 8))[:, None], np.clip(q, 0, 1) * .95)
        k = crack(X, f, 3, dens); c = mix(c, rgb(.10, .13, .25), ss(.02, .35, k) * (1 - k) * .5); c = mix(c, rgb(.97, .73, .31), k); return c * ao[:, None], ro + .10 * k, me + k, h + .00045 * k, GLOW * k[:, None] * .85
    c = mix(rgb(.800, .590, .485), rgb(.895, .720, .610), ss(-.32, .30, a + .25 * b)); c = mix(c, rgb(.700, .375, .305), np.clip(cr * 1.2, 0, 1) * .62)
    if ink is not None: c = mix(c, rgb(.120, .165, .300), np.clip(ink, 0, 1) * (.74 + .25 * b))
    return c * ao[:, None], .50 + .06 * b + .10 * cr, 0., .00010 * b + .00004 * fbm(X, 620, 2, 6), None


HAIRC = lambda: rgb(.066, .072, .112) if not rit() else rgb(.040, .046, .085)
UP = ([0, .0018, .0062, .0145, .0232], [1.6924, 1.6928, 1.6941, 1.6912, 1.6870]); LO = ([0, .0045, .0120, .0200, .0236], [1.6757, 1.6760, 1.6779, 1.6826, 1.6860]); MID = ([0, .0140, .0240], [1.6851, 1.6856, 1.6862])


def head(X, n, S):
    w = which(X, S); ax, x, y, z = np.abs(X[:, 0]), X[:, 0], X[:, 1], X[:, 2]; j = fbm(X, 40, 3, 31); ink = np.zeros(len(X)); fr = y < -.045
    cs = crescent(x - .0485, z - 1.7135, .0088, (.0042, .0034), .80); ink = np.maximum(ink, ss(-.0002, .0006, cs) * (x > .03) * fr)
    if rit():
        qe = np.hypot((ax - .0335) / .0200, (z - 1.7410) / .0120); ink = np.maximum(ink, ln(qe - 1.34 - .10 * j, .055 + .035 * ss(.02, .06, ax), .03) * fr); ink = np.maximum(ink, ss(-.0002, .0006, crescent(x, z - 1.8020, .0150, (0, .0052), .84)) * fr)
        for q0, r in ((1.7815, .0030), (1.7735, .0022), (1.7672, .0015)): ink = np.maximum(ink, ss(r + .0005, r - .0003, np.hypot(x, z - q0)) * fr)
        cx = .0360 + .10 * np.clip(1.722 - z, 0, 1) * .35; ink = np.maximum(ink, ln(ax - cx, .0012 * ss(1.672, 1.700, z), .0004) * ss(1.7270, 1.7240, z) * ss(1.668, 1.672, z) * fr)
        for q0, dx, r in ((1.7120, .0068, .0019), (1.7010, .0072, .0016), (1.6900, .0070, .0013)): ink = np.maximum(ink, ss(r + .0005, r - .0003, np.hypot(ax - cx - dx * .75, (z - q0) * .7)) * fr)
        for z0, wd in ((1.6060, .0030), (1.5960, .0011), (1.5820, .0011), (1.5720, .0030)): ink = np.maximum(ink, ln(z - z0 + .22 * (y - .02) * 1., wd, .0005) * (w == 'neck'))
        ink = np.maximum(ink, scales(np.arctan2(x, -(y - .02)) * .050, (z - 1.5835 + .22 * (y - .02)) * 1.0, .0070, 2) * ss(1.5820, 1.5830, z + .22 * (y - .02)) * ss(1.5955, 1.5945, z + .22 * (y - .02)) * (w == 'neck'))
    c, ro, me, h, em = skin(X, n, S, .012, ink, dens=.05, f=17.); m = ss(-.0007, .0010, z - np.interp(ax, *LO)) * ss(-.0007, .0010, np.interp(ax, *UP) - z) * (y < -.072) * (ax < .0240); mid = np.exp(-((z - np.interp(ax, *MID)) / .0009) ** 2) * (y < -.070) * (ax < .0245)
    if rit(): c = mix(c, COB, m * .80); c = mix(c, rgb(.02, .04, .16), mid)
    else:
        g = lambda p, r, k: np.exp(-(((ax - p[0]) ** 2 + (y - p[1]) ** 2 + (z - p[2]) ** 2) / r ** 2)) * k
        c = mix(c, rgb(.840, .455, .380), g((.046, -.052, 1.7130), .021, .34) + g((0, -.104, 1.7160), .012, .36) + g((.079, .016, 1.744), .026, .34)); c = mix(c, rgb(.560, .330, .290), np.exp(-(((ax - .0330) / .024) ** 2 + ((z - 1.7490) / .0090) ** 2)) * fr * .42); c = mix(c, rgb(.600, .420, .400), np.exp(-(((ax - .0330) / .020) ** 2 + ((z - 1.7285) / .0055) ** 2)) * fr * .30)
        c = mix(c, rgb(.610, .500, .480), ss(1.702, 1.680, z) * ss(-.005, -.040, y) * (1 - m) * .20 * (1 + .8 * j)); c = mix(c, rgb(.690, .390, .350), m * .62); c = mix(c, rgb(.215, .095, .090), mid * .90); ro = ro - .12 * m
    d = (X - G.HC) / G.HR; el = np.degrees(np.arcsin(np.clip(d[:, 2] / np.linalg.norm(d, axis=1), -1, 1))); az = np.degrees(np.arctan2(d[:, 0], -d[:, 1])); s = ss(-1., 6., el - np.interp(np.abs(az), *G.HL) + 9 * j) * (np.linalg.norm(d, axis=1) > .8) * (w != 'ear') * (y > -.088); c = mix(c, HAIRC(), s * .92)
    br = np.isin(w, ('browhair',)); st = ridge(X * (1.0, 1., 2.6), 260, 2, 9); c = np.where(br[:, None], HAIRC() * (.65 + .7 * st)[:, None], c); la = w == 'lash'; c = np.where(la[:, None], rgb(.030, .028, .042), c); hid = br | la; me = np.where(hid, 0, me); em = None if em is None else em * (~hid)[:, None] * (1 - s)[:, None]; return c, np.where(la, .35, ro), me * (1 - s), h * (1 - s) + br * .0003 * st, em


def eyes(X, n, S):
    sx = np.where(X[:, 0] > 0, 1., -1.); e = G.EYE * np.stack([sx, np.ones(len(X)), np.ones(len(X))], 1); d = unit(X - e); g = unit(np.stack([sx * -.010, np.full(len(X), -1.), np.full(len(X), -.012)], 1)); r = unit(np.cross(g, (0, 0, 1.)) * 1.); u = np.cross(r, g); a = (d * r).sum(1); b = (d * u).sum(1); q = np.hypot(a, b) / .470; q = np.where((d * g).sum(1) > 0, q, 9.); th = np.arctan2(b, a); fib = fbm(np.stack([np.cos(th) * 9, np.sin(th) * 9, q * 1.5], 1), 1.6, 3, 4); v = b / .47
    if rit(): c0, c1, rg, pu = rgb(.760, .400, .060), rgb(1., .840, .380), rgb(.200, .090, .020), rgb(.060, .030, .020)
    else: c0, c1, rg, pu = rgb(.110, .240, .370), rgb(.500, .745, .830), rgb(.030, .060, .120), rgb(.012, .016, .030)
    c = mix(c0, c1, np.clip(ss(.75, -.85, v) * .95 + .55 * fib, 0, 1)); c = mix(c, c1 * 1.08, ln(q - .55, .05, .06) * .45); c = mix(c, rg, ss(.78, .97, q)); c = mix(c, pu, ss(.40, .34, q)); sc = mix(rgb(.930, .928, .920), rgb(.560, .560, .640), ss(.10, .42, b)); sc = mix(sc, rgb(.80, .60, .56), ss(.55, .95, np.abs(a)) * .35); ir = ss(1.03, .99, q); c = mix(sc, c, ir)
    c = mix(c, c * .38, ir * ss(.10, .85, v)); hl = np.maximum(ss(.200, .165, np.hypot(a + .175, (b - .185) * 1.05)), ss(.085, .060, np.hypot(a - .165, b + .200)) * .8); c = mix(c, rgb(1., 1., 1.), hl); em = (c * (ir * ss(.36, .42, q))[:, None] * .75 + hl[:, None] * .6) if rit() else None; return c, .06 + .10 * (1 - ir), 0, None, em


# ------------------------------------------------------------------ hair
def locks(X, n, S, s, r=.010, tip=None):
    cr = crevice(S['prog'], X, n, r, 3); t = ss(-.30, .32, s); lo, hi = (rgb(.034, .037, .062), rgb(.150, .165, .250)) if not rit() else (rgb(.024, .028, .055), rgb(.105, .125, .225)); c = mix(lo, hi, t * .85); c = c * (1 - .62 * np.clip(cr * 1.15, 0, 1))[:, None] * aof(S, .55)[:, None]; em = None
    if tip is not None:
        if rit(): q = np.clip(tip + .35 * s, 0, 1); c = mix(c, mix(rgb(.60, .35, .08), rgb(1., .80, .38), t), q); em = GLOW * (q ** 2 * .30 * (.4 + .6 * t))[:, None]
        else: c = mix(c, rgb(.215, .255, .375), np.clip(tip, 0, 1) * .45 * (.4 + .6 * t))
    return c, .36 + .12 * (1 - t), 0, .00045 * s, em


def hair(X, n, S):
    d = unit((X - G.HC) / G.HR); td = unit((G.TIE - G.HC) / G.HR); a = unit(np.cross(td, (1., 0, 0))); b = np.cross(td, a); om = np.arccos(np.clip(d @ td, -1, 1)); az = np.arctan2(d @ b, d @ a); s = fbm(np.stack([np.cos(az) * 13, np.sin(az) * 13, om * 1.1], 1), 3.2, 4, 3); c, ro, me, h, em = locks(X, n, S, s, .010); g = np.exp(-((om - 1.18 - .10 * s) / .13) ** 2) * ss(-.15, .30, s) * ss(.1, .5, n[:, 2]); c = mix(c, rgb(.370, .425, .580) if not rit() else rgb(.62, .50, .30), g * .55); return c, ro, me, h, em


def strand(X): return fbm(X * (1, 1, .050), 210, 4, 3)


def bangs(X, n, S): s = strand(X); return locks(X, n, S, s, .006, ss(1.73, 1.64, X[:, 2]))


def tail(X, n, S): s = strand(X); return locks(X, n, S, s, .012, ss(1.42, 1.02, X[:, 2]))


# ------------------------------------------------------------------ body
def torso(X, n, S):
    ink = None
    if rit():
        x, y, z = X[:, 0], X[:, 1], X[:, 2]; f = y < .0; ink = np.maximum.reduce([ln(np.abs(x) - .0030, .0009, .0004) * ss(1.300, 1.310, z) * ss(1.468, 1.460, z), ss(-.0002, .0007, crescent(x, z - 1.4350, .0170, (0, .0065), .80))]) * f
        for z0, r in ((1.402, .0044), (1.384, .0036), (1.368, .0029)): ink = np.maximum(ink, ss(r + .0005, r - .0004, np.hypot(x, (z - z0) * .7)) * f)
        for k in (1, 2, 3): ink = np.maximum(ink, ln(np.hypot(x, z - 1.520) - .062 - .012 * k, .0016 if k == 2 else .0008, .0004) * f)
    return skin(X, n, S, .03, ink, f=11.)


def around(X): y0, z0 = G.S0[1:]; return np.abs(X[:, 0]), np.arctan2(X[:, 2] - z0, -(X[:, 1] - y0)), np.hypot(X[:, 1] - y0, X[:, 2] - z0)


def arm_ink(X):
    x, th, r = around(X); m = np.maximum.reduce([ln(x - q, w, .0005) for q, w in ((.298, .0040), (.3075, .0011), (.3905, .0011), (.4000, .0040))]); wv = .349 + .0215 * np.sin(5 * th); m = np.maximum(m, ln(x - wv, .0015, .0005)); m = np.maximum(m, ln(x - .349 + .0215 * np.sin(5 * th), .0015, .0005))
    k = np.round((th * 5 / np.pi)); dt = (th - k * np.pi / 5) * .045; m = np.maximum(m, ss(.0042, .0032, np.hypot(dt, x - .349))); return m


def bandage(X, S, n, a, base=None):
    """wound cloth strip; a: metres along the limb, slanted"""
    f = a / .0175; k = np.floor(f); u = f - k; b = fbm(X, 24, 3, 9); th = np.sin((X[:, 0] + X[:, 1] * 1.3 + X[:, 2]) * 2300) * np.sin((X[:, 0] - X[:, 1] * 1.3 - X[:, 2]) * 2300); ed = ss(.0, .10, u) * ss(1., .97, u); c = (rgb(.800, .745, .640) if base is None else base) * (.86 + .30 * b + .06 * np.sin(k * 2.7))[:, None] * (.62 + .38 * ed)[:, None]; c = mix(c, rgb(.46, .37, .27), ss(.05, .45, fbm(X, 9, 4, 17)) * .40); return c * aof(S)[:, None], .88, 0, .0011 * ss(0, .16, u) * (1 - .55 * u) + .00010 * th, None


def arm(X, n, S):
    c, ro, me, h, em = skin(X, n, S, .02, arm_ink(X), f=12.); x, th, r = around(X); w = (x > .5595) & (x < .7275); c2, r2, m2, h2, _ = bandage(X, S, n, x + .010 * np.cos(th) + .0006 * fbm(X, 30, 2, 3)); k = w[:, None]; return np.where(k, c2, c), np.where(w, r2, ro), np.where(w, 0, me), np.where(w, h2, h), None if em is None else em * ~k


def hand(X, n, S):
    w = which(X, S); x = (np.abs(X[:, 0]) - G.WRI[0]) / G.HAND_L; ink = None; nail = w == 'nails'
    if rit():
        ink = np.zeros(len(X)); y = -(X[:, 1] - G.WRI[1]) / G.HAND_L; up = n[:, 2] > -.2
        for q, d in ((.085, .0035), (.125, .0012)): ink = np.maximum(ink, ln((x - q) * G.HAND_L, d, .0005))
        for f, b in G.human.MCP.items():
            for l, d in ((.085, .0018), (.125, .0009), (.300, .0014)): ink = np.maximum(ink, ln((x - b[0] - l) * G.HAND_L, d, .0004) * (np.abs(y - b[1]) < .09) * (w == 'f' + f))
        ink = np.maximum(ink, ss(-.0003, .0008, crescent((x - .285) * G.HAND_L, (y - .005) * G.HAND_L, .0150, (.0060, 0), .80)) * up)
    c, ro, me, h, em = skin(X, n, S, .008, ink, dens=.02, f=20.)
    if not rit(): kn = np.exp(-((x - .47) / .035) ** 2) * ss(.1, .6, n[:, 2]); c = mix(c, rgb(.835, .490, .420), kn * .30 + ss(.62, .90, x) * .22 + ss(.2, .9, -n[:, 2]) * .18)
    nc = rgb(.900, .700, .640) if not rit() else rgb(.93, .69, .28); c = np.where(nail[:, None], nc * aof(S)[:, None], c); wr = ridge(X * (3.4, 1, 1), 55, 2, 4) * ss(.1, .6, n[:, 2]); return c, np.where(nail, .24, ro), np.where(nail, .85 if rit() else 0, me), h + np.where(nail, 0, .00012 * (wr - .5)), em


# ------------------------------------------------------------------ cloth
def cloth(X, n, S, base, worn=1., r=.022, f=1500., dirt=.35):
    a = fbm(X, 5, 4, 2); b = fbm(X, 34, 3, 9); q = X[:, 0] * .9 + X[:, 1] * .7; tw = np.sin((q + X[:, 2]) * f) * np.sin((q - X[:, 2]) * f); c = base * (.94 + .26 * a + .13 * b)[:, None]
    if S['prog'] is not None: cr = crevice(S['prog'], X, n, r, 3); ed = ss(.10, .55, -hollow(S['prog'], X, n, r * .3))
    else: cr = ed = np.zeros(len(X))
    c = c * (1 - .42 * cr)[:, None]; c = mix(c, np.minimum(base * 1.25 + .06, 1), ed * .35 * worn); c = mix(c, base * rgb(.62, .52, .42), ss(.08, .46, fbm(X, 3.4, 4, 77)) * dirt * worn); return c * aof(S)[:, None], .86 + .06 * a, 0., .00012 * tw + .0005 * b, None


COAT = lambda: NIGHT * 1.25 if rit() else IVORY
TRIM = lambda: rgb(.235, .260, .400) if rit() else NAVY
LINE = lambda: rgb(.300, .190, .070) if rit() else NAVY2


def thread(o, X, m, col=None, h=.0004, rgh=.42):
    """raised metallic thread where m = 1"""
    c, ro, me, hh, em = o; m = np.clip(m, 0, 1) * ss(-.48, -.22, fbm(X, 60, 3, 71)); s = .82 + .30 * np.sin((X[:, 0] + X[:, 1] - X[:, 2]) * 2600); c = mix(c, (GOLD if col is None else col) * s[:, None], m); em = (0. if em is None else em) + GLOW * m[:, None] * .22 if rit() else em; return c, ro * (1 - m) + rgh * m, me * (1 - m) + .75 * m, hh + h * m, em


def lay(o, c2, m, ro=None, me=None):
    c, r, k, h, em = o; m = np.asarray(m, float); return mix(c, c2, m), (r if ro is None else r * (1 - m) + ro * m), (k * (1 - m) if me is None else k * (1 - m) + me * m), h, None if em is None else em * (1 - m)[:, None]


def tank(X, n, S): az = np.arctan2(X[:, 0], -(X[:, 1] - .012)); o = cloth(X, n, S, rgb(.092, .098, .128), f=1700., dirt=.15); rb = np.sin(az * 150); return o[0] * (.88 + .16 * rb)[:, None], .80, 0, o[3] + .00022 * rb, None


def lining(X, S, a, b):
    """dark cloth with a quiet pattern on the inside of the coat"""
    p = scales(a, np.mod(b, .0624), .040, 3) * .55; c = mix(LINE(), LINE() * 1.75 + .02, p) * (.90 + .3 * fbm(X, 7, 3, 5))[:, None] * aof(S, .60)[:, None]; return c


def coat(X, n, S):
    x, y, z = X.T; w = which(X, S); o = cloth(X, n, S, COAT()); az = np.arctan2(x, -(y - .012)); R = .17; out = (n[:, 0] * x + n[:, 1] * (y - .012)) / np.hypot(x, y - .012); inn = ss(-.15, -.45, out) * (z < 1.50); dg = np.degrees(az)
    P = np.array([(.080, 1.545), (.064, 1.480), (.044, 1.400), (.016, 1.290), (-.020, 1.170), (-.046, 1.040)]); cx = np.interp(z, P[::-1, 1], P[::-1, 0]); hw = np.interp(z, [1.04, 1.17, 1.29, 1.40, 1.48, 1.545], [.022, .027, .034, .038, .034, .022]) * 1.04; dl = hw - np.abs(x - cx); lap = (w == 'lapel') | ((dl > 0) & (y < -.02) & (out > .2) & (z < 1.552)); seam = np.maximum.reduce([ln((az - np.pi) * R, .0009, .0004), ln((az + np.pi) * R, .0009, .0004), ln((az - 1.75) * R, .0009, .0004), ln((az + 1.75) * R, .0009, .0004)]) * (1 - lap); st = np.maximum.reduce([ln((np.abs(az) - np.pi) * R + .006, .0007, .0004), ln((np.abs(az) - 1.75) * R - .006, .0007, .0004)]) * (np.sin(z * 1400) > -.2) * (1 - lap); o = lay(o, o[0] * .45, seam * .8); o = (o[0], o[1], o[2], o[3] - .0006 * seam, o[4]); o = thread(o, X, st * .0 + ln(z - 1.4700 + .10 * np.abs(x), .0011, .0004) * (y > .05) * (1 - lap))
    bk = (y > .06) * (out > .2); zz = z - 1.350; cs = crescent(x, zz, .0800, (.0250, .0205), .80); o = lay(o, TRIM(), ss(0, .0010, cs) * bk * .96, .70); o = thread(o, X, ln(cs - .0036, .0010, .0005) * bk); o = thread(o, X, np.maximum(ss(.0115, .0105, np.hypot(x - .030, zz - .024)) * ss(.0060, .0070, np.hypot(x - .030, zz - .024)), 0) * bk)
    for k, (z0, wd) in enumerate(((-.103, .0017), (-.116, .0012), (-.128, .0008))): o = lay(o, TRIM(), ln(zz - z0 - .0052 * np.sin(x * 92 + k * .9), wd, .0005) * (np.abs(x) < .078 - .012 * k) * bk)
    o = lay(o, TRIM() * (.92 + .4 * fbm(X, 9, 3, 6))[:, None] * aof(S)[:, None], lap * 1., .74); o = thread(o, X, np.maximum(ln(dl - .0055, .0011, .0004), ln(dl - .0090, .0005, .0003)) * lap)
    o = thread(o, X, scales(z * 1.0, x - cx + hw * .55, .0125, 2) * lap * (dl > .0125)); o = lay(o, lining(X, S, az * R, z), inn * (1 - lap), .62); return o


def collar(X, n, S):
    x, y, z = X.T; ph = np.degrees(np.arctan2(x, -(y - .024))); ph = np.where(ph < -90, ph + 360, ph); b = .5 + .5 * np.cos(np.radians(ph - 95)); hh = .034 + .022 * b; cz = 1.522 + .010 * b + .016 * (1 - np.cos(np.radians(ph))) / 2 + hh * .8; dt = cz + hh * .985 - z; out = n[:, 0] * x + n[:, 1] * (y - .024); o = cloth(X, n, S, COAT()); de = np.minimum(np.abs(ph + 62), np.abs(ph - 238)) * np.pi / 180 * .085; d = np.minimum(dt, de); a = np.radians(ph) * .085
    o = lay(o, TRIM() * aof(S)[:, None], ss(.0150, .0142, d), .72); o = thread(o, X, np.maximum(ln(d - .0148, .0011, .0004), ln(d - .0040, .0007, .0004))); o = lay(o, lining(X, S, a, z), ss(0, -.02, out) * (d > .003), .62); return o


def sleeve(X, n, S):
    x, th, r = around(X); o = cloth(X, n, S, COAT()); y0, z0 = G.S0[1:]; out = -n[:, 1] * np.cos(th) + n[:, 2] * np.sin(th); w = (x > .5375) & (out > -.35); a = th * .0859; o = lay(o, TRIM() * (.92 + .4 * fbm(X, 9, 3, 6))[:, None] * aof(S)[:, None], w * 1., .72); o = thread(o, X, np.maximum.reduce([ln(x - .5425, .0013, .0004), ln(x - .5975, .0013, .0004), ln(x - .5940, .0005, .0003), scales(a, .5930 - x, .0135, 5) * ss(.5470, .5480, x) * ss(.5935, .5930, x)]) * w); s = ln(np.abs(th - 2.6) * .065, .0009, .0004) * ~w; o = lay(o, o[0] * .5, s * .7); o = thread(o, X, ln(x - .345, .0011, .0004) * ~w); return lay(o, lining(X, S, a, x), ss(-.20, -.45, out) * (x > .50), .62)


def panels(X, n, S):
    v, u, inn, s, ph, pi = (attr(S, k) for k in range(6)); L = s / np.maximum(v, 1e-3); L = np.where(v < .02, .6, L); a = np.radians(ph) * (.1735 + .185 * s ** .82); hd = L - s; lo = np.where(pi < .5, -24., 176.); hi = np.where(pi < .5, 183., 320.); sd = np.radians(np.minimum(ph - lo, hi - ph)) * (.16 + .15 * s ** .92); o = cloth(X, n, S, COAT(), f=1500.); d = np.minimum(hd, sd); g = fbm(X, 11, 4, 31)
    o = lay(o, TRIM() * (.92 + .4 * g)[:, None] * aof(S)[:, None], ss(.0555, .0545, hd), .74); o = lay(o, TRIM() * (.92 + .4 * g)[:, None] * aof(S)[:, None], ss(.0125, .0115, sd), .74); gm = np.maximum.reduce([ln(hd - .0550, .0015, .0005) * (sd > .012), ln(hd - .0085, .0009, .0004) * (sd > .012), ln(sd - .0120, .0011, .0004), scales(np.radians(ph) * .33, hd - .0110, .0210, 4) * (hd > .0115) * (hd < .0520) * (sd > .0135)])
    o = thread(o, X, gm); far = np.radians(ph) * .33; k = np.round(far / .105); cu = far - k * .105; cv = hd - .098 - .018 * (np.mod(k, 2)); cs = crescent(cu, cv, .0165, (.0060, .0060), .80); o = thread(o, X, np.maximum(ss(0, .0008, cs), ss(.0032, .0024, np.hypot(cu - .0070, cv - .0070))) * (sd > .03)); seam = np.maximum.reduce([ln(np.radians(ph - q) * .30, .0009, .0005) for q in (92, 150, 236)]); o = lay(o, o[0] * .5, seam * .65)
    o = lay(o, lining(X, S, np.radians(ph) * .28, s), ss(.35, .65, inn) * (d > .002), .62); dust = ss(.10, .0, hd + .06 * g) * .50 + ss(.30, .0, hd + .18 * g) * .20; return lay(o, rgb(.420, .335, .240) if not rit() else rgb(.10, .09, .13), dust * .75)


def guard(X, n, S):
    X = X * (np.sign(X[:, :1]), 1, 1) if False else X; x = np.abs(X[:, 0]); w = which(X, S); cr = crevice(S['prog'], X, n, .012, 3); a = fbm(X, 12, 4, 2); b = fbm(X, 60, 3, 3); base = NAVY * 1.05 if not rit() else rgb(.86, .875, .90); d = np.full(len(X), 9.)
    for i, (x0, x1) in enumerate(((.262, .345), (.218, .300), (.150, .250))): q = unit(np.array([.94, 0, .22])); m = w == f'plate{i}'; d[m] = np.abs((X[m] * (1, 1, 1) - (x1 - .004, G.S0[1], G.S0[2])) @ q)
    c = base * (.90 + .5 * a)[:, None] * (1 - .45 * cr)[:, None] * aof(S)[:, None]; me = np.zeros(len(X)); ro = .24 + .12 * b; g = np.maximum(ss(.0065, .0058, d), ln(d - .0105, .0009, .0004)); th = np.arctan2(X[:, 2] - G.S0[2], -(X[:, 1] - G.S0[1])); g = np.maximum(g, scales(th * .075, d - .0125, .0130, 3) * (d > .0130) * (d < .034)); hn = w == 'crest'; ed = ss(.12, .5, -hollow(S['prog'], X, n, .004)); c = mix(c, base * 1.8 + .10, ed * .5 * ss(-.1, .3, b)); c = mix(c, GOLD * (.85 + .4 * b)[:, None], g); me = me + g * .95; ro = ro * (1 - g) + .30 * g; h = .0005 * g + .0001 * b
    t = ss(.205, .318, x); hc = mix(rgb(.870, .820, .700), rgb(.190, .150, .140), ss(.55, .95, t + .10 * a)); gr = ridge(X * (.5, 2, 2), 55, 3, 5); hc = hc * (.80 + .25 * gr)[:, None] * aof(S)[:, None]; k = hn[:, None]; return np.where(k, hc, c), np.where(hn, .42, ro), np.where(hn, 0, me), np.where(hn, .0004 * gr, h), (GLOW * (g * ~hn)[:, None] * .22 if rit() else None)


def sash(X, n, S):
    x, y, z = X.T; az = np.arctan2(x, -(y - .013)); w = which(X, S); o = cloth(X, n, S, SAF, r=.012, f=1900., dirt=.30); wr = fbm(np.stack([az * 1.2, z * 34, 0 * z], 1), 2.2, 4, 5); c = mix(o[0], rgb(.560, .235, .045) * aof(S)[:, None], ss(.05, .42, -wr) * .60); c = mix(c, rgb(.965, .700, .270), ss(.12, .45, wr) * .45); return c, .62, 0, o[3] + .0011 * wr, None


def sashends(X, n, S):
    v, u, inn, jx = (attr(S, k) for k in range(4)); o = cloth(X, n, S, SAF, f=1900., dirt=.25); q = (u - .5) * 2; L = np.where(jx < .5, .44, .33); d = (1 - v) * L; e = (1 - np.abs(q)) * .030; wr = fbm(np.stack([u * 7, v * 1.4, jx * 3], 1), 1.6, 3, 5); c = mix(o[0], rgb(.560, .235, .045), ss(.05, .42, -wr) * .55); o = (c, .62, 0., o[3] + .0009 * wr, None); band = np.maximum(ss(.0705, .0695, d) * ss(.0300, .0310, d), ss(.0925, .0915, d) * ss(.0830, .0840, d)); o = lay(o, NAVY * 1.1, band * .95); o = thread(o, X, np.maximum.reduce([ln(d - .0725, .0012, .0004), ln(d - .0285, .0012, .0004), ln(d - .0500 - .0095 * np.sin(q * 9), .0011, .0005) * (d > .031) * (d < .069)])); fr = ss(.0250, .0200, d); o = lay(o, o[0] * (.55 + .55 * np.sin(u * 190))[:, None], fr * .8); return o


def trouser(X, n, S):
    x, y, z = X.T; o = cloth(X, n, S, SLATE * (1. if not rit() else .72), r=.03, f=1500., dirt=.40); ax = np.abs(x); th = np.arctan2(ax - .100, -(y - .006)); sd = ln((th - 1.62) * .085, .0068, .0007) * (z < .93); o = lay(o, TRIM() * 1.25, sd); o = thread(o, X, np.maximum(ln((th - 1.62) * .085 - .0075, .0008, .0004), ln((th - 1.62) * .085 + .0075, .0008, .0004)) * (z < .93)); return lay(o, rgb(.400, .330, .250), ss(.62, .36, z + .16 * fbm(X, 7, 4, 41)) * .34)


# ------------------------------------------------------------------ leather, metal, wood
def leather(X, n, S, lo, hi, r=.014):
    cr = crevice(S['prog'], X, n, r, 3); a = fbm(X, 11, 4, 2); b = cells(X, 260, 3); g = ss(0, .22, b[:, 1] - b[:, 0]); ed = ss(.10, .50, -hollow(S['prog'], X, n, r * .35)); c = mix(lo, hi, ss(-.3, .4, a)); c = mix(c, np.minimum(hi * 1.9 + .06, 1), ed * .50 * ss(-.35, .1, a)); c = c * (1 - .50 * cr)[:, None] * aof(S)[:, None] * (.90 + .10 * g)[:, None]; return c, .52 + .10 * a + .10 * cr, 0., .00022 * g, None


def boot(X, n, S):
    x, y, z = X.T; w = which(X, S); o = leather(X, n, S, rgb(.115, .075, .058), rgb(.255, .165, .120)); ax = np.abs(x); th = np.arctan2(ax - .110, -(y - .026)); b2 = bandage(X, S, n, (z + .008 * np.cos(th)) * 1.05, rgb(.700, .640, .540)); wr = (w == 'shaft') * ss(.118, .124, z) * ss(.402, .396, z); k = wr > .5; o = tuple(np.where(k[:, None] if np.ndim(p) > 1 else k, q, p) for p, q in zip(o[:4], b2[:4])) + (None,)
    so = np.isin(w, ('sole', 'heel')); o = lay(o, rgb(.070, .062, .062) * (.8 + .6 * fbm(X, 30, 3, 5))[:, None] * aof(S)[:, None], so * 1., .82); tc = ((X - (0, -.118, .05)) @ unit(np.array([0, 1, -.35])) < .004) & (w != 'sole') & (z > .024); ed = ss(.10, .5, -hollow(S['prog'], X, n, .004)); m = mix(rgb(.180, .195, .250), rgb(.62, .64, .68), ed * .7) * (.85 + .4 * fbm(X, 40, 3, 6))[:, None] * aof(S)[:, None]; o = lay(o, m, tc * 1., .34, .92); rim = tc * ss(.0065, .0055, np.abs((X - (0, -.118, .05)) @ unit(np.array([0, 1, -.35])))); o = lay(o, GOLD, rim, .32, 1.)
    cf = w == 'cuffb'; tr = cloth(X, n, S, TRIM()); o = lay(o, tr[0], cf * 1., .80); zc = z - (.418 + .014 * np.cos(np.arctan2(ax - .106, -(y - .014)))); o = thread(o, X, np.maximum(ln(np.abs(zc) - .0105, .0011, .0004), 0) * cf); sp = w == 'strap'; bk = sp * (np.abs(th - 1.35) * .06 < .011); q = np.maximum(np.abs((th - 1.35) * .06) / .011, 0); o = lay(o, GOLD * (.85 + .3 * fbm(X, 50, 2, 3))[:, None], bk * ss(.45, .55, q), .34, 1.); return lay(o, rgb(.400, .325, .240), ss(.10, .0, z + .06 * fbm(X, 14, 4, 41)) * (1 - tc) * .35)


def metalic(X, n, S, lo, hi, ro=.30, r=.006, grime=rgb(.10, .075, .05)):
    cr = crevice(S['prog'], X, n, r, 3); a = fbm(X, 30, 4, 2); b = fbm(X * (1, 1, 1), 140, 2, 3); ed = ss(.10, .50, -hollow(S['prog'], X, n, r * .45)); c = mix(lo, hi, ss(-.3, .35, a)); c = mix(c, np.minimum(hi * 1.22 + .05, 1), ed * .6); v = np.clip(ss(.20, .80, cr) + ss(.26, .50, a) * .35, 0, 1); c = mix(c, grime, v * .72) * aof(S, .72)[:, None]; return c, ro + .10 * b + .28 * v, 1 - .55 * v, .00008 * a, None


def gold(X, n, S): return metalic(X, n, S, rgb(.660, .450, .165), rgb(.865, .655, .300), .28)


def cuff(X, n, S):
    o = metalic(X, n, S, rgb(.205, .215, .250), rgb(.345, .355, .400), .34, grime=rgb(.055, .055, .07)); x, th, r = around(X); g = np.maximum.reduce([ln(x - .6500, .0010, .0004), ln(x - .6790, .0010, .0004), ln(x - .6645 - .0085 * np.sin(6 * th), .0011, .0004), ln(x - .6645 + .0085 * np.sin(6 * th), .0011, .0004)]) * (which(X, S) == 'cuffm') * (r > .030); c, ro, me, h, _ = o; return mix(c, GOLD, g), ro * (1 - .2 * g), me, h - .0003 * g, (GLOW * g[:, None] * .5 if rit() else None)


BC = catmull(G.BLADE[:, 1:], 260); BT = unit(np.gradient(BC, axis=0)); BN = np.stack([-BT[:, 1], BT[:, 0]], 1); BN *= np.sign(BN[0] @ np.array([-.3, 1.])); BS = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(BC, axis=0), axis=1))]); BW = np.interp(np.linspace(0, 1, 260), np.linspace(0, 1, 8), [.030, .072, .096, .102, .092, .070, .038, .0015])


def blade_uv(X):
    from scipy.spatial import cKDTree
    q = (X - G.SCY)[:, 1:]; i = cKDTree(BC).query(q)[1]; d = q - BC[i]; return BS[i] + (d * BT[i]).sum(1), (d * BN[i]).sum(1), BW[i], i / 259.


def blade(X, n, S):
    s, d, wd, t = blade_uv(X); w = which(X, S); cr = crevice(S['prog'], X, n, .006, 3); a = fbm(X, 9, 4, 2); sc = fbm(np.stack([s * 9, d * 420, X[:, 0] * 40], 1), 1., 3, 7); e = d / wd; j = .05 * fbm(X, 22, 3, 8); bev = ss(-.50, -.56, e + j * .6) * (t > .02); c = mix(rgb(.105, .112, .145), rgb(.205, .215, .262), ss(-.3, .35, a + .35 * sc)); c = mix(c, rgb(.560, .585, .640), bev * (.86 + .3 * sc)); ln_ = ln(e + .53, .012, .008) * (t > .02); c = mix(c, rgb(.05, .05, .07), ln_ * .7); cut = ss(-.86, -.97, e) * (t > .02); c = mix(c, rgb(.88, .90, .93), cut); ro = .40 + .10 * a - .20 * bev - .06 * cut
    v = d - .10 * wd; am = np.interp(t, [.0, .10, .30, .72, .88], [0, 0, .021, .017, 0]); ph = s * 62; g = np.maximum(ln(v - am * np.sin(ph), .0016, .0005), ln(v + am * np.sin(ph), .0016, .0005)) * ss(.235, .245, t) * ss(.885, .875, t); dots = ss(.0062, .0052, np.hypot(v, (np.mod(s + .02533, .05067) - .02533))) * ss(.24, .25, t) * ss(.84, .83, t); g = np.maximum(g, dots); bd = np.maximum(ln(e - .56, .0095, .006), ln(e + .38, .0095, .006)) * ss(.235, .245, t) * ss(.93, .91, t); g = np.maximum(g, bd); g = g * ss(-.40, -.15, fbm(X, 45, 3, 72)); mo = (w == 'moon') * 1.; g = np.maximum(g, mo); c = mix(c, GOLD, g) * (1 - .4 * cr)[:, None] * aof(S, .8)[:, None]
    return c, ro * (1 - g) + .28 * g, np.full(len(X), .96), .00010 * sc - .0005 * g * (1 - mo) - .0004 * ln_, (GLOW * (g * .65)[:, None] if rit() else None)


def pole(X, n, S):
    w = which(X, S); q = X - G.SCY; z = q[:, 2]; th = np.arctan2(q[:, 1], q[:, 0]); g = w == 'grip'; gr = fbm(np.stack([np.cos(th) * 3, np.sin(th) * 3, z * 2.2], 1), 2.6, 4, 3); c = mix(rgb(.085, .042, .036), rgb(.225, .115, .078), ss(-.3, .35, gr)) * aof(S, .7)[:, None]; b = fbm(X, 60, 3, 4)
    f = z / .0125 + th / (2 * np.pi); u = f - np.floor(f); hgt = np.sqrt(np.clip(1 - (2 * u - 1) ** 2, 0, 1)); s = np.sin((z + th * .012) * 2600) * .5 + .5; gc = mix(rgb(.780, .725, .610), rgb(.540, .450, .335), ss(-.15, .35, b)) * (.45 + .55 * hgt)[:, None] * (.88 + .14 * s)[:, None] * aof(S, .7)[:, None]; k = g[:, None]; return np.where(k, gc, c), np.where(g, .84, .30 + .12 * gr), 0, np.where(g, .0016 * hgt + .00015 * s, .00025 * gr), None


def link(X, n, S): a = fbm(X, 90, 3, 2); return mix(rgb(.215, .222, .255), rgb(.470, .480, .520), ss(-.25, .35, a)) * aof(S, .7)[:, None], .36 + .12 * a, .95, .00008 * a, None
