"""colours of Orrik, human form, in the family of the spider: old bone under beetle-green glaze, teal cloth with gold thread, ochre lining, brass, amber venom.
every painter returns colour (sRGB), roughness, metal, relief in metres and light of its own (None: the material glows as a whole)"""
import numpy as np
from paint import *
from sdf import catmull
from pgroup import gdist
import apo_model as G
from rovan_paint import scales, ln, aof, attr, cloth as cloth_, bandage, leather
MODE = ''; unit = G.nz
TEAL, TEALD, INK, GOLD, OCHRE, OCHRE2 = rgb(.080, .325, .335), rgb(.032, .140, .155), rgb(.050, .052, .062), rgb(.800, .590, .250), rgb(.400, .215, .055), rgb(.590, .345, .095)
HOLES = ('sockets', 'gape', 'nostril', 'groove', 'in', 'open', 'hem', 'front', 'petal', 'cut', 'arm')


def which(X, S): return np.array(S['names'])[groups_at(S['prog'], X, [i for i, k in enumerate(S['names']) if k in HOLES])]


def lay(o, c2, m, ro=None, me=None): c, r, k, h = o[:4]; m = np.asarray(m, float); return mix(c, c2, m), (r if ro is None else r * (1 - m) + ro * m), (k * (1 - m) if me is None else k * (1 - m) + me * m), h, None


def thread(o, X, m, col=None, h=.00035, rgh=.42, wear=1.):
    """raised metallic thread where m = 1"""
    c, ro, me, hh = o[:4]; m = np.clip(m, 0, 1) * (1 - wear * (1 - ss(-.50, -.24, fbm(X, 60, 3, 71)))); s = .82 + .30 * np.sin((X[:, 0] + X[:, 1] - X[:, 2]) * 2600); c = mix(c, (GOLD if col is None else col) * s[:, None], m); return c, ro * (1 - m) + rgh * m, me * (1 - m) + .75 * m, hh + h * m, None


# ------------------------------------------------------------------ bone and glaze
def bone(X, n, S, r=.012, dirt=1., f=2.4):
    P = S['prog']; cr = crevice(P, X, n, r, 4); ho = hollow(P, X, n, r * .35); a = fbm(X, 2.2 * f, 4, 3); b = fbm(X, 9 * f, 4, 5); fine = fbm(X, 60 * f, 2, 1); edge = ss(.08, .55, -ho); Y = X + np.stack([fbm(X, 6 * f, 3, 11), fbm(X, 6 * f, 3, 12), fbm(X, 6 * f, 3, 13)], 1) * .10 / f
    c = mix(rgb(.650, .565, .425), rgb(.860, .800, .665), ss(-.30, .35, a + .4 * b)); c = mix(c, rgb(.940, .895, .780), edge * .55); crack = ss(.940, .988, ridge(Y, 3.1 * f, 3, 7)) * ss(-.05, .25, fbm(X, 1.3 * f, 3, 21)); c = mix(c, rgb(.235, .165, .115), crack * .72)
    c = mix(c, rgb(.265, .200, .145), np.clip(cr * 1.25, 0, 1) * .80 * dirt); pat = ss(.02, .30, fbm(X, 3.3 * f, 4, 31)) * ss(.06, .50, cr + .10); c = mix(c, rgb(.165, .365, .350), pat * .55); return c * aof(S, .70)[:, None], .48 + .18 * cr - .10 * edge + .10 * b, .00055 * b + .00010 * fine - .0007 * crack, cr, edge


def glaze(X, n, S, c, h, ro, m, cr, edge, f=2.4):
    b = fbm(X, 13 * f, 4, 41); m = np.clip(m * (1 - .75 * edge) * ss(-.42, -.18, b + .12), 0, 1); t = mix(TEALD, TEAL, ss(-.3, .4, fbm(X, 5 * f, 3, 43))); t = mix(t, rgb(.20, .52, .47), ss(.35, .95, n[:, 2]) * .35); t = t * (1 - .55 * cr)[:, None] * aof(S, .70)[:, None]; return mix(c, t, m), h + .00022 * m, ro * (1 - m) + (.25 + .10 * ss(-.2, .3, b)) * m


def mask(X, n, S):
    c, ro, h, cr, ed = bone(X, n, S, .012); Y = np.abs(X) * (1, 0, 0) + X * (0, 1, 1); j = fbm(X, 30, 4, 91); x, y, z = Y[:, 0], -X[:, 1], X[:, 2]; me = np.zeros(len(X)); wire = np.zeros(len(X))
    for i, (ce, nn, r) in enumerate(G.LENS): d = np.linalg.norm(Y - ce, axis=1) / r; m = ss(2.02, 1.72, d + .9 * j); c, h, ro = glaze(X, n, S, c, h, ro, m, cr, ed); wire = np.maximum(wire, ln((d - (1.86 if i == 0 else 2.05)) * r, .0006, .0003) * (z > ce[2] - .055))
    tear = np.exp(-((x - (.0500 - .32 * np.clip(1.935 - z, 0, 1))) / (.0070 + .0040 * j)) ** 2) * ss(1.945, 1.932, z) * ss(1.880 + .02 * j, 1.900, z) * (y > .045); c, h, ro = glaze(X, n, S, c, h, ro, tear, cr, ed); st = np.exp(-(x / (.0062 + .0035 * j)) ** 2) * ss(.092, .125, y) * ss(.262, .235, y + .04 * j) * (n[:, 2] > .1); c, h, ro = glaze(X, n, S, c, h, ro, st, cr, ed)
    bd = np.zeros(len(X)); q = y + .55 * np.clip(1.86 - z, 0, 1)
    for y0, wd in ((.2620, .0052), (.2790, .0036)): bd = np.maximum(bd, ln(q - y0 - .010 * j, wd, .0016))
    c, h, ro = glaze(X, n, S, c, h, ro, bd, cr, ed); tip = ss(.292, .322, q + .022 * j); c = mix(c, rgb(.085, .076, .080) * (1 + 1.2 * ridge(X * (3, 1, 1), 18, 3, 4))[:, None], tip * .95)
    for k in range(4): wire = np.maximum(wire, ln((x - .0105 - .0105 * k + .10 * np.clip(y - .14, 0, 1) * (k > 1)) - .0030 * np.sin(y * 150 + k), .0005, .0003) * (k < 1) * ss(.128, .140, y) * ss(.255, .240, y) * (n[:, 2] > -.2))
    pal = ss(.0022, .0008, gdist(S, X, ('gape',))) * (z < 1.905); c = mix(c, rgb(.240, .060, .055) * (.7 + .6 * ss(-.2, .3, j))[:, None], pal * .92); so = ss(.0018, .0006, gdist(S, X, ('sockets',))); c = mix(c, INK, so * .85); g = np.clip(wire, 0, 1) * ss(-.40, -.15, fbm(X, 90, 3, 72)) * (1 - so) * (1 - tip); c = mix(c, GOLD, g); return c, ro - .18 * tip - .1 * g, me + .9 * g, h - .00025 * g, None


def jaw(X, n, S):
    c, ro, h, cr, ed = bone(X, n, S, .010); j = fbm(X, 30, 4, 91); y = -X[:, 1]; st = np.exp(-(X[:, 0] / (.0055 + .003 * j)) ** 2) * (n[:, 2] < -.3) * ss(.03, .06, y); c, h, ro = glaze(X, n, S, c, h, ro, st, cr, ed); sd = np.exp(-((np.abs(X[:, 0]) - .036) / .006) ** 2) * ss(.02, .04, y) * ss(.115, .09, y); c, h, ro = glaze(X, n, S, c, h, ro, sd * .9, cr, ed); tip = ss(.212, .255, y + .02 * j); c = mix(c, rgb(.085, .076, .080), tip * .95); inn = ss(.0020, .0006, gdist(S, X, ('groove',))) * (n[:, 2] > 0); c = mix(c, rgb(.260, .062, .055) * (.7 + .6 * ss(-.2, .3, j))[:, None], inn * .95); return c, ro - .15 * tip - .15 * inn, 0, h, None


def lens(X, n, S):
    Y = np.abs(X) * (1, 0, 0) + X * (0, 1, 1); d = np.minimum.reduce([np.linalg.norm(Y - c, axis=1) / r for c, _, r in G.LENS]); a = fbm(X, 36, 3, 2); b = fbm(X, 120, 2, 5); c = mix(rgb(1., .800, .300), rgb(.880, .350, .035), ss(.20, 1.0, d + .3 * a)); c = mix(c, rgb(.72, .22, .02), ln(d - .56, .035, .05) * .45); c = mix(c, rgb(1., .92, .62), ss(.30, .05, d + .4 * b) * .55); return mix(c, rgb(.26, .070, .012), ss(.84, 1.02, d)), .08, 0, None, None


def brass(X, n, S, r=.0045, f=2.4, green=.75):
    cr = crevice(S['prog'], X, n, r, 3); a = fbm(X, 24 * f, 4, 2); v = np.clip(ss(.25, .8, cr) + ss(.22, .45, a) * .45, 0, 1); ed = ss(.1, .5, -hollow(S['prog'], X, n, r * .5)); c = mix(rgb(.810, .590, .260), rgb(.570, .385, .150), ss(-.2, .4, a)); c = mix(c, rgb(.930, .740, .400), ed * .5); return mix(c, rgb(.185, .360, .315), v * green) * aof(S, .72)[:, None], .28 + .35 * v - .05 * ed, 1 - .85 * v, .00008 * a, None


rim = canebrass = trinket = lambda X, n, S: brass(X, n, S)


def buttons(X, n, S):
    o = brass(X, n, S); return o


# ------------------------------------------------------------------ amber
def amber(X, S, c0, R):
    """old resin with veins and small bubbles"""
    a = fbm(X, 22, 4, 2); Y = X + np.stack([fbm(X, 30, 3, 71), fbm(X, 30, 3, 72), fbm(X, 30, 3, 73)], 1) * .022; v = ss(.88, .98, ridge(Y, 34, 2, 5)) * .8; sp = cells(X, 150, 4); z = (X[:, 2] - c0[2]) / R; c = mix(rgb(.930, .500, .080), rgb(1.0, .770, .270), ss(-.25, .35, a)); c = mix(c, rgb(.780, .260, .030), ss(.35, -.95, z) * .60); c = mix(c, rgb(.420, .100, .025), v * .55); return mix(c, rgb(1., .90, .52), ss(.20, .05, sp[:, 0]) * .45), .10 + .05 * a, 0, .0004 * v, None


def knob(X, n, S): return amber(X, S, G.CANE + G.v3(0, 0, G.KNOB), G.KR)
def gem(X, n, S): return amber(X, S, G.clasp_at()[0], .022)


def flask(X, n, S):
    P, q, o = G.flask_at(); r = amber(X, S, P + o, G.FLR); t = ss(.55, .70, (X[:, 2] - (P + o)[2]) / G.FLR); c = mix(r[0], rgb(.40, .46, .40), t * .75); return mix(c, rgb(1., .88, .52), np.exp(-(((X[:, 2] - (P + o)[2]) / G.FLR - .55) / .035) ** 2)), .07, 0, None, None


def fluid(X, L):
    """glass tubes: list of (centre, axis down, size)"""
    best = np.full(len(X), 9.); s = np.zeros(len(X))
    for c, d, k in L: e = np.linalg.norm(X - c, axis=1); m = e < best; best[m] = e[m]; s[m] = ((X[m] - c) @ d) / k
    f = ss(-.0075, -.0045, s + .001 * fbm(X, 90, 2, 3)); c = mix(rgb(.430, .490, .440), rgb(1., .610, .110), f); c = mix(c, rgb(.620, .200, .020), ss(.012, .040, s) * .8); return mix(c, rgb(1., .88, .52), np.exp(-((s + .0060) / .0016) ** 2)), .07, 0, None, None


def glass(X, n, S): return fluid(X, [(c, d, 1.) for c, d, _, _ in G.vials()])
def bottles(X, n, S): return fluid(X, [(G.hanger(i)[0] - G.v3(0, 0, G.hanger(i)[2] + .034 * G.hanger(i)[3]), G.v3(0, 0, -1.), G.hanger(i)[3]) for i in range(3)])


# ------------------------------------------------------------------ cloth
def cloth(X, n, S, base=TEAL, **k): return cloth_(X, n, S, base, **dict(dict(r=.020, f=1500., dirt=.28), **k))


def lining(X, S, a, b):
    p = scales(a, np.mod(b, .0624), .040, 3); c = mix(OCHRE, OCHRE2, ss(-.3, .4, fbm(X, 7, 4, 5))) * (1 - .30 * p)[:, None] * aof(S, .55)[:, None]; return c


def web(a, hd, step, top):
    """spider's lace: threads hang from above, joined by sagging arcs. a: metres along the hem, hd: height above it"""
    k = np.round(a / step); q = a / step - k; h = np.sin(k * 12.9898) * 43758.5453; h = h - np.floor(h); r = ln(q * step, .00110, .00040) * ss(top * (.75 + .5 * h) + .02, top * (.75 + .5 * h), hd); lev = hd + .0200 * (1 - 4 * q * q) + .000 * h; f = np.mod(lev, .0300) - .0150; arcs = ln(f, .00105, .00040) * ss(top * 1.02, top * .72, lev); kn = ss(.0034, .0024, np.hypot(q * step, np.mod(hd, .0300) - .0150)) * ss(top, top * .7, hd); return np.maximum.reduce([r, arcs, kn])


def hood(X, n, S):
    x, y, z = X.T; w = which(X, S); inn = ss(.0040, .0020, gdist(S, X, ('in',))); o = cloth(X, n, S); from scipy.spatial import cKDTree; L = G.rim_loop(1500); d, i = cKDTree(L).query(X); d = d - .0010; al = np.linspace(0, 1, len(L))[i] * np.linalg.norm(np.diff(L, axis=0), axis=1).sum();  s = np.sin(z * 900 + np.arctan2(x, z - 1.92) * 60)
    bnd = ss(.0275, .0265, d) * (1 - inn); o = lay(o, TEALD * 1.05 * aof(S)[:, None], bnd * .95, .74); o = thread(o, X, np.maximum.reduce([ln(d - .0270, .0011, .0004), ln(d - .0230, .0005, .0003), scales(al, d - .0085, .0068, 2) * (d > .0085) * (d < .0215)]) * (1 - inn)); ze = z - 1.6865; o = lay(o, TEALD * 1.05 * aof(S)[:, None], ss(.0205, .0195, ze) * (1 - inn) * .95, .74); o = thread(o, X, np.maximum(ln(ze - .0200, .0011, .0004), ln(ze - .0165, .0005, .0003)) * (1 - inn))
    seam = ln(x + .002 * np.sin(z * 60), .0008, .0004) * (y > -.09) * (z > 1.71) * (1 - inn); o = lay(o, o[0] * .42, seam * .8); st = (ln(x - .0052, .0006, .0003) + ln(x + .0052, .0006, .0003)) * (np.sin((z + y) * 1500) > -.2) * (y > -.08) * (z > 1.71) * (1 - inn); o = thread(o, X, st * .8); a = np.arctan2(x, z - 1.93) * .10; o = lay(o, lining(X, S, a, y + .5), inn, .70); r = (w == 'rim') * 1.; tw = .5 + .5 * np.sin(al * 2 * np.pi / .0072 + 1.3 * np.arctan2(X[:, 1] - L[i, 1], np.hypot(x, z - 1.9) - np.hypot(L[i, 0], L[i, 2] - 1.9))); g = mix(rgb(.520, .350, .120), rgb(.880, .660, .300), tw) * aof(S)[:, None]; c, ro, me, h, _ = lay(o, g, r, .40, .80); return c, ro, me, h + r * .0006 * tw, None


def mantle(X, n, S):
    x, y, z = X.T; inn = ss(.0040, .0020, gdist(S, X, ('in',))); o = cloth(X, n, S, TEAL * .93); d = gdist(S, X, ('petal', 'hem', 'front')); az = np.arctan2(x, -(y - .014)); ax = np.abs(x); lat = ss(.17, .22, ax); th = np.arctan2(z - 1.640, -(y - .018)); rr = np.where(lat > .5, ax - .10, 1.74 - z); a = np.where(lat > .5, th * .080, az * .165); out = 1 - inn
    o = lay(o, TEALD * 1.05 * aof(S)[:, None], ss(.0165, .0155, d) * out * .95, .74); o = thread(o, X, np.maximum.reduce([ln(d - .0160, .0012, .0004), ln(d - .0125, .0005, .0003), ln(d - .0045, .0009, .0004)]) * out); ph = np.where(lat > .5, th / rad_(17), az / rad_(11)); k = np.round(ph); q = ph - k; stp = np.where(lat > .5, .080 * rad_(17), .17 * rad_(11)); lines = ln(q * stp, .00100, .00040); f = np.mod(rr + .010 * (4 * q * q - 1), .0330) - .0165; arcs = ln(f, .00095, .00040); m = np.maximum(lines, arcs) * ss(.0220, .0260, d) * out * (np.abs(ax - .195) > .012); o = thread(o, X, m * .85, rgb(.33, .56, .47), .00025, .35)
    return lay(o, lining(X, S, a, rr), inn, .70)


rad_ = np.radians


def coat(X, n, S):
    x, y, z = X.T; w = which(X, S); inn = ss(.0040, .0020, gdist(S, X, ('in',))); o = cloth(X, n, S); az = np.degrees(np.arctan2(x, -(y - .013))); aa = np.abs(az); R = .15; out = 1 - inn; P, N = G.lapel(); lap = w == 'lapel'; cx = np.interp(z, P[::-1, 2], P[::-1, 0]); hw = np.interp(z, P[::-1, 2], [.021, .024, .031, .042, .044, .030, .012]) * 1.05; dl = hw - np.abs(np.abs(x) - cx) * .96
    seam = np.maximum.reduce([ln(rad_(aa - 180) * R, .0009, .0004), ln(rad_(aa - 98) * R, .0009, .0004), ln(rad_(aa - 148 + 9 * ss(1.18, 1.42, z)) * R, .0009, .0004)]) * out * ~lap; o = lay(o, o[0] * .42, seam * .8); pip = np.maximum(ln(rad_(aa - 180) * R + .0050, .0006, .0003), ln(rad_(aa - 148 + 9 * ss(1.18, 1.42, z)) * R - .0050, .0007, .0003)) * out * ~lap; o = thread(o, X, pip * (np.sin(z * 1500) > -.3) * .8)
    o = lay(o, TEALD * 1.10 * (.92 + .4 * fbm(X, 9, 3, 6))[:, None] * aof(S)[:, None], lap * out, .72); o = thread(o, X, np.maximum.reduce([ln(dl - .0042, .0010, .0004), ln(dl - .0078, .0005, .0003)]) * lap * out); o = thread(o, X, scales(z, np.abs(x) - cx + hw * .45, .0115, 2) * lap * (dl > .0105) * out * .9); return lay(o, lining(X, S, rad_(az) * R, z), inn * ~lap, .70)


def sleeve(X, n, S):
    x, y, z = np.abs(X[:, 0]), X[:, 1] - G.S0[1], X[:, 2] - G.S0[2]; th = np.arctan2(z, -y); inn = ss(.0040, .0020, gdist(S, X, ('in',))) * (x > .57); out = 1 - inn; w = which(X, S) == 'cuff'; o = cloth(X, n, S); s = ln((np.abs(th - 2.3)) * .055, .0009, .0004) * ~w * out; o = lay(o, o[0] * .42, s * .8); R = np.interp(x, [.63, .75], [.070, .090]); o = lay(o, TEALD * 1.10 * (.92 + .4 * fbm(X, 9, 3, 6))[:, None] * aof(S)[:, None], w * out, .72); e0, e1 = x - .6375 - .12 * z, .7425 + .10 * z - x; zz = np.abs(np.mod(th * 9 / np.pi, 2) - 1); ch = np.maximum(ln(e1 - .030 - .020 * zz, .0014, .0005), ln(e1 - .0375 - .020 * zz, .0006, .0004)); dots = ss(.0034, .0026, np.hypot((np.mod(th * 9 / np.pi + 1, 2) - 1) * .0245, e1 - .0275)); g = np.maximum.reduce([ln(e1 - .0055, .0013, .0004), ln(e1 - .0100, .0006, .0003), ln(e1 - .0195, .0011, .0004), ln(e0 - .0075, .0012, .0004), ch, dots]) * w * out
    o = thread(o, X, g); return lay(o, lining(X, S, th * R, x), inn, .70)


def vest(X, n, S):
    x, y, z = X.T; az = np.arctan2(x, -(y - .013)) * .135; u, v = (az + z * .72) / .030, (az - z * .72) / .030; du, dv = np.abs(np.mod(u, 1) - .5), np.abs(np.mod(v, 1) - .5); e = np.minimum(.5 - du, .5 - dv); q = ss(.0, .30, e); o = cloth(X, n, S, rgb(.078, .084, .104), dirt=.10); c = o[0] * (.62 + .50 * q)[:, None]; st = ln(e * .030, .0006, .0004) * (np.sin((x + z) * 2100) > -.3); pl = which(X, S) == 'placket'; o = (np.where(pl[:, None], o[0] * .85, c), np.where(pl, .8, .62), 0., o[3] + np.where(pl, 0, .0016 * q), None); o = thread(o, X, st * ~pl * .8, rgb(.33, .42, .40), .0001, .6); return thread(o, X, ln(np.abs(az) - .0088, .0008, .0004) * pl)


def scarf(X, n, S):
    x, y, z = X.T; az = np.arctan2(x, -(y - .012)); wr = fbm(np.stack([az * 1.1, z * 42 + .5 * np.sin(az), 0 * z], 1), 2.2, 4, 5); o = cloth(X, n, S, rgb(.092, .100, .118), r=.012, dirt=.15); c = o[0] * (.75 + .9 * ss(-.35, .40, wr))[:, None]; return c, .84, 0, o[3] + .0014 * wr, None


def trouser(X, n, S):
    x, y, z = X.T; o = cloth(X, n, S, rgb(.098, .108, .130), r=.03, dirt=.25); ax = np.abs(x); th = np.arctan2(ax - .092, -(y - .006)); sd = ln((th - 1.62) * .078, .0009, .0004); o = lay(o, o[0] * .4, sd * .8); return thread(o, X, (ln((th - 1.62) * .078 - .0065, .0007, .0003) + ln((th - 1.62) * .078 + .0065, .0007, .0003)), rgb(.40, .33, .20))


def panels(X, n, S):
    v, u, inn, s, ph, pi = (attr(S, k) for k in range(6)); L = s / np.maximum(v, 1e-3); L = np.where(v < .02, .8, L); hd = L - s; R = .152 + .190 * s ** .86; lo = np.where(pi < .5, 11., 173.); hi = np.where(pi < .5, 187., 349.); sd = rad_(np.minimum(ph - lo, hi - ph)) * R; d = np.minimum(hd, sd); o = cloth(X, n, S, f=1500.); g = fbm(X, 11, 4, 31); q = rad_(np.where(ph > 180, 360 - ph, ph)); far = q * .335; dk = TEALD * (1.05 + .35 * g)[:, None] * aof(S)[:, None]; out = 1 - ss(.35, .65, inn)
    o = lay(o, dk, ss(.0275, .0265, hd) * out, .74); o = lay(o, dk, ss(.0145, .0135, sd) * out, .74); o = thread(o, X, np.maximum.reduce([ln(hd - .0270, .0014, .0005) * (sd > .013), ln(hd - .0225, .0006, .0004) * (sd > .013), ln(hd - .0060, .0009, .0004) * (sd > .013), ln(sd - .0140, .0012, .0004), ln(sd - .0100, .0005, .0003), scales(far, hd - .0075, .0072, 2) * (hd > .0075) * (hd < .0215) * (sd > .015)]) * out); o = thread(o, X, web(far, hd - .0275, .0610, .185) * (hd > .0285) * (sd > .0160) * out)
    seam = np.maximum.reduce([ln((q - rad_(a)) * R, .0009, .0005) for a in (62, 104, 148)]) * out; o = lay(o, o[0] * .45, seam * .7); o = lay(o, lining(X, S, q * .29, s), (1 - out) * (d > .002), .70); o = thread(o, X, ln(d - .010, .0008, .0004) * (1 - out)); dust = ss(.10, .0, hd + .06 * g) * .30 + ss(.30, .0, hd + .18 * g) * .16; return lay(o, rgb(.330, .290, .215), dust)


# ------------------------------------------------------------------ leather, hands, quills
def boot(X, n, S):
    x, y, z = X.T; w = which(X, S); o = leather(X, n, S, rgb(.060, .046, .044), rgb(.175, .118, .088)); ax = np.abs(x); so = np.isin(w, ('sole', 'heel')); o = lay(o, rgb(.050, .044, .046) * (.8 + .6 * fbm(X, 30, 3, 5))[:, None] * aof(S)[:, None], so * 1., .80); st = w == 'strap'; o = lay(o, rgb(.255, .150, .082) * (.85 + .5 * fbm(X, 30, 3, 8))[:, None] * aof(S)[:, None], st * 1., .55); tc = (w == 'toecap') & ((X - (0, -.140, .05)) @ unit(np.array([0, 1, -.35])) < .004) & (z > .021); b = brass(X, n, S, .004); m = (w == 'buckle') | tc; k = m[:, None]; o = (np.where(k, b[0], o[0]), np.where(m, b[1], o[1]), np.where(m, b[2], o[2]), np.where(m, b[3], o[3]), None); en = tc * ln(np.abs((X - (0, -.140, .05)) @ unit(np.array([0, 1, -.35]))) - .012 - .006 * np.sin(np.arctan2(x - np.sign(x) * .116, z) * 9), .0008, .0004); o = lay(o, rgb(.16, .11, .05), en * .8, .5, .6)
    cf = w == 'cuffb'; tr = cloth(X, n, S, TEALD * 1.4); o = lay(o, tr[0], cf * 1., .80); zc = z - (.487 + .018 * np.cos(np.arctan2(ax - .100, -(y - .014)))); o = thread(o, X, ln(np.abs(zc) - .0092, .0011, .0004) * cf); lc = ln(np.abs(np.arctan2(ax - .102, -(y - .024))) * .05 - .010, .0008, .0005) * (w == 'shaft') * (z < .47) * (z > .14); o = lay(o, o[0] * .35, lc * .8); return lay(o, rgb(.330, .280, .210), ss(.09, .0, z + .05 * fbm(X, 14, 4, 41)) * ~tc * .35)


def belt(X, n, S):
    x, y, z = X.T; w = which(X, S); o = leather(X, n, S, rgb(.165, .088, .046), rgb(.345, .200, .105), .010); b1 = (w == 'belt'); zc = z - G.WZ - .004 * np.cos(np.arctan2(x, -(y - .013))); st = ln(np.abs(zc) - .0195, .0008, .0004) * (np.sin(np.arctan2(x, -(y - .013)) * 190) > -.35) * b1; tool = (ln(zc - .0085 * np.sin(np.arctan2(x, -(y - .013)) * 26), .0010, .0005) + ln(zc + .0085 * np.sin(np.arctan2(x, -(y - .013)) * 26), .0010, .0005)) * b1; o = lay(o, o[0] * .45, np.clip(tool, 0, 1) * .8); o = (o[0], o[1], o[2], o[3] - .0004 * np.clip(tool, 0, 1), None); P, N = G.strap_path(); from scipy.spatial import cKDTree
    T = unit(np.gradient(P, axis=0)); i = cKDTree(P).query(X)[1]; e = np.abs(((X - P[i]) * np.cross(T[i], N[i])).sum(1)); s2 = ln(e - .0148, .0008, .0004) * (np.sin(((X * T[i]).sum(1)) * 1300) > -.35) * (w == 'strap'); o = thread(o, X, np.maximum(st, s2) * .9, rgb(.72, .56, .30), .0003, .6); fl = np.isin(w, ('flap', 'loops')); return lay(o, o[0] * .72, fl * 1.)


def hand(X, n, S):
    w = which(X, S); nail = w == 'nails'; cr = crevice(S['prog'], X, n, .008, 3); a = fbm(X, 18, 4, 2); b = fbm(X, 75, 3, 3); x = (np.abs(X[:, 0]) - G.WRI[0]) / G.HAND_L; t = ss(.22, .92, x + .07 * a); c = mix(rgb(.455, .412, .395), rgb(.600, .545, .515), ss(-.3, .35, a)); c = mix(c, rgb(.62, .50, .47), ss(.1, .5, b) * .3); Y = X + .009 * fbm(X, 44, 2, 9)[:, None]; v = ss(.90, .98, ridge(Y, 31, 2, 5)) * ss(.2, .8, n[:, 2]); c = mix(c, rgb(.150, .265, .275), v * .40); c = mix(c, rgb(.055, .122, .132), t * .88); c = mix(c, rgb(.18, .12, .12), np.clip(cr * 1.2, 0, 1) * .6); wr = ridge(X * (3.2, 1, 1), 38, 3, 4)
    c = np.where(nail[:, None], mix(rgb(.045, .045, .055), rgb(.17, .15, .14), ss(0, .5, b)), c); return c * aof(S, .70)[:, None], np.where(nail, .22, .55 + .1 * b), 0, np.where(nail, .00004 * b, .00026 * (wr - .5) + .00015 * b + .0003 * v), None


def arm(X, n, S): x = np.abs(X[:, 0]); th = np.arctan2(X[:, 2] - G.S0[2], -(X[:, 1] - G.S0[1])); return bandage(X, S, n, x + .012 * np.cos(th) + .0006 * fbm(X, 30, 2, 3), rgb(.520, .470, .390))


def quills(X, n, S):
    t = attr(S, 0); i = np.round(attr(S, 1)); a = fbm(X, 25, 3, 2) * .12 + .05 * np.sin(i * 7.3); q = t + a; dk = np.clip(ss(.22, .27, q) * ss(.40, .35, q) + ss(.53, .58, q) * ss(.72, .67, q) + ss(.86, .91, q), 0, 1); c = mix(rgb(.87, .81, .68), rgb(.050, .110, .122), dk * .94); c = mix(c, rgb(.36, .27, .19), ss(.12, .0, t) * .8); return c * aof(S, .60)[:, None], .40, 0, .00010 * np.sin(t * 260), None


# ------------------------------------------------------------------ cane and flask cage
def cane(X, n, S):
    c, ro, h, cr, ed = bone(X, n, S, .006, f=4.5); w = which(X, S); L = X - G.CANE; z = L[:, 2]; j = fbm(X, 60, 3, 51); q = unit(np.array([0, -.22, -1.])); m = np.zeros(len(X)); s = np.full(len(X), 9.)
    for i, t1 in enumerate((.37, .69, 1.0)): k = w == f'plate{i}'; s[k] = np.abs((L[k] - (0, 0, -.06 - .75 * t1)) @ q)
    c, h, ro = glaze(X, n, S, c, h, ro, ss(.046, .016, s * (1 + .9 * j)), cr, ed, 4.5); g = ln(s - .0500, .0010, .0005) * (s < 1); c = mix(c, GOLD, g * .9); me = .85 * g; core = w == 'core'; c = np.where(core[:, None], INK, c); cl = w == 'claw'; gr = fbm(X * (60, 60, 9), 1., 4, 3); hc = mix(rgb(.075, .070, .082), rgb(.185, .160, .155), ss(-.2, .4, gr)); hc = mix(hc, rgb(.62, .33, .06), ss(-.945, -.985, z) * .8) * aof(S, .7)[:, None]; c = np.where(cl[:, None], hc, c); ro = np.where(cl, .28, ro)
    f = (z + .058) / .0062 + np.arctan2(L[:, 1], L[:, 0]) / (2 * np.pi); u = f - np.floor(f); hg = np.sqrt(np.clip(1 - (2 * u - 1) ** 2, 0, 1)); gp = w == 'grip'; gc = mix(rgb(.105, .060, .036), rgb(.235, .140, .078), ss(-.2, .3, j)) * (.45 + .55 * hg)[:, None] * aof(S, .7)[:, None]; return np.where(gp[:, None], gc, c), np.where(gp, .66, ro), np.where(gp | cl | core, 0, me), np.where(gp, .0011 * hg, np.where(cl, .0002 * gr, h * .7)), None


def cage(X, n, S):
    c, ro, h, cr, ed = bone(X, n, S, .005, f=4.5); w = which(X, S); P, q, o = G.flask_at(); z = (X[:, 2] - (P + o)[2]) / G.FLR; c, h, ro = glaze(X, n, S, c, h, ro, ss(.80, 1.05, np.abs(z) + .25 * fbm(X, 60, 3, 5)), cr, ed, 4.5); t = w == 'sting'; return np.where(t[:, None], INK, c), np.where(t, .3, ro), 0, h * .6, None
