"""colours of Orrik, spider form. every painter gets points on the sculpt and returns colour (sRGB), roughness, metal, relief in metres"""
import numpy as np
from paint import *
from sdf import eval_group_points, unit
import orrik_model as G
TEAL, TEALD, INK = rgb(.085, .335, .345), rgb(.035, .150, .165), rgb(.050, .052, .062)
HOLES = ('sockets', 'seam', 'slits', 'trim')


def which(X, S):
    """name of the sculpt group every point belongs to"""
    nm = S['names']; return np.array(nm)[groups_at(S['prog'], X, [i for i, k in enumerate(nm) if k in HOLES])]


def attr(S, k=0): A = S['attr'][S['weld']][:, k]; return (A[S['tris'][S['tri']]] * S['w']).sum(1)


def lips(X, S, tag, P0, P1, B, slant, u=None):
    """distance from the cut edge of the plate a point lies on (metres, large when it is on no plate) and the plate index"""
    d, up, at = G.axis(P0, P1, u); w = which(X, S); o = np.full(len(X), 9.); k = np.full(len(X), -1); q = unit(d + up * slant)
    for i, (t0, t1) in enumerate(B): m = w == f'{tag}{i}'; o[m] = np.abs((X[m] - at(t1)) @ q); k[m] = i
    return o, k


def bone(X, n, S, r=.05, dirt=1., f=1.):
    P = S['prog']; cr = crevice(P, X, n, r, 4); ho = hollow(P, X, n, r * .35); a = fbm(X, 2.2 * f, 4, 3); b = fbm(X, 9 * f, 4, 5); fine = fbm(X, 55, 2, 1); edge = ss(.08, .55, -ho); Y = X + np.stack([fbm(X, 6, 3, 11), fbm(X, 6, 3, 12), fbm(X, 6, 3, 13)], 1) * .10
    c = mix(rgb(.640, .555, .415), rgb(.850, .790, .655), ss(-.30, .35, a + .4 * b)); c = mix(c, rgb(.935, .890, .775), edge * .55); crack = ss(.930, .985, ridge(Y, 3.1 * f, 3, 7)) * ss(-.12, .22, fbm(X, 1.3 * f, 3, 21)); c = mix(c, rgb(.235, .165, .115), crack * .78)
    c = mix(c, rgb(.265, .200, .145), np.clip(cr * 1.25, 0, 1) * .80 * dirt); pat = ss(.02, .30, fbm(X, 3.3 * f, 4, 31)) * ss(.06, .50, cr + .10); c = mix(c, rgb(.165, .365, .350), pat * .60); c = c * (.72 + .28 * S['ao'])[:, None]
    return c, .50 + .18 * cr - .10 * edge + .10 * b, .0017 * b + .00035 * fine - .0022 * crack, cr, edge


def lacquer(X, n, S, c, h, ro, m, cr, edge):
    """beetle-green glaze laid over the bone where m = 1; worn through on the edges"""
    b = fbm(X, 13, 4, 41); m = np.clip(m * (1 - .75 * edge) * ss(-.42, -.18, b + .12), 0, 1); t = mix(TEALD, TEAL, ss(-.3, .4, fbm(X, 5, 3, 43))); t = mix(t, rgb(.20, .52, .47), ss(.35, .95, n[:, 2]) * .35); t = t * (1 - .55 * cr)[:, None] * (.70 + .30 * S['ao'])[:, None]; return mix(c, t, m), h + .0005 * m, ro * (1 - m) + (.27 + .10 * ss(-.2, .3, b)) * m


def plated(X, n, S, tag, P0, P1, B, slant, u=None, wid=.075, f=1., full=0.):
    c, ro, h, cr, ed = bone(X, n, S, .045, f=f); s, k = lips(X, S, tag, P0, P1, B, slant, u); jag = .55 * fbm(X, 16, 3, 51) + .35 * fbm(X, 45, 2, 52); m = np.where(k >= 0, np.maximum(ss(wid * 1.25, wid * .35, s * (1 + 1.2 * jag)), full), 0); c, h, ro = lacquer(X, n, S, c, h, ro, m, cr, ed)
    line = np.where(k >= 0, np.exp(-((s - wid * 1.32) / .0035) ** 2), 0); c = mix(c, rgb(.30, .20, .10), line * .5); gr = np.where(k >= 0, .5 + .5 * np.sin(s * 210 + 5 * fbm(X, 7, 2, 53)), 0); h = h + .0007 * gr * (m < .5); return c, ro, h, cr, ed, k


Z0 = np.zeros(3)


def femur(X, n, S):
    c, ro, h, cr, ed, k = plated(X, n, S, 'plate', Z0, G.KNEE, [(.03, .50), (.40, .90)], .35); w = which(X, S); t = ss(.30, .85, X @ unit(G.KNEE) / np.linalg.norm(G.KNEE)); horn = np.isin(w, ('thorn', 'fins')); l = np.where(horn, ss(.02, .20, (X @ G.axis(Z0, G.KNEE)[1]) - .16), 0); c = mix(c, INK, l * .85); core = w == 'core'; c = np.where(core[:, None], INK * (.8 + .5 * fbm(X, 8, 3, 2))[:, None], c); return c, np.where(core, .62, ro - .12 * l), 0, h


def tibia(X, n, S):
    c, ro, h, cr, ed, k = plated(X, n, S, 'plate', G.KNEE, G.ANK, [(.095, .46), (.37, .71), (.63, .905)], .35, wid=.065); w = which(X, S); d, u, at = G.axis(G.KNEE, G.ANK); q = np.where(w == 'comb', ss(.075, .15, -((X - G.KNEE) @ u)), 0); c = mix(c, INK, q * .9); core = w == 'core'; c = np.where(core[:, None], INK * (.8 + .5 * fbm(X, 8, 3, 2))[:, None], c); return c, np.where(core, .62, ro - .1 * q), 0, h


def claw(X, n, S):
    d, u, at = G.axis(G.ANK, G.TIP); L = np.linalg.norm(G.TIP - G.ANK); t = (X - G.ANK) @ d / L; y = X[:, 1]; q = np.stack([y * 9, (X - G.ANK) @ u * 9, t * 1.6], 1); g = fbm(q, 3.0, 5, 2); fib = ridge(q * (3, 3, .5), 2.5, 3, 6); cr = crevice(S['prog'], X, n, .03, 3); ed = ss(.08, .5, -hollow(S['prog'], X, n, .012)); w = which(X, S)
    c = mix(rgb(.075, .070, .082), rgb(.185, .160, .155), ss(-.2, .4, g)); c = mix(c, rgb(.42, .37, .32), ed * .40); c = mix(c, rgb(.62, .33, .06), ss(.80, 1.0, t + .10 * g) * .85); c = c * (1 - .5 * cr)[:, None] * (.75 + .25 * S['ao'])[:, None]; cb, rb, hb, _, _ = bone(X, n, S, .03); k = (w == 'collar') * 1.; c = mix(c, cb * .92, k); return c, np.where(k > .5, rb, .27 + .14 * ss(-.2, .3, g)), 0, np.where(k > .5, hb, .0007 * g + .0008 * (fib - .5))


def joint(X, n, S):
    a = fbm(X, 6, 4, 2); d = np.minimum.reduce([np.linalg.norm(X - p, axis=1) for p in (Z0 - .08, G.KNEE, G.ANK)]); wr = .5 + .5 * np.sin(d * 230 + 4 * a); c = mix(rgb(.050, .050, .060), rgb(.120, .105, .115), ss(-.3, .4, a)) * (.70 + .30 * wr)[:, None] * (.65 + .35 * S['ao'])[:, None]; return c, .52 + .1 * a, 0, .0022 * wr


def thorax(X, n, S):
    c, ro, h, cr, ed, k = plated(X, n, S, 'shield', G.v3(0, -.96, 1.80), G.v3(0, .95, 1.83), [(.00, .26), (.19, .50), (.43, .75), (.68, .99)], .8, (0, 0, 1), wid=.13); w = which(X, S); b = np.isin(w, ('core', 'belly')); dk = mix(INK, rgb(.17, .15, .155), ss(-.2, .4, fbm(X, 5, 4, 4))) * (1 - .45 * cr)[:, None] * (.7 + .3 * S['ao'])[:, None]; c = np.where(b[:, None], dk, c); f = w == 'flange'; q = np.where(f, ss(.46, .60, np.hypot(X[:, 0], X[:, 1] * .62)), 0); return mix(c, INK, q * .8), np.where(b, .46, ro), 0, h


def cage(X, n, S):
    c, ro, h, cr, ed = bone(X, n, S, .045); w = which(X, S); i = np.where(np.isin(w, ('ribs',)), ss(2.05, 1.60, X[:, 2]) * ss(.15, .45, np.abs(X[:, 0])), 0); c = mix(c, rgb(.46, .22, .07), i * .45); tl = ss(1.05, .66, X[:, 2]) * (X[:, 1] > 2.6); c = mix(c, INK, tl * .9)
    vt = w == 'vertebrae'; c, h, ro = lacquer(X, n, S, c, h, ro, np.where(vt, ss(-.05, .30, fbm(X, 4, 3, 61)) * .8, 0), cr, ed); rings = .5 + .5 * np.sin(np.linalg.norm(X - (0, 2.0, 1.9), axis=1) * 150 + 6 * fbm(X, 5, 2, 62)); return c, ro - .15 * tl, 0, h + .0008 * rings


def sac(X, n, S):
    P = S['prog']; cr = crevice(P, X, n, .09, 4); a = fbm(X, 2.0, 4, 2); b = fbm(X, 8, 4, 3); Y = X + np.stack([fbm(X, 3, 3, 71), fbm(X, 3, 3, 72), fbm(X, 3, 3, 73)], 1) * .22; v1 = ss(.86, .97, ridge(Y, 1.9, 2, 5)); v2 = ss(.88, .97, ridge(Y, 5.2, 2, 6)) * .7; v = np.maximum(v1, v2); lo = ss(2.55, 1.35, X[:, 2])
    c = mix(rgb(.930, .560, .110), rgb(1.0, .770, .270), ss(-.25, .35, a + .3 * b)); c = mix(c, rgb(.760, .270, .040), lo * .55); c = mix(c, rgb(.330, .085, .030), np.clip(cr * 1.5, 0, 1) * .85); c = mix(c, rgb(.360, .075, .035), v * .72); sp = cells(X, 13, 4); c = mix(c, rgb(1., .90, .52), ss(.20, .05, sp[:, 0]) * .35); return c * (.62 + .38 * S['ao'])[:, None], .20 + .16 * cr + .06 * b, 0, .0045 * v + .0020 * b


def cloth(X, n, S, base=TEAL, worn=1., prog=True):
    a = fbm(X, 2.8, 4, 2); b = fbm(X, 15, 3, 9); tw = np.sin((X[:, 0] * .9 + X[:, 2] + X[:, 1] * .7) * 620) * np.sin((X[:, 0] * .9 - X[:, 2] + X[:, 1] * .7) * 620); c = base * (.86 + .55 * a + .22 * b)[:, None]
    if prog: cr = crevice(S['prog'], X, n, .05, 3); ed = ss(.10, .55, -hollow(S['prog'], X, n, .014))
    else: cr = ed = np.zeros(len(X))
    ao = 1. if S['ao'] is None else S['ao']; c = c * (1 - .50 * cr)[:, None]; c = mix(c, rgb(.36, .50, .46), ed * .45 * worn * ss(-.2, .2, b)); c = mix(c, rgb(.150, .125, .095), ss(.10, .42, fbm(X, 1.9, 4, 77)) * .45 * worn); return c * np.reshape(.68 + .32 * ao, (-1, 1)), .86 + .08 * a, 0, .00040 * tw + .0014 * b


def coat(X, n, S):
    c, r, m, h = cloth(X, n, S); w = which(X, S); l = w == 'lapel'; c = np.where(l[:, None], c * .55 + rgb(.018, .020, .026), c); return c, r, m, h


def collar(X, n, S):
    c, r, m, h = cloth(X, n, S); q = X - G.v3(0, -.80, 0); R = np.hypot(q[:, 0] / 1.08, q[:, 1]); ins = ((n[:, 0] * q[:, 0] + n[:, 1] * q[:, 1]) < 0); c = np.where(ins[:, None], mix(rgb(.42, .235, .055), rgb(.62, .37, .09), ss(-.3, .4, fbm(X, 4, 4, 81))) * (.55 + .45 * S['ao'])[:, None], c); return c, r, m, h


def sleeve(X, n, S):
    c, r, m, h = cloth(X, n, S); x = np.abs(X[:, 0]); s = np.exp(-((x - 1.045 - .012 * fbm(X, 9, 2, 3)) / .009) ** 2); c = mix(c, rgb(.62, .44, .17), s * .85); return c, r - .2 * s, m, h + .0012 * s


def chest(X, n, S):
    cr = crevice(S['prog'], X, n, .04, 3); a = fbm(X, 5, 4, 2); q = np.abs(np.sin((X[:, 0] + X[:, 2]) * 42)) * np.abs(np.sin((X[:, 0] - X[:, 2]) * 42)); c = mix(rgb(.070, .072, .086), rgb(.150, .140, .150), ss(-.3, .4, a)) * (1 - .5 * cr)[:, None] * (.7 + .3 * S['ao'])[:, None] * (.75 + .35 * ss(.02, .2, q))[:, None]; return c, .66 + .1 * a, 0, .0020 * ss(0, .25, q)


def strips(X, n, S):
    v, u = attr(S, 0), attr(S, 1); c, r, m, h = cloth(X, n, S, prog=False); j = .06 * fbm(X, 9, 3, 5); e = np.exp(-((np.abs(u) - .86 + j * .2) / .035) ** 2) * ss(1.02, .85, v); zz = np.abs(((v * 11) % 1) - .5) * 2; ch = np.exp(-(((np.abs(u) * 1.15 + zz * .16) - .52) / .045) ** 2) * ss(.52, .60, v) * ss(.90, .82, v); c = mix(c, rgb(.66, .47, .185), np.clip(e + ch, 0, 1) * ss(-.42, -.1, fbm(X, 18, 3, 8)) * .9)
    c = mix(c, rgb(.115, .092, .070), ss(.62, 1.02, v + 1.6 * j) * .80); back = S['side'] < 0 if 'side' in S else np.zeros(len(X), bool); return c, r, m, h + .0011 * np.clip(e + ch, 0, 1)


def forearm(X, n, S): a = fbm(X, 7, 4, 2); x = np.abs(X[:, 0]); wr = .5 + .5 * np.sin(x * 150 + 40 * X[:, 2] + 3 * a); c = mix(rgb(.30, .265, .225), rgb(.46, .41, .345), ss(-.2, .4, a)) * (.60 + .40 * wr)[:, None] * (.62 + .38 * S['ao'])[:, None]; return c, .82, 0, .0028 * wr          # wound with bandage


def bracer(X, n, S):
    Y = np.abs(X) * (1, 0, 0) + X * (0, 1, 1); s = np.full(len(X), 9.); w = which(X, S); d, u, at = G.axis(G.ELB, G.WRI, (0, 0, 1)); q = unit(d + u * .5); c, ro, h, cr, ed = bone(X, n, S, .03)
    for sg in (1, -1):
        for i, t1 in enumerate((.52, .72, .92)): m = w == f'br{sg}{i}'; s[m] = np.abs((Y[m] - at(t1)) @ q)
    c, h, ro = lacquer(X, n, S, c, h, ro, ss(.070, .022, s * (1 + .9 * fbm(X, 16, 3, 51))), cr, ed); fn = np.char.startswith(w.astype(str), 'fin'); return mix(c, INK, np.where(fn, ss(2.83, 2.90, X[:, 2]), 0) * .8), ro, 0, h


def pauldron(X, n, S):
    c, ro, h, cr, ed = bone(X, n, S, .035); c, h, ro = lacquer(X, n, S, c, h, ro, np.ones(len(X)), cr, ed); w = which(X, S); Y = np.abs(X) * (1, 0, 0) + X * (0, 1, 1); d, u, at = G.axis(G.SHO, G.ELB, (0, 0, 1)); q = unit(d + u * .6); s = np.full(len(X), 9.)
    for sg in (1, -1):
        for i, t1 in enumerate((.10, .25, .41)): m = w == f'pd{sg}{i}'; s[m] = np.abs((Y[m] - at(t1)) @ q)
    g = np.exp(-((s - .030) / .0055) ** 2) * ss(-.35, -.1, fbm(X, 20, 3, 6)); c = mix(c, rgb(.78, .57, .24), g); cs = np.char.startswith(w.astype(str), 'crest'); c = mix(c, rgb(.86, .80, .67), np.where(cs, ss(2.96, 3.06, X[:, 2]), 0) * .75); return c, ro, g * .9, h + .0009 * g


def hand(X, n, S):
    w = which(X, S); nail = w == 'nails'; cr = crevice(S['prog'], X, n, .018, 3); a = fbm(X, 8, 4, 2); b = fbm(X, 34, 3, 3); x = np.abs(X[:, 0]); t = ss(1.80, 2.13, x + .02 * a); c = mix(rgb(.445, .405, .390), rgb(.585, .535, .505), ss(-.3, .35, a)); c = mix(c, rgb(.62, .50, .47), ss(.1, .5, b) * .3); Y = X + .02 * fbm(X, 20, 2, 9)[:, None]; v = ss(.90, .98, ridge(Y, 14, 2, 5)) * ss(.2, .8, n[:, 2]); c = mix(c, rgb(.150, .265, .275), v * .45); c = mix(c, rgb(.060, .130, .140), t * .86); c = mix(c, rgb(.18, .12, .12), np.clip(cr * 1.2, 0, 1) * .6)
    c = np.where(nail[:, None], mix(rgb(.045, .045, .055), rgb(.17, .15, .14), ss(0, .5, b)), c); wr = ridge(X * (3.2, 1, 1), 16, 3, 4); return c * (.70 + .30 * S['ao'])[:, None], np.where(nail, .22, .55 + .1 * b), 0, np.where(nail, .0001 * b, .0007 * (wr - .5) + .0004 * b + .0008 * v)


def mask(X, n, S):
    c, ro, h, cr, ed = bone(X, n, S, .035, f=1.5); Y = np.abs(X) * (1, 0, 0) + X * (0, 1, 1); j = fbm(X, 14, 4, 91); y = -X[:, 1]
    for ce, nn, r in G.LENS: d = np.linalg.norm(Y - ce, axis=1) / r; m = ss(2.05, 1.70, d + 1.0 * j); c, h, ro = lacquer(X, n, S, c, h, ro, m, cr, ed)
    e = G.LENS[0][0]; tear = np.exp(-((Y[:, 0] - (.112 - .30 * np.clip(3.30 - X[:, 2], 0, 1) * .5)) / (.020 + .010 * j)) ** 2) * ss(3.33, 3.28, X[:, 2]) * ss(3.10 + .05 * j, 3.17, X[:, 2]) * (y > 1.10); c, h, ro = lacquer(X, n, S, c, h, ro, tear, cr, ed)
    st = np.exp(-((X[:, 0]) / (.013 + .008 * j)) ** 2) * ss(1.05, 1.15, y) * ss(1.60, 1.50, y + .1 * j) * (n[:, 2] > .1); c, h, ro = lacquer(X, n, S, c, h, ro, st * .9, cr, ed); tip = ss(1.50, 1.76, y + .07 * j + .22 * np.clip(3.05 - X[:, 2], 0, 1)); c = mix(c, rgb(.085, .076, .080) * (1 + 1.2 * ridge(X * (3, 1, 1), 8, 3, 4))[:, None], tip * .93); neck = ss(3.17, 3.08, X[:, 2]) * (y < 1.06); c = mix(c, INK, neck); return c, ro - .20 * tip, 0, h


def lens(X, n, S):
    Y = np.abs(X) * (1, 0, 0) + X * (0, 1, 1); d = np.minimum.reduce([np.linalg.norm(Y - c, axis=1) / r for c, _, r in G.LENS]); a = fbm(X, 18, 3, 2); c = mix(rgb(1., .800, .300), rgb(.860, .330, .030), ss(.25, 1.0, d + .3 * a)); return mix(c, rgb(.30, .085, .015), ss(.86, 1.02, d)), .10, 0, None


def brass(X, n, S):
    cr = crevice(S['prog'], X, n, .012, 3); a = fbm(X, 24, 4, 2); v = np.clip(ss(.25, .8, cr) + ss(.22, .45, a) * .5, 0, 1); c = mix(rgb(.800, .580, .250), rgb(.560, .375, .140), ss(-.2, .4, a)); return mix(c, rgb(.205, .420, .370), v * .75) * (.72 + .28 * S['ao'])[:, None], .30 + .35 * v, 1 - .85 * v, .0003 * a


def belt(X, n, S):
    cr = crevice(S['prog'], X, n, .02, 3); a = fbm(X, 7, 4, 2); b = cells(X, 95, 3); g = ss(0, .2, b[:, 1] - b[:, 0]); ed = ss(.1, .5, -hollow(S['prog'], X, n, .008)); c = mix(rgb(.165, .088, .046), rgb(.330, .190, .100), ss(-.3, .4, a)); c = mix(c, rgb(.56, .38, .22), ed * .55) * (1 - .4 * cr)[:, None] * (.7 + .3 * S['ao'])[:, None]; return c * (.88 + .12 * g)[:, None], .56 + .1 * a, 0, .0005 * g


def glass(X, n, S):
    Y = np.abs(X) * (1, 0, 0) + X * (0, 1, 1); best = np.full(len(X), 9.); s = np.zeros(len(X))
    for ph, _ in G.VIAL: c, d, q = G.vial_axis(ph, 1); e = np.linalg.norm(Y - c, axis=1); m = e < best; best[m] = e[m]; s[m] = (Y[m] - c) @ d
    f = ss(-.012, .0, s + .003 * fbm(X, 40, 2, 3)); c = mix(rgb(.400, .470, .430), rgb(1., .610, .110), f); c = mix(c, rgb(.560, .180, .020), ss(.045, .090, s) * .8); return mix(c, rgb(1., .88, .52), np.exp(-((s + .004) / .004) ** 2)), .08, 0, None


def fang(X, n, S):
    c, ro, h, cr, ed = bone(X, n, S, .025, f=1.5); c, h, ro = lacquer(X, n, S, c, h, ro, np.ones(len(X)), cr, ed); y = -X[:, 1]; t = ss(1.30, 1.50, y + .05 * fbm(X, 12, 3, 2)); return mix(c, rgb(.62, .34, .07), t * .9), ro, 0, h


def fang2(X, n, S):
    c, ro, h, cr, ed = bone(X, n, S, .02, f=1.8); t = ss(1.16, 1.32, -X[:, 1] + .04 * fbm(X, 14, 3, 2)); return mix(c, INK, t * .9), ro - .1 * t, 0, h


def quills(X, n, S):
    t = attr(S, 0); a = fbm(X, 11, 3, 2) * .16; q = t + a; dk = np.clip(ss(.20, .26, q) * ss(.41, .35, q) + ss(.54, .60, q) * ss(.74, .68, q) + ss(.86, .92, q), 0, 1); c = mix(rgb(.86, .80, .67), rgb(.055, .120, .130), dk * .93); c = mix(c, rgb(.36, .27, .19), ss(.14, .0, t) * .8); return c * (.62 + .38 * (1 if S['ao'] is None else S['ao']))[:, None] if S['ao'] is not None else c, .42, 0, .0004 * np.sin(t * 160)


def palps(X, n, S): t = attr(S, 0); a = fbm(X, 14, 3, 2); r = .5 + .5 * np.sin(t * 175); c = mix(TEALD, TEAL, ss(-.2, .3, a)) * (.60 + .45 * r)[:, None]; return mix(c, rgb(.66, .36, .07), ss(.88, 1., t) * .8), .40, 0, .0012 * r
