"""figure.py volumes -> dense meshes -> folds, creases, cracks, chips, colour"""
import sys, time, numpy as np
import figure as f
from sdf import *
from detail import *
from detail import paint_noise
v3 = f.v3
ss = lambda a, b, x: (lambda t: t * t * (3 - 2 * t))(np.clip((np.asarray(x) - a) / (b - a), 0, 1))
t00 = time.time()
def log(*a): print(f'[{time.time()-t00:6.1f}s]', *a, flush=True)


def cached(tag, fn):
    """reuse expensive geometry while only the surface pass changes"""
    import hashlib, os
    k = hashlib.md5((open('figure.py').read() + open('sdf.py').read() + tag).encode()).hexdigest()[:12]
    p = f'cache/{k}.npz'
    if os.path.exists(p):
        z = np.load(p); return [z[n] for n in z.files]
    r = fn(); np.savez(p, *r); return r


TAG = ['']


def mesh_cached(m, h, lo, hi, name):
    TAG[0] = f'{name}{h}{lo}{hi}'
    V, F, N = cached(TAG[0], lambda: m.mesh(h, lo, hi)); TAG[0] += 'polish30'
    st, nb = edges_csr(F, len(V)); V, N, _ = polish_creases(V, F, N, st, nb, it=30)
    m.P = m.compile(); return V, F, N


def convexity(V, N, st, nb, h):
    """0..1, sharp convex edges; evened out along the edge so that chips do not follow single vertices"""
    c0 = curvature(V, N, st, nb, max(4, int(12 * (.0075 / h) ** 2))); c0 = smooth(c0[:, None], st, nb, 4, .6)[:, 0]
    return np.clip(c0 / (np.percentile(c0, 97) + 1e-9), 0, 1)


def gdist(m, V, names, far=.12):
    return cached(TAG[0] + str(names), lambda: [_gdist(m, V, names, far)])[0]


def _gdist(m, V, names, far=.12):
    d = np.full(len(V), far)
    for i, n in enumerate(m.names):
        if n in names or any(n.startswith(q[:-1]) for q in names if q.endswith('*')):
            d = np.minimum(d, eval_group_points(V, m.P, i, far))
    return d


def arcs(st, r, clusters, R):
    """groups of roughly parallel skin folds on a tube; (u = along axis, v = angle * R)"""
    for (t, th, n, sp, half, w, a, bend) in clusters:
        for i in range(n):
            e = 1 - abs(2 * i / max(n - 1, 1) - 1) ** 2 * .45
            t0 = t + (i - (n - 1) / 2) * sp + r.normal(0, sp * .16)
            hf = half * e * r.uniform(.65, 1.15); c = th + r.normal(0, .14)
            x = np.linspace(-1, 1, 6)
            u = t0 + bend * x ** 2 * (1 if i >= (n - 1) / 2 else .6) + np.cumsum(r.normal(0, sp * .10, 6))
            for wr in (0, 2 * np.pi, -2 * np.pi):
                p = np.column_stack([u, (c + x * hf + wr) * R])
                if p[:, 1].max() > -np.pi * R - .1 and p[:, 1].min() < np.pi * R + .1:
                    st.add(p, w * r.uniform(.8, 1.25), -a * r.uniform(.65, 1.2))
                    if r.random() < .35:      # forked end
                        k = r.integers(3, 5); q = p[k] + np.array([r.choice([-1, 1]) * sp * .55, (p[5] - p[3])[1] * .9])
                        st.add([p[k], (p[k] + q) / 2 + [0, .01], q], w * .8, -a * .7)


def limb_detail(V, S, E, W, R, mask, r, clusters, up=(0, 0, 1)):
    C = catmull([S, S * .5 + E * .5, E, E * .5 + W * .5, W], 41)
    Nn, B, arc = tube_frames(C, up)
    tp = tube_param(V, C, Nn, B, arc)
    st = Strokes(); arcs(st, r, clusters, R)
    return st.apply(np.column_stack([tp[:, 0], tp[:, 1] * R]), mask), tp, arc


def finger_creases(V, mask):
    d = np.zeros(len(V))
    for g in f.REG:
        r = g['r']; q0 = .0 if g['name'].startswith('fist') else 1.0
        for i in range(3):
            b = g['J'][i]; dd = unit(g['D'][i] + (g['D'][i - 1] if i else 0)); nn = unit(g['N'][i] + (g['N'][i - 1] if i else 0)); la = np.cross(dd, nn)
            idx = np.where((np.abs(V - b) < r * 1.7).all(1))[0]
            if not len(idx): continue
            q = (V[idx] - b) / r; c = q @ dd; pal = -(q @ nn); l = q @ la
            fall = ss(1.65, 1.2, np.linalg.norm(q, axis=1))
            s = np.zeros(len(idx))
            for c0 in ((-.12, .16) if i else (.42,)):
                s -= .080 * np.exp(-((c - c0 - .05 * np.sin(3 * l)) / .085) ** 2) * ss(-.05, .45, pal)
            if i:
                for c0, a in ((-.46, .5), (-.22, .9), (.02, 1.0), (.26, .8)):
                    s -= .042 * a * q0 * np.exp(-((c - c0 - .16 * l * l * (1 if c0 > 0 else -1) - .03 * np.sin(7 * l + c0 * 9)) / .07) ** 2) * ss(.25, .75, -pal) * ss(1.0, .6, np.abs(l))
            d[idx] += s * r * fall
    return d * mask


def palm_lines(V, name, mask):
    M, left = f.FRAMES[name]
    S = np.linalg.norm(M[:3, 0]); L = (V - M[:3, 3]) @ (M[:3, :3] / S) / S
    if left: L[:, 0] *= -1
    st = Strokes(); w, a = .020, -.022
    st.add([(-.52, .80), (-.22, .74), (.02, .52), (.06, .20), (-.02, -.02)][::1], w, a)        # life line
    st.add([(-.50, .84), (-.10, .70), (.28, .52), (.50, .46)], w, a)
    st.add([(.54, .72), (.18, .80), (-.12, .92), (-.22, 1.02)], w, a)
    st.add([(.02, .10), (.06, .45), (.02, .84)], w * .8, a * .6)
    r = np.random.default_rng(4)
    for _ in range(9):
        c = np.array([r.uniform(-.4, .45), r.uniform(.05, .85)]); t = r.uniform(0, np.pi); l = r.uniform(.06, .16); dv = np.array([np.cos(t), np.sin(t)])
        st.add([c - dv * l, c + r.normal(0, .015, 2), c + dv * l], w * .6, a * .5)
    for k in range(3):
        st.add([(-.34, -.06 - .05 * k), (0, -.03 - .055 * k), (.34, -.07 - .05 * k)], w * .9, a * .8)
    side = ss(.02, -.06, L[:, 2])
    out = st.apply(L[:, :2], mask * side * (np.abs(L[:, 0]) < .8)) * S
    st = Strokes()                                       # back of the hand / wrist
    for k in range(5):
        st.add([(-.36, -.10 - .055 * k), (0, -.06 - .06 * k + r.normal(0, .01)), (.36, -.11 - .055 * k)], w, a * .8)
    for _ in range(14):
        c = np.array([r.uniform(-.4, .4), r.uniform(.1, .75)]); l = r.uniform(.07, .16)
        st.add([c - [l, .02], c + r.normal(0, .012, 2), c + [l, -.02]], w * .7, a * .5)
    return out + st.apply(L[:, :2], mask * (1 - side) * (np.abs(L[:, 0]) < .8)) * S


def face_strokes(V, mask):
    L = (V - f.HEAD_C) @ f.HEAD_R / f.HEAD_S
    st = Strokes(); r = np.random.default_rng(8)
    def both(p, w, a, **k):
        p = np.asarray(p, float); st.add(p, w, a, **k); st.add(p * [-1, 1] + r.normal(0, .006, p.shape), w * r.uniform(.9, 1.1), a * r.uniform(.85, 1.15), **k)
    w, a = .019, -.024
    # nose root, brow, temple
    for z, h, k in ((-.005, .085, 1), (.045, .10, .9), (-.115, .085, .7)): st.add([(-h, z + .02), (0, z - .012), (h, z + .02)], w * .9, a * k)
    for x, z in ((.20, .13), (.29, .185), (.385, .245), (.48, .30), (.575, .355), (.67, .405)):
        both([(x + .035, z + .10), (x, z + .02), (x - .02, z - .075)], w * .8, a * .46)
    both([(.60, .14), (.72, .20), (.86, .30)], w, a); both([(.61, .09), (.76, .11), (.90, .17)], w, a); both([(.60, .04), (.74, .02), (.88, .04)], w, a * .9); both([(.58, -.01), (.70, -.06), (.82, -.10)], w * .9, a * .7)
    # under the eyes and cheeks
    both([(.17, -.10), (.36, -.150), (.60, -.03)], w, a); both([(.22, -.165), (.42, -.215), (.66, -.09)], w * .9, a * .8); both([(.30, -.22), (.47, -.265), (.68, -.16)], w * .8, a * .5)
    both([(.40, -.17), (.58, -.33), (.73, -.55), (.76, -.80)], w * 1.3, a * 1.2); both([(.60, -.20), (.76, -.42), (.84, -.66)], w * 1.1, a * .9); both([(.74, -.22), (.86, -.42), (.90, -.60)], w * .9, a * .7)
    both([(.55, -.66), (.66, -.78), (.68, -.95)], w, a * .9); both([(.60, -.88), (.56, -1.0), (.44, -1.08)], w, a * .8)
    # muzzle, philtrum, lips
    both([(.045, -.43), (.055, -.50), (.075, -.565)], w, a * .8)
    for x in np.linspace(.05, .47, 9):
        x += r.normal(0, .012); z = -.60 - .16 * x ** 2 * 1.6
        both([(x, z + .055), (x + r.normal(0, .008), z + .02), (x + .004, z - .012)], .011, a * .5)
        both([(x + .02, z - .085), (x + .02 + r.normal(0, .008), z - .13), (x + .026, z - .19)], .012, a * .55)
    for x in (.14, .24, .33): both([(x, -.45), (x + .035, -.51), (x + .05, -.57)], .013, a * .5)
    # chin and throat
    for z, h, k in ((-.90, .22, .9), (-.965, .27, .7), (-1.03, .22, .6)): st.add([(-h, z - .03), (-h * .3, z + .012), (h * .4, z + .008), (h, z - .035)], w, a * k)
    for z, h, k in ((-1.13, .55, 1.1), (-1.20, .50, .9), (-1.27, .40, .7)): st.add([(-h, z + .10), (0, z), (h, z + .10)], w * 1.2, a * k)
    front = ss(-.12, -.34, L[:, 1])
    return st.apply(L[:, [0, 2]], mask * front) * f.HEAD_S


def torso_strokes(V, mask, r):
    th = np.arctan2(V[:, 0] - .02, -(V[:, 1] - .12)); uv = np.column_stack([V[:, 2], th])
    st = Strokes(); w, a = .013, -.015
    def arc(z, c, h, bend, n, sp, k=1.0):
        for i in range(n):
            x = np.linspace(-1, 1, 6); hf = h * r.uniform(.6, 1.1); cc = c + r.normal(0, .06)
            st.add(np.column_stack([z + (i - (n - 1) / 2) * sp + bend * x ** 2 + np.cumsum(r.normal(0, .006, 6)), cc + x * hf]), w * r.uniform(.8, 1.25), a * k * r.uniform(.7, 1.2))
    arc(2.62, -.55, .55, .10, 4, .075); arc(2.42, -.35, .6, .08, 4, .07, 1.1); arc(2.60, .45, .4, .08, 3, .07)
    arc(3.25, -.55, .30, -.05, 3, .07, .7); arc(2.66, -1.45, .42, .06, 4, .10, .75); arc(2.62, 1.55, .42, .06, 4, .10, .75)
    for c in (2.35, -2.35): arc(2.50, c + r.normal(0, .1), .40, .09, 4, .10, .7); arc(3.08, c + r.normal(0, .15), .26, -.06, 2, .10, .6)
    arc(3.55, 2.95, .26, -.08, 3, .09, .7); arc(3.55, -2.95, .26, -.08, 3, .09, .7); arc(2.28, 2.9, .36, .05, 3, .08, .8); arc(2.28, -2.9, .36, .05, 3, .08, .8)
    return st.apply(uv, mask)


def finish(V, F, N, disp, crackmask, st, nb, it=(2, 10, 40)):
    V2 = V + N * disp[:, None]
    N2 = vnormals(V2, F); N2 *= np.sign((N2 * N).sum(1).mean())
    V2, _, _ = polish_creases(V2, F, N2, st, nb, it=12, lo=.16, hi=.42, grow=1, keep=None if crackmask is None else np.clip(crackmask * 1.5, 0, 1))
    N2 = vnormals(V2, F); N2 *= np.sign((N2 * N).sum(1).mean())
    c = [curvature(V2, N2, st, nb, i) for i in it]
    return V2, N2, c


STONE_G, STONE_S = np.array([.262, .325, .280]), np.array([.270, .362, .300])


def paint(V, N, c, crack, base, r_seed=0, wear=1.0, dirt=1.0):
    """albedo from curvature: dark crevices, worn bright edges, mineral stains"""
    from detail import paint_noise
    n1, n2, n3 = paint_noise(V, float(r_seed))
    h = np.percentile(np.abs(c[1]), 90) + 1e-9; h0 = np.percentile(np.abs(c[0]), 90) + 1e-9; h2 = np.percentile(np.abs(c[2]), 90) + 1e-9
    cav = np.clip(-c[1] / h, 0, 1.6) * .55 + np.clip(-c[0] / h0, 0, 1.5) * .28 + np.clip(-c[2] / h2, 0, 1.4) * .34
    edge = np.clip(c[1] / h, 0, 1.6) * .42 + np.clip(c[0] / h0, 0, 1.5) * .22 + np.clip(c[2] / h2 - .15, 0, 1.2) * .22
    col = base[None] * (1 + .30 * n1[:, None] * np.array([1.0, .85, .95]) + .16 * n2[:, None])
    col = col * (1 - ss(.10, .55, n3)[:, None] * .22 * np.array([.55, .35, .95]))                    # warm mineral stains
    k = np.clip(cav * dirt, 0, 1)[:, None] ** .9
    col = col * (1 - k) + np.array([.026, .032, .027]) * k
    e = np.clip(edge * wear - .10, 0, 1)[:, None] * (1 - k)
    col = col * (1 - .46 * e) + np.array([.60, .70, .62]) * .46 * e
    col = col * (1 - .80 * np.clip(crack, 0, 1)[:, None])
    return np.clip(col, .012, .95), cav, edge


def giant(h, lo=None, hi=None, out='hi_giant'):
    m = f.giant(); V, F, N = mesh_cached(m, h, lo, hi, 'giant'); log('mesh', len(V))
    r = np.random.default_rng(21)
    dh = gdist(m, V, ['head', 'neck']); dt = gdist(m, V, ['torso']); dR = gdist(m, V, ['armR']); dL = gdist(m, V, ['armL'])
    dm = gdist(m, V, ['mane*']); dtk = gdist(m, V, ['tusks']); dfi = np.minimum(gdist(m, V, ['fist*']), .12); dop = gdist(m, V, ['open*']); dpm = gdist(m, V, ['palm']); dft = gdist(m, V, ['fr*', 'fl*'])
    log('regions')
    on = lambda d, w=.02: ss(w, w * .2, d)
    M_mane = on(dm) * (1 - on(dh, .012)); M_tusk = on(dtk, .008); M_head = on(dh) * (1 - M_tusk) * (1 - M_mane)
    M_hand = np.maximum(on(dfi), np.maximum(on(dop), on(dpm))); M_foot = on(dft)
    M_R = on(dR) * (1 - M_hand) * (1 - on(dm, .01)); M_L = on(dL) * (1 - M_hand)
    M_t = on(dt) * (1 - M_head) * (1 - on(dm, .01)) * (1 - .8 * np.maximum(M_R, M_L))
    d = np.zeros(len(V))
    P = np.pi
    a, w = .0165, .0135
    # t (along), angle, count, spacing, half angle, width, depth, bend
    dd, tp, arc = limb_detail(V, f.SR, f.ER, f.WR, .42, M_R, r, [
        (.42, .2, 6, .062, .85, w, a, .05), (.42, 2.6, 5, .066, .75, w, a, .05), (.78, -.6, 6, .058, .9, w, a, .06), (1.02, .5, 7, .052, .9, w, a * 1.1, .05), (1.02, 2.8, 6, .055, .9, w, a, .04),
        (1.30, 1.6, 6, .060, .8, w, a, .05), (1.32, -1.5, 6, .060, .8, w, a, .05), (1.66, .3, 6, .050, 1.0, w, a, .03), (1.70, 3.1, 6, .050, 1.0, w, a, .03), (1.80, -1.5, 4, .05, .8, w, a, .02), (1.80, 1.5, 4, .05, .8, w, a, .02)]); d += dd
    dd, tp, arc = limb_detail(V, f.SL, f.EL, f.WL, .48, M_L, r, [
        (.40, -2.4, 6, .070, .8, w, a, .06), (.40, 1.0, 6, .070, .8, w, a, .06), (.72, -1.2, 7, .064, .9, w, a, .06), (.80, 2.2, 6, .066, .9, w, a, .05), (1.10, -.6, 8, .056, .95, w, a * 1.15, .06),
        (1.12, 1.6, 8, .056, .95, w, a * 1.15, .06), (1.14, 3.1, 6, .058, .8, w, a, .05), (1.48, .2, 8, .058, 1.0, w, a, .05), (1.50, -1.9, 7, .060, .9, w, a, .05), (1.52, 2.2, 7, .060, .9, w, a, .05),
        (1.92, .6, 7, .050, 1.1, w, a, .03), (1.94, -2.2, 7, .050, 1.1, w, a, .03)]); d += dd
    d += finger_creases(V, np.maximum(M_hand, 0)); d += palm_lines(V, 'fist', on(dpm) * (V[:, 0] < -.5)); d += palm_lines(V, 'open', on(dpm) * (V[:, 0] > -.5))
    d += face_strokes(V, M_head); d += torso_strokes(V, M_t, r)
    for K, A, sx in ((f.KNR, f.ANR, -1), (f.KNL, f.ANL, 1)):
        dd, _, _ = limb_detail(V, K, K * .5 + A * .5 + v3(0, .05, 0), A + v3(0, -.35, -.12), .3, M_foot * (V[:, 0] * sx > 0), r, [(.62, 0, 6, .045, 1.2, .012, .012, .02), (.62, 3.1, 6, .045, 1.2, .012, .012, .02), (.92, 0, 5, .05, 1.0, .012, .012, .03)], up=(0, -1, .2)); d += dd
    log('strokes')
    st, nb = edges_csr(F, len(V))
    cn = convexity(V, N, st, nb, h)
    mk = np.clip(1 - .72 * M_head - .55 * M_hand - .3 * M_mane - 1.0 * M_tusk, 0, 1)
    s, ck = stone(V, cn, mk, .010, .0052, .0016, .017, .0085, 2.3, .56, .0075, .010)
    s *= np.clip(1 - .55 * M_head - 1.0 * M_tusk - .25 * M_hand, 0, 1)
    d += s; log('stone')
    V2, N2, c = finish(V, F, N, d, ck, st, nb, (2, 9, 40) if h < .012 else (1, 4, 14))
    col, cav, edge = paint(V2, N2, c, ck, STONE_G, 0)
    iv = np.array([.70, .64, .48]); t = M_tusk[:, None]; col = col * (1 - t) + t * iv * np.clip(1 - .75 * cav, .15, 1)[:, None]
    col = col * (1 - .10 * M_mane[:, None])
    log('paint'); f.save(out, V2, F, N2, C=col.astype(np.float32), R=np.stack([M_tusk, M_mane, ck, cav, edge], 1).astype(np.float32)); log('saved', out)


def snake(h, lo=None, hi=None, out='hi_snake'):
    m = f.snake(); V, F, N = mesh_cached(m, h, lo, hi, 'snake'); log('mesh', len(V)); r = np.random.default_rng(33)
    db = gdist(m, V, ['sbody']); dth = gdist(m, V, ['thorns']); dhd = gdist(m, V, ['shead', 'sjaw']); dcr = gdist(m, V, ['crest*', 'cheekfins'])
    on = lambda d, w=.018: ss(w, w * .2, d)
    M_th = np.maximum(on(dth, .010), on(dcr, .012)); M_h = on(dhd) * (1 - on(dcr, .012)); M_b = on(db) * (1 - M_th) * (1 - M_h)
    X = f.snake_curve(150); Nn, B, arc = tube_frames(X[:, :3], X[:, 4:7]); tp = tube_param(V, X[:, :3], Nn, B, arc); log('regions')
    st = Strokes(); R = .36; t = .25; cl = []
    while t < arc[-1] - .15:
        cl.append((t, np.pi, 1, .05, r.uniform(1.0, 2.1), .0125, .0150, r.uniform(-.03, .03)))
        if r.random() < .75: cl.append((t + .02, r.uniform(-1.6, 1.6), 1, .05, r.uniform(.4, .9), .0115, .0125, r.uniform(-.03, .03)))
        t += r.uniform(.042, .066)
    arcs(st, r, cl, R); d = st.apply(np.column_stack([tp[:, 0], tp[:, 1] * R]), M_b)
    # rings on the snout, folds round the eye and the jaw hinge
    H = lambda p: np.asarray(p, float) @ f.SH_R.T * f.SH_S + f.SH_C
    sn = catmull([(0, .30, .12), (0, .86, .13), (0, 1.32, -.04), (0, 1.66, -.42), (0, 1.80, -.92), (0, 1.74, -1.36), (0, 1.60, -1.62)], 60)
    Cw = H(sn); Ns, Bs, as_ = tube_frames(Cw, f.SH_R[:, 2] * .6 + f.SH_R[:, 1] * .8); ts = tube_param(V, Cw, Ns, Bs, as_)
    st = Strokes(); t = .22; cl = []
    while t < as_[-1] - .06:
        cl.append((t, r.normal(0, .25), 1, .03, r.uniform(1.0, 1.9), .0085, .0085, r.uniform(-.012, .012))); t += r.uniform(.030, .050)
    arcs(st, r, cl, .14); L = (V - f.SH_C) @ f.SH_R / f.SH_S
    d += st.apply(np.column_stack([ts[:, 0], ts[:, 1] * .14]), M_h * ss(.75, 1.0, L[:, 1]))
    st = Strokes(); w, a = .020, -.026
    for k in range(4): st.add([(.20 + .1 * k, .06 - .045 * k), (.52, .06 - .05 * k), (.86 - .05 * k, .10 - .045 * k)], w * .85, a * (.9 - .12 * k))
    for k in range(5): st.add([(-.42 + .055 * k, .20), (-.30 + .06 * k, -.10), (-.36 + .07 * k, -.50)], w, a * .8)
    for k in range(4): st.add([(.02 + .10 * k, -.52 - .11 * k), (.12 + .10 * k, -.62 - .11 * k), (.10 + .11 * k, -.78 - .10 * k)], w * .8, a * .7)
    d += st.apply(L[:, [1, 2]], M_h * ss(.12, .24, np.abs(L[:, 0]))) * f.SH_S
    log('strokes')
    st, nb = edges_csr(F, len(V))
    cn = convexity(V, N, st, nb, h)
    s, ck = stone(V, cn, np.clip(1 - .55 * M_h, 0, 1), .006, .0042, .0014, .012, .0075, 2.8, .60, .0055, .0085)
    d += s * (1 - .45 * M_h) * (1 - .45 * M_th)
    V2, N2, c = finish(V, F, N, d, ck, st, nb, (2, 9, 40) if h < .012 else (1, 4, 14))
    col, cav, edge = paint(V2, N2, c, ck, STONE_S, 3)
    # dark wet mouth
    g = m.names.index('smouth'); dm = np.abs(eval_group_points(V, m.P, g, .12)); mo = ss(.035, .008, dm) * (L[:, 1] > -.45)
    col = col * (1 - mo[:, None]) + mo[:, None] * np.array([.13, .022, .018]) * np.clip(1 - .6 * cav, .2, 1)[:, None]
    f.save(out, V2, F, N2, C=col.astype(np.float32), R=np.stack([mo, M_th, ck, cav, edge], 1).astype(np.float32)); log('saved', out)


def pants(h, lo=None, hi=None, out='hi_pants'):
    m = f.pants(); V, F, N = mesh_cached(m, h, lo, hi, 'pants'); log('mesh', len(V)); r = np.random.default_rng(5)
    d = np.zeros(len(V)); R = .5
    for sx in (-1, 1):
        H, K, A, B = f.leg_axis(sx)
        C = catmull([H, H * .5 + K * .5, K, K * .55 + B * .45, B, B + (A - K) * .2], 41); Nn, Bb, arc = tube_frames(C, (0, -1, .15)); tp = tube_param(V, C, Nn, Bb, arc)
        M = ss(-.06, .10, V[:, 0] * sx); st = Strokes(); fine = Strokes()
        def fold(p, w, a): st.add(p, w, a, n=22)
        kn = np.interp(1, [0, 1], [0, np.linalg.norm(K - H)])
        for side in (-1, 1):                                   # folds fan out from behind the knee and from the crotch
            for i in range(6):
                t0 = kn + (i - 2.2) * .085; c = side * np.pi * .86
                p = np.array([(t0 + .10 * (i - 2.5) * .5, c), (t0 + .03 * (i - 2.5) * 2.2, side * r.uniform(1.6, 2.0)), (kn + (i - 2.5) * .125 + r.normal(0, .02), side * r.uniform(.5, 1.0))])
                fold(p * [1, R], r.uniform(.036, .055), r.uniform(.034, .054))
            for i in range(5):
                p = np.array([(.10 + .06 * i, -sx * side * .2 + side * 1.0 - sx * 1.1), (.26 + .10 * i, side * .5 - sx * .9), (.40 + .13 * i, side * .9 - sx * .1)])
                fold(p * [1, R], r.uniform(.035, .06), r.uniform(.018, .034))
        for i in range(15):                                    # bunching above the hem
            t0 = arc[-1] - r.uniform(.22, .52); c = r.uniform(-np.pi, np.pi); hf = r.uniform(.45, 1.1); x = np.linspace(-1, 1, 5)
            for wr in (0, 2 * np.pi, -2 * np.pi):
                fold(np.column_stack([t0 + .05 * x ** 2 * r.choice([-1, 1]) + np.cumsum(r.normal(0, .010, 5)), (c + hf * x + wr) * R]), r.uniform(.026, .042), r.uniform(.018, .032))
        for i in range(12):                                    # drapery over the thigh and the shin
            t0 = r.uniform(.12, arc[-1] - .25); c = r.uniform(-1.7, 1.7); hf = r.uniform(.35, .85); sl = r.uniform(-.16, .16)
            fold(np.array([(t0 - sl, c - hf), (t0 + r.normal(0, .02), c), (t0 + sl, c + hf)]) * [1, R], r.uniform(.032, .055), r.uniform(.020, .038))
        for i in range(46):
            t0 = r.uniform(.1, arc[-1] - .1); c = r.uniform(-np.pi, np.pi); l = r.uniform(.06, .22); a = r.normal(0, .5)
            fine.add([(t0 - l * a * .4, c * R - l), (t0 + r.normal(0, .01), c * R), (t0 + l * a * .4, c * R + l)], .012, r.choice([-1, 1]) * .006)
        uv = np.column_stack([tp[:, 0], tp[:, 1] * R]); d += st.apply(uv, M, .30) + fine.apply(uv, M, .3)
    n1, n2, n3 = paint_noise(V, 5.0); d += .010 * n1 + .0022 * n2
    st, nb = edges_csr(F, len(V)); V2, N2, c = finish(V, F, N, d, None, st, nb, (2, 9, 40) if h < .012 else (1, 4, 14))
    col, cav, edge = paint(V2, N2, c, np.zeros(len(V)), np.array([.075, .058, .040]), 5, wear=.35, dirt=.9)
    col = col * np.array([1.0, .97, .92]); f.save(out, V2, F, N2, C=col.astype(np.float32), R=np.stack([cav * 0, cav * 0, cav * 0, cav, edge], 1).astype(np.float32)); log('saved', out)


def base(h, lo=None, hi=None, out='hi_base'):
    m = f.base(); V, F, N = mesh_cached(m, h, lo, hi, 'base'); log('mesh', len(V))
    st, nb = edges_csr(F, len(V)); cn = convexity(V, N, st, nb, h)
    s, ck = stone(V, cn, np.ones(len(V)), .022, .0105, .0026, .026, .013, 1.25, .46, .012, .022)
    V2, N2, c = finish(V, F, N, s, ck, st, nb, (2, 9, 40) if h < .012 else (1, 4, 14))
    col, cav, edge = paint(V2, N2, c, ck, np.array([.205, .165, .125]), 9, wear=.55)
    f.save(out, V2, F, N2, C=col.astype(np.float32), R=np.stack([ck * 0, ck * 0, ck, cav, edge], 1).astype(np.float32)); log('saved', out)


if __name__ == '__main__':
    a = sys.argv; h = float(a[2]); box = [float(x) for x in a[3:9]] if len(a) > 8 else None
    globals()[a[1]](h, box and box[:3], box and box[3:], a[9] if len(a) > 9 else 'hi_' + a[1])
