"""every movement of Rovan. in place, 30 fps. the scythe leads, the hands follow it, the body carries its weight"""
import numpy as np, sys, os
from skel import *
import grasp, cover
from fighter import *
from cloth import cloth
import rovan_model as G, rovan_rig as R
SK = R.skeleton(); PN = Person(SK); PN.trunk = R.trunk_profile(); PN.grasp = grasp.load('rovan'); IX = SK.ix; RP = lambda b: SK.P[IX[b]]
TOPZ, BUTTZ, RING = G.TOP, G.BUTT, G.BUTT - .0855                                                # places on the shaft: head, butt, ring of the chain
CHF = [(np.stack([r[:, 0], r[:, 2], np.cross(r[:, 0], r[:, 2])], 1)) for r, x in G.chain_frames()]; CB = [IX[b] for b in R.SCYTHE]; NB = len(CB)
# how the scythe lies on the right shoulder, in the rest space of the upper chest
CARRY_W, CARRY_B = nrm(v3(.10, .80, .44)), v3(.97, -.02, .23); CARRY_R = frame_(CARRY_W, CARRY_B); CARRY_C = v3(-.128, .022, 1.580); CARRY_X = CARRY_C + CARRY_W * .25; CARRY_H = -.585
LEGCAPS = [(s + 'UpperLeg', RP(s + 'UpperLeg') + v3(0, 0, .02), RP(s + 'LowerLeg'), .122, .090) for s, _ in SIDES] + [(s + 'LowerLeg', RP(s + 'LowerLeg'), RP(s + 'Foot') + v3(0, 0, .10), .088, .074) for s, _ in SIDES]
FOOTCAPS = [(s + 'Foot', RP(s + 'Foot') * (1, 0, 0) + v3(0, .055, .060), RP(s + 'Foot') * (1, 0, 0) + v3(0, -.110, .050), .058, .052, 1) for s, _ in SIDES]                   # only where he kneels: the hem must slide over the heels
def _trunk():
    """the clothed body as lying capsules, one every 5 cm: (bone, left end, right end, radius)"""
    H = [(.93, .160, -.105, .135), (.98, .165, -.112, .138), (1.04, .158, -.120, .133), (1.10, .152, -.118, .131), (1.16, .154, -.117, .131), (1.22, .172, -.124, .133), (1.28, .184, -.134, .142), (1.34, .186, -.142, .148), (1.40, .190, -.143, .150), (1.455, .205, -.060, .146), (1.505, .200, -.040, .122)]; o = []           # height, half width, front, back
    for z, w, f, b in H: r = (b - f) / 2; o.append(('Hips' if z < 1.045 else 'Spine' if z < 1.15 else 'Chest' if z < 1.27 else 'UpperChest', (r - w, (f + b) / 2, z), (w - r, (f + b) / 2, z), r, r, 1))
    return o


BACKCAPS = _trunk() + [('Head', (0, .030, 1.700), (0, .030, 1.780), .085, .108, 1), ('Neck', (0, .030, 1.55), (0, .025, 1.64), .085, .06, 1)] + [q for s, _ in SIDES for q in ((s + 'UpperArm', RP(s + 'UpperArm'), RP(s + 'LowerArm'), .078, .062, 1), (s + 'LowerArm', RP(s + 'LowerArm'), RP(s + 'Hand'), .062, .05, 1))]
WPTS = np.concatenate([G.BLADE + np.array([(0, 0, .06)] * len(G.BLADE)), G.BLADE, [(0, .275, .765), (0, 0, G.TOP + .06), (0, 0, G.BUTT - .11)]])    # points of the scythe that may meet the ground
span = lambda t, loop: t[-1] + 1 / FPS if loop else t[-1]


def weapon(S, c):
    """place of the scythe before the hands correct it: lying on the shoulder (carry = 1) or where the clip puts it. wx: place of the grip in the space of the upper chest (wc = 1) or in the world (wc = 0); wr: orientation in the world"""
    F = S.F; k = np.broadcast_to(np.asarray(c.get('carry', 0.), float), (F,)); u = IX['UpperChest']; U = S.D[:, u]; li = rot((1., 0, 0), -np.radians(np.broadcast_to(np.asarray(c.get('bounce', 0.), float), (F,)))); Ph = CARRY_X + CARRY_W * CARRY_H; Xc = S.X[:, u] + mv(U, Ph + mv(li, CARRY_X - Ph) - SK.P[u]); Rc = U @ li @ CARRY_R
    if c.get('wx') is None: return Xc, Rc
    X = np.broadcast_to(np.asarray(c['wx'], float), (F, 3)); Rw = np.broadcast_to(np.asarray(c['wr'], float), (F, 3, 3)); h = np.broadcast_to(np.asarray(c.get('wc', 0.), float), (F,)); X = X * (1 - h)[:, None] + (S.X[:, u] + mv(U, X - SK.P[u])) * h[:, None]
    if np.any(c.get('fist', 0)): X = X - Rw[..., 2] * (np.broadcast_to(np.asarray(c['right']['z'], float), (F,)) * np.broadcast_to(np.asarray(c['fist'], float), (F,)))[:, None]                                                # wx is the way of the right fist, not of the middle of the shaft
    if np.any(c.get('fit', 0)):
        g = lambda sd, d, e: np.broadcast_to(np.asarray(c.get(sd, {}).get(d, e), float), (F,)); h = lambda sd, e: g(sd, 'hold', 0.) if 'hold' in c.get(sd, {}) or c.get(sd, {}).get('tool') is not None else g(sd, 'grip', e); X1 = fit_weapon(PN, S, X, Rw, g('right', 'z', CARRY_H), g('left', 'z', 0.), h('right', 1.), h('left', 0.), np.broadcast_to(np.asarray(c.get('solid', 1.), float), (F,)) * (1 - smooth(0, .6, k)), pts=WPTS, floor=c.get('dig', .03)); f = np.broadcast_to(np.asarray(c['fit'], float), (F,))[:, None]; X = X * (1 - f) + X1 * f
    for f, o in PN.goal:                                                                           # where the neighbouring clip has it: the correction of the fit may differ, the place may not
        fr = np.arange(F); X = X + (o['tool'] - X[f % F]) * (1 - smooth(0, 15, abs(fr - f % F)))[:, None] * (1 - k[f % F])
    if k.max() == 0: return aloft(c, X.copy(), Rw.copy())
    k = smooth(0, 1, k); return aloft(c, X * (1 - k)[:, None] + Xc * k[:, None], between_rot(Rw, Rc, k))


def aloft(c, X, R):
    """c['fly'] = (place, orientation, share): the scythe on its own way, out of the hand"""
    if c.get('fly') is None: return X, R
    X2, R2, k = c['fly']; return X * (1 - k)[:, None] + X2 * k[:, None], between_rot(R, R2, k)


def links(S, c, X, Rw, loop):
    """the chain between the cuff and the butt of the scythe"""
    F = S.F; la = IX['LeftLowerArm']; A = S.X[:, la] + mv(S.D[:, la], G.CUFFRING - SK.P[la]); ck = c.get('chain_from'); A = A if ck is None else A + (S.X[:, IX['LeftHand']] + mv(S.D[:, IX['LeftHand']], v3(PN.fist[0] * PN.HL, 0, -PN.fist[1] * PN.HL)) + c.get('chain_lip', 0.) - A) * np.broadcast_to(np.asarray(ck, float), (F,))[:, None]; B = X + Rw[..., 2] * RING if c.get('chain_to') is None else c['chain_to']; caps = []
    for b, a0, b0, r0, r1 in (('Hips', (0, .012, .93), (0, .012, 1.05), .165, .155), ('Chest', (0, .012, 1.10), (0, .012, 1.40), .150, .165), ('LeftUpperLeg', RP('LeftUpperLeg') + v3(.015, 0, 0), RP('LeftLowerLeg') + v3(.01, 0, 0), .130, .110), ('RightUpperLeg', RP('RightUpperLeg'), RP('RightLowerLeg'), .115, .100), ('LeftLowerLeg', RP('LeftLowerLeg') + v3(.01, 0, 0), RP('LeftFoot'), .105, .075), ('RightLowerLeg', RP('RightLowerLeg'), RP('RightFoot'), .085, .065), ('Head', (0, -.012, 1.690), (0, .010, 1.790), .112, .118), ('Neck', (0, .015, 1.55), (0, .010, 1.64), .095, .085), ('UpperChest', (-.150, .018, 1.462), (.150, .018, 1.462), .088, .088), ('LeftUpperArm', RP('LeftUpperArm'), RP('LeftLowerArm'), .080, .070), ('RightUpperArm', RP('RightUpperArm'), RP('RightLowerArm'), .066, .050), ('RightLowerArm', RP('RightLowerArm'), RP('RightHand'), .048, .040)): b = IX[b]; caps.append((S.X[:, b] + mv(S.D[:, b], np.asarray(a0, float) - SK.P[b]), S.X[:, b] + mv(S.D[:, b], np.asarray(b0, float) - SK.P[b]), r0, r1))
    P, L = rope(A, B, c.get('chain', 1.25), NB, G.SEG, loop=loop, caps=caps, damp=c.get('chain_damp', .994), tri=getattr(S, 'coat', None), begin=c.get('chain0'), end=c.get('chain1'), rub=.4); m = (L / G.SEG).astype(int); S.raw_chain = P; P = calm_links(P, A, B, L, G.SEG, 1., loop); P = exact(cover.drape(S, 'rovan', P, A, L, G.SEG, loop=loop), A, L, G.SEG); side = mv(S.D[:, la], v3(0, 1., 0)); side = nrm(side); z0 = nrm(B - A); xa = side; prev = None
    for i in range(NB):
        j = NB - 1 - i; x1 = P[:, j]; up = np.where((j < m)[:, None], P[:, min(j + 1, NB)], A); d = x1 - up; l = np.linalg.norm(d, axis=1); vis = j <= m; dn = np.where((vis & (l > 1e-5))[:, None], d / (l[:, None] + 1e-12), nrm(P[np.arange(F), np.minimum(m, NB)] - A + 1e-9)); s = np.where(j < m, 1., np.where(j == m, np.clip(l / G.SEG, .001, 1), .001)); org = np.where(vis[:, None], up, A); xa = nrm(xa - dn * (xa * dn).sum(1)[:, None]); W = np.stack([xa, dn, np.cross(xa, dn)], -1); put(S, CB[i], org, W @ CHF[i].T); S.S[:, CB[i]] = s
    S.log_chain = P


def grips_of(S):
    """where the chain leaves the scythe (B) and the cuff or the fist (A), as seen from the scythe and from the forearm; the length of chain that is out"""
    la, sc = IX['LeftLowerArm'], IX['Scythe']; hid = S.S[:, CB[0]] < .01; k = (S.S[:, CB[::-1]] > .01).sum(1); A = S.X[np.arange(S.F), np.array(CB[::-1])[np.clip(k - 1, 0, NB - 1)]]; i = CB[-1]; B = S.X[:, i] + mv(S.D[:, i], SK.tail[i] - SK.P[i])
    return mv(T_(S.D[:, la]), A - S.X[:, la]), mv(T_(S.D[:, sc]), B - S.X[:, sc])


def relink(S, was, ends, floor=.018):
    """meet() carries every link over on its own; here the chain gets its length back: it hangs on the butt of the scythe and in the cuff, and no link is stretched or squeezed. then it goes over the coat once more, which has been laid upon the legs in the meantime. ends: is the first, is the last frame bent (they stay)"""
    F = S.F; u = np.arange(F); free = np.ones(F)
    for on, e in zip(ends, (0, F - 1)):
        if on: free = free * smooth(0, 3, abs(u - e))
    if not any(ends): return S
    fr = u; a_, b_ = was; la, sc = IX['LeftLowerArm'], IX['Scythe']; A = S.X[fr, la] + mv(S.D[fr, la], a_[fr]); B = S.X[fr, sc] + mv(S.D[fr, sc], b_[fr]); n = len(fr); ch = CB[::-1]; r = np.arange(n)      # ch[j] reaches from joint j + 1 to joint j; joint 0 is the ring at the butt
    L = np.clip(S.S[fr][:, ch], 0, 1); L = np.where(L > .0015, L, 0).sum(1) * G.SEG; L = np.clip(np.maximum(L, np.linalg.norm(A - B, axis=1) * 1.002), 0, NB * G.SEG * .9999); m = (L / G.SEG).astype(int); rest = L - m * G.SEG
    X = np.concatenate([B[:, None], S.X[fr][:, ch]], 1); up = np.arange(NB + 1)[None] > m[:, None]; X = np.where(up[:, :, None], A[:, None], X); X = exact(X, A, L, G.SEG, floor); X = cover.drape(S, 'rovan', X, A, L, G.SEG, on=free); dn0 = np.stack([mv(S.D[fr, i], SK.tail[i] - SK.P[i]) for i in ch], 1) / G.SEG; X = exact(X, A, L, G.SEG, floor); fr = u[free > 0]; X, A, m, r, dn0 = X[fr], A[fr], m[fr], r[fr], dn0[fr]
    for j, i in enumerate(ch):
        vis = j <= m; org = np.where((j < m)[:, None], X[:, min(j + 1, NB)], A); d = X[:, j] - org; l = np.linalg.norm(d, axis=1); q = nrm(dn0[:, j]); R = between(q, np.where((vis & (l > 1e-4))[:, None], d / (l[:, None] + 1e-12), q)); S.D[fr, i] = R @ S.D[fr, i]; S.X[fr, i] = org; S.S[fr, i] = np.where(j < m, 1., np.where(j == m, np.clip(l / G.SEG, .001, 1), .001))
    S.log_chain[fr] = X; return S


RAMP = 1.5


def tuck(S, ends, mend=False, lay=1., n=22, m=34):
    """near its bent ends the coat is laid upon the legs once more; the first and the last frame stay"""
    u = np.arange(S.F); on = np.zeros(S.F)
    for q, e in zip(ends, (0, S.F - 1)):
        if q: on = np.maximum(on, 1 - smooth(n, m, abs(u - e)))
    on = on * lay
    if ends[0]: on = on * smooth(0, RAMP, u)
    if ends[1]: on = on * smooth(0, RAMP, S.F - 1 - u)
    for i, p in enumerate(G.PANEL): cover.again(S, SK, [[R.COAT[i][j].format(k + 1) for k in range(p['K'])] for j in range(len(p['ch']))], 'rovan', on, mend=mend)
    return S


def skin_of(S, ch, ou, P):
    """the cloth as triangles whose normals point outwards (F, n, 3, 3)"""
    A = np.concatenate([np.stack([S.X[:, IX[q[0]]] for q in ch], 1)[:, :, None], P], 2); A0 = np.array([[SK.P[IX[q[0]]]] + [SK.tail[IX[b]] for b in q] for q in ch]); T = []
    for a in range(len(ch) - 1):
        for k in range(P.shape[2]):
            for u, v, w in (((a, k), (a + 1, k), (a, k + 1)), ((a + 1, k + 1), (a, k + 1), (a + 1, k))):
                if np.cross(A0[v] - A0[u], A0[w] - A0[u]) @ (ou[a] + ou[a + 1]) < 0: v, w = w, v
                T.append(np.stack([A[:, u[0], u[1]], A[:, v[0], v[1]], A[:, w[0], w[1]]], 1))
    return np.stack(T, 1)


BANGSTOP = [([f'Bangs_{i}_{s}' for i in (1, 2)], (((0, 1., 0), .028), ((m, 0, 0), .028))) for s, m in (('L', -1.), ('R', 1.))]               # loose locks swing away from the face, not into it


def air(S, c, loop):
    """wind against him, m/s, and the poses in which the clip begins and ends"""
    t, F = S.t, S.F; T = span(t, loop); n1 = max(1, round(T / 2.6)); q = lambda n, ph=0., a=1.: a * np.sin(2 * np.pi * n * t / T + ph); gust = np.stack([q(n1, .3, .35) + q(2 * n1, 1.1, .2), q(n1, 1.7, .35), 0 * t], 1) * np.broadcast_to(np.asarray(c.get('air', 1.), float), (F,))[:, None]; w = gust + (0 if c.get('wind') is None else np.broadcast_to(c['wind'], (F, 3))); en = (*c['ends'], min(18, F // 2), 8) if c.get('ends') else None; return w, en


def locks(S, c, loop):
    """long hair and the loose strands"""
    F = S.F; w, en = air(S, c, loop)
    cloth(S, [[f'HairTail_{i + 1}' for i in range(6)]], [v3(0, 1, 0)], k=(260., 60., 14., 5., 2., 1.), c=(12., 6., 2.4, 1.2, .8, .6), drag=(3.2, 3.6, 4., 4.4, 4.8, 5.), g=8., loop=loop, wind=w, caps=BACKCAPS, sheet=False, floor=.02, hang=0., push=.03, its=8, rate=600, soft=.6, fps=FPS, bend=(600., 420., 300., 220., 170., 140.), thick=(.045, .045, .046, .044, .027, .020), clear=(.06, .8), ends=en, **{'inner': .3, 'limit': (46., 26., 22., 20., 20., 20.), **c.get('mane', {})})
    for q in BANGSTOP: chain(S, q[0], (190., 110.), (13., 8.), 22, loop=loop, wind=w * 2.2, fps=FPS, stop=q[1])


def followers(S, c, loop):
    """coat and sash. c['wind']: speed of the air against him in m/s"""
    F = S.F; w, en = air(S, c, loop)
    S.coat = []
    for i, p in enumerate(G.PANEL):
        n = len(p['ch']); K = p['K']; ch = [[R.COAT[i][j].format(k + 1) for k in range(K)] for j in range(n)]; ou = [v3(np.sin(np.radians(a)), -np.cos(np.radians(a)), 0) for a in p['ch']]; S.coat += [skin_of(S, ch, ou, cloth(S, ch, ou, k=(40., 14., 6., 3.)[:K], c=(5., 2.4, 1.4, 1.)[:K], drag=(1.5, 1.8, 2.1, 2.4)[:K], loop=loop, wind=w, caps=LEGCAPS + (FOOTCAPS if c.get('kneel') else []), inner=(.015, .035, .06, .09)[:K], soft=.7, **{'hang': .55, 'push': .02, 'its': 8, 'limit': (100., 50., 34., 30.), 'floor': .02, **{k: v for k, v in c.get('coat', {}).items() if k != 'shallow'}, **c.get('drape', {})}, fps=FPS, bend=(60., 45., 35., 30.)[:K], fat=.014, align=1., clear=(.045, .9), ends=en, over=dict(who='rovan', mend=c.get('mend', False), on=c.get('lay', 1.), shallow=c.get('coat', {}).get('shallow', (.022, .045)))))]
    S.coat = np.concatenate(S.coat, 1)
    for j in (0, 1): cloth(S, [[f'Sash{"AB"[j]}_{k + 1}' for k in range(R.NS[j])]], [nrm(v3(-.75, -.65, 0))], k=(24., 6., 3.), c=(3.4, 2., 1.4), drag=(2., 2.6, 3.), loop=loop, wind=w, caps=[(a, b, d, e + .022, f + .02, 1) for a, b, d, e, f in LEGCAPS], sheet=False, floor=.02, inner=(.02, .04, .06), hang=.6, push=.012, soft=.6, fps=FPS, bend=(60., 40., 35.), limit=(80., 40., 36.))


HANDR = np.array([.055, .045, .026, .026, .018, .018, .018, .020])


def hand_pts(S, sd):
    """places on the forearm and the hand that must stay in front of the coat (see HANDR)"""
    h, e = S.X[:, IX[sd + 'Hand']], S.X[:, IX[sd + 'LowerArm']]; return np.stack([e + (h - e) * .72, e + (h - e) * .94] + [S.X[:, IX[sd + b]] for b in ('IndexProximal', 'LittleProximal', 'IndexDistal', 'MiddleDistal', 'LittleDistal', 'ThumbDistal')], 1)


def nudge(S, ends, held):
    """near the bent ends of a clip the free hand once more goes round the coat; the first and the last frame stay"""
    F = S.F; u = np.arange(F); on = np.zeros(F)
    for q, e in zip(ends, (0, F - 1)):
        if q: d = abs(u - e); on = np.maximum(on, (1 - smooth(9, 15, d)) * smooth(0, 2.5, d))
    o = cover.ward(S, 'rovan', hand_pts(S, 'Left'), HANDR, h=3) * (on * (1 - held))[:, None]
    if not o.any(): return S
    a, b, h = (IX['Left' + n] for n in ('UpperArm', 'LowerArm', 'Hand')); s0, e0, w0 = S.X[:, a].copy(), S.X[:, b].copy(), S.X[:, h].copy(); l1, l2 = np.linalg.norm(e0 - s0, axis=1), np.linalg.norm(w0 - e0, axis=1); v = w0 + o - s0; d = np.minimum(np.linalg.norm(v, axis=1), (l1 + l2) * .995); n = nrm(v); x = (l1 * l1 + d * d - l2 * l2) / (2 * d); q = e0 - s0; q = nrm(q - n * (q * n).sum(1)[:, None])
    e1 = s0 + n * x[:, None] + q * np.sqrt(np.maximum(l1 * l1 - x * x, 1e-9))[:, None]; w1 = s0 + n * d[:, None]; R1, R2 = between(nrm(e0 - s0), nrm(e1 - s0)), between(nrm(w0 - e0), nrm(w1 - e1)); R3 = np.tile(np.eye(3), (F, 1, 1)); grp = np.full(SK.n, -1)
    for i, p_ in enumerate(SK.par):                                                                 # what hangs on the upper arm, the forearm, the hand
        if i in CB: continue
        grp[i] = {a: 0, b: 1, h: 2}.get(i, grp[p_] if p_ >= 0 else -1)
    for i in np.where(grp >= 0)[0]:
        R, x0, x1 = ((R1, s0, s0), (R2, e0, e1), (R3, w0, w1))[grp[i]]; S.X[:, i] = x1 + mv(R, S.X[:, i] - x0); S.D[:, i] = R @ S.D[:, i]
    return S


def aside(S, c, q, X, Rw, loop):
    """hands (and the shaft in the fist, if c['aside'] is 2) pass in front of the coat, not behind it. returns the place of the scythe"""
    how = c.get('aside', 1); F = S.F; g = {sd: np.broadcast_to(np.asarray(q[sd].get('grip', 1.), float), (F,)) for sd in q}
    def again(sd): tool = q[sd].get('tool'); tool = tool(S, X, Rw) if callable(tool) else tool; PN.oblique = q[sd].get('oblique', 30.); PN.hand(S, sd, q[sd], (X, Rw) if tool is None else tool)
    if how == 2:
        z = np.asarray(q['Right'].get('z', CARRY_H)); at = X + Rw[..., 2] * np.broadcast_to(z, (F,))[:, None]; P = np.concatenate([hand_pts(S, 'Right')[:, 1:], at[:, None] + Rw[..., 2][:, None] * np.linspace(-.40, .50, 10)[None, :, None], np.where((g['Left'] > .95)[:, None, None], hand_pts(S, 'Left')[:, 2:], 99.)], 1); o = cover.ward(S, 'rovan', P, np.r_[HANDR[1:], np.full(10, .024), HANDR[2:]], loop=loop)
        if o.any():
            X = X + o * g['Right'][:, None]; put(S, 'Scythe', X, Rw)
            for sd in ('Right', 'Left'): again(sd)
    for _ in range(2 if how else 0):
        o = cover.ward(S, 'rovan', hand_pts(S, 'Left'), HANDR, loop=loop) * (1 - g['Left'])[:, None]
        if not o.any(): break
        q['Left']['shift'] = q['Left'].get('shift', 0.) + o; again('Left')
    return X


def solve(t, c, loop=False):
    S = Solve(SK, t); PN.log = {}; PN.loop = loop; PN.body(S, c); X, Rw = weapon(S, c); q = {'Right': dict(z=CARRY_H), 'Left': dict(grip=0.)}
    if np.any(c.get('slide', 0)) and np.any(c['left'].get('grip', 0)):
        c['left'] = dict(c['left'])
        for _ in range(2): c['left']['z'] = slide(PN, S, 'Left', X, Rw, c['left']['z'], c['right'].get('z', CARRY_H), c['left']['grip'], c['slide']); X, Rw = weapon(S, c)
    for sd in ('Right', 'Left'): q[sd].update(c.get(sd.lower(), {}))
    for sd in (('Right', 'Left') if c.get('master', 'Right') == 'Right' else ('Left', 'Right')):
        tool = q[sd].get('tool'); tool = tool(S, X, Rw) if callable(tool) else tool; PN.oblique = q[sd].get('oblique', 30.); sh = PN.hand(S, sd, q[sd], (X, Rw) if tool is None else tool)
        if sd == c.get('master', 'Right'): X = X + sh * np.broadcast_to(np.asarray(c.get('stick', 1. if tool is None else 0.), float), (S.F,))[:, None]
    put(S, 'Scythe', X, Rw)
    for sd, _ in SIDES: PN.leg(S, sd, c.get('feet', {}).get(sd, {}))
    followers(S, c, loop); X = aside(S, c, q, X, Rw, loop); locks(S, c, loop); links(S, c, X, Rw, loop); S.rest(); S.weapon = (X, Rw); return S


# ---------------------------------------------------------------- standing
ST_L, ST_R = v3(.135, -.165, 0), v3(-.165, .205, 0); YL, YR = 4., -46.                           # feet of the fighting stance
HIP0, HROT0, SP0, LOOK0 = v3(-.022, .020, -.050), v3(1., -24., 3.), v3(3., 8., -5.), v3(3., 0., 2.)
HANGL = v3(.298, -.050, .985); FDL, PLL = v3(.02, -.16, -1.), v3(-1., .10, 0.)
feet0 = lambda: dict(Left=dict(at=ST_L, yaw=YL), Right=dict(at=ST_R, yaw=YR))


REL, OPEN, FIST = (16., 21., 26., 31.), (4., 6., 9., 12.), (68., 72., 75., 77.)
Z0 = lambda x: x - x[0]


def idle():
    """relaxed: the scythe lies on the shoulder, the weight on the rear leg"""
    T = 4.; t = tm(T); z = 0 * t; o = lambda ph=0., n=1: Z0(sn(t, T, n, ph)); b = o(); c = Ctl(carry=1., feet=feet0(), chain=1.22)
    c['pos'] = HIP0 + np.stack([.012 * o(.8), .007 * o(2.1), -.007 * b], 1); c['hips'] = HROT0 + np.stack([.5 * b, 1.4 * o(.8), 1.0 * o(.8)], 1); c['spine'] = SP0 + np.stack([-1.4 * b, 1. * o(-.9), -.9 * o(.8)], 1); c['chest'] = np.stack([-1.5 * o(-.25), z, z], 1); c['look'] = LOOK0 + np.stack([1. * o(-.6), 2.6 * o(-1.7), .9 * o(-.9)], 1)
    br = 1.7 * o(-.2); c['right'] = dict(clav=np.stack([z, z, br * .8], 1), pole=v3(-.15, .1, -.2)); c['left'] = dict(at=HANGL + np.stack([.007 * o(-.9), .014 * o(-.9), .004 * b], 1), fd=FDL + np.stack([z, .06 * o(-.9), z], 1), pl=PLL, curl=np.stack([REL[j] + 3.5 * o(.4 - .5 * j) for j in range(4)], 1), clav=np.stack([z, z, -br], 1)); return t, c, True


# ---------------------------------------------------------------- going
WALK_T, WALK_V, WALK_D = 1.1, 1.15, .60; RUN_T, RUN_V, RUN_D = .70, 3.9, .30


def walk():
    T, v = WALK_T, WALK_V; t = tm(T); w = 2 * np.pi * t / T; z = 0 * t; c = Ctl(carry=1., chain=1.22, wind=v3(0, WALK_V, 0)); fl, _ = stride(t, T, v, WALK_D, 0, .080, 5., -18, 46, .048, .47, early=.18); fr, _ = stride(t, T, v, WALK_D, T / 2, -.080, -8., -18, 46, .048, .47, early=.18); c['feet'] = dict(Left=fl, Right=fr); m = w - .36
    c['pos'] = np.stack([.020 * np.sin(m), .012 * np.sin(2 * m + .6), -.043 - .016 * np.cos(2 * m)], 1); c['hips'] = np.stack([3.5 + 1.2 * np.sin(2 * m), -7.5 * np.cos(w - .15), -3.4 * np.sin(m)], 1); c['spine'] = np.stack([1.5 - 1.2 * np.sin(2 * m - .5), 12.5 * np.cos(w - .30) - 2, 3.6 * np.sin(m - .25)], 1); c['look'] = np.stack([3 + .8 * np.sin(2 * m - .8), 1.5 * np.cos(w - .5), 1.2 * np.sin(m)], 1)
    sw = np.cos(w - .10); dl = np.cos(w - .55); c['left'] = dict(at=HANGL + np.stack([.012 * dl - .004, .030 + .165 * sw, .010 + .040 * np.maximum(-sw, 0) + .016 * np.maximum(sw, 0)], 1), fd=np.stack([z, -.24 + .30 * dl, z - 1], 1), pl=PLL, curl=np.stack([18 + 5 * j - 4 * dl for j in range(4)], 1)); c['right'] = dict(clav=np.stack([z, z, 1.6 * np.sin(2 * m)], 1)); return t, c, True


def run():
    """leaning run, the scythe trails at the right side"""
    T, v = RUN_T, RUN_V; t = tm(T); w = 2 * np.pi * t / T; z = 0 * t; c = Ctl(chain=1.45, wind=v3(0, RUN_V, .4)); kw = dict(td=-10., off=58., lift=.17, ahead=.33, toe=12.); fl, _ = stride(t, T, v, RUN_D, 0, .055, 3., **kw); fr, _ = stride(t, T, v, RUN_D, T / 2, -.055, -3., **kw); c['feet'] = dict(Left=fl, Right=fr); m = w - RUN_D * np.pi
    c['pos'] = np.stack([.016 * np.cos(m), .010 * np.sin(2 * m), -.088 - .032 * np.cos(2 * m)], 1); c['hips'] = np.stack([13 + 2.5 * np.cos(2 * m), -10 * np.cos(w - .1), -3.5 * np.cos(m)], 1); c['spine'] = np.stack([5 - 2.5 * np.cos(2 * m - .5), 21 * np.cos(w - .3) - 5, 4.5 * np.cos(m - .2)], 1); c['look'] = np.stack([3 + 1.2 * np.cos(2 * m - .6), z, 1.5 * np.cos(m)], 1)
    sw = np.cos(w - .05); wd = np.stack([-.16 + .03 * sw, .93 + z, .30 + .05 * np.cos(2 * m - .7)], 1); c['wr'] = frame_(wd, np.stack([z - .62, z + .12, z - .75], 1)); c['wx'] = np.stack([-.335 + z, .02 - .09 * sw, .985 + .020 * np.cos(2 * m + 2.6)], 1); c['right'] = dict(z=.02, flip=1., pole=v3(-.4, .5, .3)); c['left'] = dict(at=np.stack([.238 - .070 * np.maximum(-sw, 0), -.14 + .225 * sw, 1.20 - .10 * sw], 1), fd=np.stack([-.25 + .1 * sw, -.80 - .1 * sw, .34 - .65 * sw], 1), pl=v3(-1, .05, .1), curl=np.stack([52 + 5 * j + z for j in range(4)], 1)); return t, c, True


# ---------------------------------------------------------------- five strikes, one flow
def tr(t, **K): return {k: keys(t, v) for k, v in K.items()}


C_END = (.78, 1.42, 2.10, 3.12, 5.0)                                                             # where the five clips are cut


def combo():
    """1 diagonal from the right shoulder to the left hip, 2 back across, 3 up from the ground, 4 a full turn with the scythe at arm's length, 5 down from above into the ground, then home to the shoulder.
    both fists stay near the end of the shaft, so the weight of the blade pulls the scythe outwards; wx is the way of the right fist in the space of the chest"""
    T = C_END[-1]; t = ts(T); c = Ctl(fit=1, slide=.8, fist=1); c['chain'] = keys(t, [(0, 1.22), (.10, 1.18), (.32, .58), (1.42, .58), (1.62, .86), (1.90, .86), (2.10, .58), (4.30, .58), (4.60, .80), (4.84, 1.12), (T, 1.22)])
    H, P, SP, LK = tuple(HROT0), tuple(HIP0), tuple(SP0), tuple(LOOK0)
    c.update(tr(t, pos=[(0, P), (.14, (-.045, .070, -.090)), (.27, (-.060, .100, -.130)), (.34, (-.02, .03, -.170)), (.42, (.035, -.090, -.215)), (.54, (.050, -.120, -.225)), (.78, (.040, -.090, -.200)),
                        (.92, (.050, -.050, -.190)), (1.04, (.0, -.030, -.195)), (1.16, (-.050, .015, -.190)), (1.42, (-.060, .045, -.200)),
                        (1.57, (-.070, .060, -.270)), (1.70, (-.01, -.060, -.150)), (1.81, (.025, -.095, -.075)), (1.92, (.025, -.095, -.080)), (2.10, (.015, -.070, -.100)),
                        (2.28, (-.040, .035, -.170)), (2.46, (.075, -.235, -.130)), (2.58, (.050, -.265, -.125)), (2.72, (.015, -.225, -.140)), (2.86, (.010, -.110, -.180)), (3.0, (.020, -.040, -.205)), (3.12, (.020, -.030, -.200)),
                        (3.28, (.0, .020, -.215)), (3.40, (.0, -.010, -.02)), (3.50, (.0, -.050, .090)), (3.565, (.0, -.070, .010)), (3.63, (.0, -.100, -.190)), (3.71, (-.005, -.125, -.315)), (4.04, (-.005, -.125, -.300)), (4.30, (-.015, -.050, -.210)), (4.62, (-.030, .015, -.075)), (T, P)],
                     hips=[(0, H), (.14, (0, -38, 4)), (.28, (-3, -48, 5)), (.39, (9, 4, -3)), (.50, (13, 26, -6)), (.62, (13, 29, -6)), (.78, (11, 27, -5)),
                           (.92, (6, 36, -4)), (1.04, (6, 12, 0)), (1.14, (6, -22, 4)), (1.24, (7, -34, 6)), (1.42, (9, -36, 6)),
                           (1.57, (14, -42, 4)), (1.70, (3, -12, -2)), (1.81, (-7, 12, -4)), (1.92, (-7, 14, -4)), (2.10, (-4, 4, -2)),
                           (2.28, (4, -48, 4)), (2.40, (8, 8, 0)), (2.52, (8, 128, 0)), (2.66, (7, 260, 0)), (2.80, (9, 368, -3)), (2.92, (11, 386, -6)), (3.12, (9, 386, -5)),
                           (3.28, (4, 366, 0)), (3.42, (-8, 352, 0)), (3.52, (-12, 350, 0)), (3.60, (8, 353, 0)), (3.68, (20, 354, 0)), (4.04, (19, 354, 0)), (4.30, (12, 346, 1)), (4.62, (4, 338, 2)), (T, H + v3(0, 360, 0))],
                     spine=[(0, SP), (.14, (0, -14, -4)), (.29, (-9, -24, -8)), (.40, (14, 3, 6)), (.50, (20, 22, 11)), (.62, (20, 28, 10)), (.78, (16, 27, 8)),
                            (.95, (10, 26, 5)), (1.05, (9, 6, 0)), (1.16, (8, -18, -7)), (1.26, (9, -23, -8)), (1.42, (10, -22, -8)),
                            (1.58, (24, -22, -11)), (1.72, (0, -6, 0)), (1.83, (-22, 13, 6)), (1.94, (-19, 14, 6)), (2.10, (-12, 8, 3)),
                            (2.30, (4, -26, -6)), (2.44, (10, -26, -4)), (2.66, (10, -12, 0)), (2.80, (10, 10, 5)), (2.92, (13, 25, 8)), (3.12, (11, 23, 7)),
                            (3.28, (2, 10, 2)), (3.42, (-24, 2, 0)), (3.53, (-30, 0, 0)), (3.60, (10, 0, 0)), (3.68, (34, 0, 0)), (4.04, (32, 0, 0)), (4.30, (16, 4, -1)), (4.62, (3, 8, -4)), (T, SP)],
                     look=[(0, LK), (.28, (4, 0, 0)), (.52, (8, 4, 0)), (.78, (4, 2, 0)), (1.42, (6, -4, 0)), (1.82, (-6, 2, 0)), (2.10, (0, 0, 0)), (2.90, (4, 0, 0)), (3.44, (8, 0, 0)), (3.68, (16, 0, 0)), (4.02, (14, 0, 0)), (4.5, (4, 0, 2)), (T, LK)],
                     gaze=[(0, 1), (2.36, 1), (2.46, .15), (2.68, .15), (2.82, 1), (T, 1)]))
    s1 = sweep([(.28, -182, 34), (.33, -164, 32), (.385, -84, 12), (.435, 14, -14), (.485, 72, -24), (.56, 99, -26), (.64, 104, -26), (.78, 106, -25)])
    s2 = sweep([(.93, 126, 4), (.98, 108, 4), (1.04, 22, 0), (1.10, -70, -2), (1.16, -112, -2), (1.25, -126, -3), (1.42, -130, -5)])
    s3 = sweep([(1.58, -166, -20), (1.63, -148, -27), (1.695, -62, -26), (1.755, 14, 8), (1.82, 64, 44), (1.90, 90, 56), (2.10, 94, 58)])
    s4 = sweep([(2.30, -180, 10), (2.38, -150, 8), (2.46, -42, 0), (2.56, 86, -5), (2.66, 206, -7), (2.76, 334, -7), (2.84, 424, -8), (2.94, 466, -10), (3.12, 470, -12)])
    s5 = swing(v3(1, 0, 0), (0, .93, .36), None, [(3.42, -8), (3.51, 0), (3.55, 34), (3.60, 116), (3.64, 150), (3.70, 148), (4.02, 147)]); R0 = pyr(H) @ pyr(np.array(SP)) @ CARRY_R
    R_ = [(0, R0), (.13, frame_((-.10, .80, .60), (-.60, -.55, .55)))] + s1 + [(.86, frame_(aim(117, -14), (.05, .10, .98)))] + s2 + [(1.50, frame_(aim(-146, -14), (-.10, .10, -.95)))] + s3 + [(2.20, frame_(aim(132, 72), (-.75, .55, .1)))] + s4 + [(3.26, frame_((.62, .52, .58), (.40, .30, -.87))), (3.35, frame_((.18, .80, .57), (.10, -.55, .83)))] + s5 + [(4.18, frame_((-.02, -.92, .39), (0, -.39, -.92))), (4.36, frame_((-.07, -.60, .80), (.0, -.80, -.60))), (4.54, frame_((-.12, .10, .98), (.10, -.99, .10))), (T, R0)]
    c['wr'] = qkeys(t, R_); c['carry'] = keys(t, [(0, 1), (.03, 1), (.19, 0), (4.62, 0), (4.90, 1), (T, 1)]); c['wc'] = 1.; ph = (-.165, -.27, 1.42)
    c['wx'] = keys(t, [(0, ph), (.14, (-.27, -.24, 1.46)), (.28, (-.33, -.20, 1.50)), (.33, (-.32, -.32, 1.47)), (.385, (-.18, -.49, 1.36)), (.435, (.0, -.53, 1.22)), (.50, (.14, -.46, 1.10)), (.62, (.18, -.40, 1.06)), (.78, (.16, -.38, 1.08)),
                       (.93, (.14, -.40, 1.18)), (.98, (.12, -.46, 1.20)), (1.04, (-.04, -.53, 1.22)), (1.10, (-.26, -.50, 1.22)), (1.17, (-.38, -.43, 1.18)), (1.26, (-.40, -.40, 1.16)), (1.42, (-.38, -.38, 1.14)),
                       (1.58, (-.40, -.26, 1.12)), (1.64, (-.40, -.36, 1.10)), (1.70, (-.24, -.50, 1.18)), (1.76, (-.06, -.52, 1.36)), (1.82, (.06, -.44, 1.56)), (1.90, (.08, -.37, 1.64)), (2.10, (.04, -.36, 1.58)),
                       (2.30, (-.36, -.26, 1.36)), (2.38, (-.38, -.36, 1.30)), (2.46, (-.32, -.45, 1.24)), (2.66, (-.24, -.49, 1.20)), (2.78, (-.02, -.53, 1.18)), (2.90, (.14, -.45, 1.12)), (3.12, (.15, -.40, 1.12)),
                       (3.28, (.0, -.36, 1.58)), (3.40, (-.09, -.24, 1.86)), (3.51, (-.10, -.18, 1.92)), (3.57, (-.10, -.44, 1.76)), (3.64, (-.09, -.51, 1.32)), (4.02, (-.09, -.51, 1.30)), (4.18, (-.12, -.50, 1.32)), (4.36, (-.20, -.45, 1.34)), (4.54, (-.22, -.36, 1.32)), (4.72, (-.18, -.29, 1.40)), (T, ph)])
    c['dig'] = keys(t, [(0, .03), (3.58, .03), (3.64, -.13), (4.04, -.13), (4.20, .03), (T, .03)])
    c['right'] = dict(z=keys(t, [(0, CARRY_H), (.06, CARRY_H), (.26, -.40), (.36, -.50), (.46, -.56), (.78, -.50), (.95, -.46), (1.06, -.56), (1.42, -.50), (1.58, -.42), (1.72, -.56), (2.10, -.50), (2.32, -.44), (2.52, -.56), (3.12, -.52), (3.42, -.40), (3.52, -.44), (3.64, -.57), (4.02, -.57), (T, CARRY_H)]), grip=1., pole=keys(t, [(0, (-.15, .1, -.2)), (.28, (-.3, .3, .25)), (.45, (0, 0, 0)), (T, (-.15, .1, -.2))]))
    gl = keys(t, [(0, 0), (.06, 0), (.20, 1), (1.38, 1), (1.50, 0), (1.88, 0), (2.06, 1), (4.34, 1), (4.52, 0), (T, 0)]); c['left'] = dict(z=keys(t, [(0, -.80), (.28, -.74), (.46, -.78), (.78, -.74), (1.06, -.79), (1.42, -.76), (1.58, -.74), (1.90, -.77), (2.10, -.74), (2.52, -.79), (3.12, -.76), (3.42, -.70), (3.64, -.80), (T, -.80)]), grip=gl, at=keys(t, [(0, HANGL), (.4, HANGL), (1.40, (-.06, -.44, 1.18)), (1.50, (.10, -.47, 1.16)), (1.61, (.27, -.45, 1.17)), (1.71, (.49, -.27, 1.24)), (1.80, (.60, -.04, 1.30)), (1.87, (.55, -.13, 1.30)), (1.97, (.30, -.38, 1.28)), (2.07, (.12, -.42, 1.33)), (3.0, (.24, -.34, 1.20)), (4.34, (.24, -.34, 1.20)), (4.75, (.31, -.10, 1.02)), (T, HANGL)]), fd=keys(t, [(0, FDL), (.4, FDL), (1.40, (-.6, -.75, -.15)), (1.50, (-.45, -.85, -.05)), (1.61, (.05, -.98, .10)), (1.71, (.70, -.68, .15)), (1.80, (.98, .05, .12)), (1.87, (.92, -.35, .12)), (1.97, (.05, -.98, .15)), (2.07, (-.5, -.8, .2)), (3.0, (-.2, -.7, -.5)), (4.34, (-.2, -.7, -.5)), (T, FDL)]), pl=keys(t, [(0, PLL), (.4, PLL), (1.40, (-.75, .1, .65)), (1.48, (-.97, .1, .1)), (1.58, (-.65, 0, -.75)), (1.68, (-.1, -.1, -1.)), (1.78, (.0, -.35, -.93)), (1.87, (-.35, -.20, -.90)), (1.95, (-.86, -.1, -.45)), (2.04, (-.95, -.05, .30)), (3.0, PLL), (T, PLL)]), curl=np.stack([keys(t, [(0, 16. + 5 * j), (1.40, 40. + 4 * j), (1.52, 20. + 5 * j), (1.70, 5. + 3 * j), (1.86, 6. + 3 * j), (2.0, 34. + 5 * j), (3.0, 16. + 5 * j), (T, 16. + 5 * j)]) for j in range(4)], 1))
    ft = Feet(PN, t, dict(Left=(ST_L, YL), Right=(ST_R, YR))); L0, R_0 = ft.ball('Left'), ft.ball('Right')
    ft.step('Right', .03, .20, ankle=(-.195, .330, 0), yaw=-54, lift=.05, land=14, off=20); ft.step('Left', .25, .39, ankle=(.155, -.400, 0), yaw=12, lift=.07); ft.pivot('Right', .29, .44, -22, 22); ft.heel('Right', (.44, 26), (.56, 34), (.78, 28), (.96, 0))
    ft.pivot('Right', .98, 1.16, -58, 6); ft.pivot('Left', .98, 1.16, -16, 9)
    ft.pivot('Right', 1.60, 1.74, -16, 24); ft.heel('Right', (1.74, 34), (1.84, 46), (1.96, 44), (2.08, 30)); ft.heel('Left', (1.70, 0), (1.82, 34), (1.96, 30), (2.10, 0)); ft.step('Right', 2.11, 2.26, ankle=(-.190, .270, 0), yaw=-56, lift=.04, land=10, off=30)
    ft.pivot('Left', 2.38, 2.55, 128, 14); ft.step('Right', 2.36, 2.56, ankle=(-.01, -.330, 0), yaw=170, lift=.11, land=12); ft.pivot('Right', 2.58, 2.78, 314, 14); ft.step('Left', 2.60, 2.80, ankle=(.150, -.390, 0), yaw=370, lift=.11, land=8); ft.step('Right', 2.82, 2.99, ankle=(-.190, .330, 0), yaw=318, lift=.06, land=14); ft.heel('Right', (2.99, 14), (3.12, 10), (3.22, 0))
    ft.step('Left', 3.12, 3.26, ankle=(.130, -.230, 0), yaw=362, lift=.05); ft.heel('Right', (3.24, 0), (3.36, 34)); ft.step('Left', 3.41, 3.63, ankle=(.150, -.430, 0), yaw=364, lift=.20, land=-8, off=46); ft.step('Right', 3.39, 3.61, ankle=(-.175, .360, 0), yaw=326, lift=.20, land=26, off=50)
    ft.heel('Right', (3.63, 28), (3.72, 40), (4.04, 38), (4.24, 10), (4.32, 0)); ft.step('Left', 4.34, 4.54, ankle=ST_L, yaw=360 + YL, lift=.05); ft.step('Right', 4.52, 4.70, ankle=ST_R, yaw=360 + YR, lift=.05, land=8)
    c['lay'] = 1 - smooth(3.12, 3.30, t) + smooth(3.85, 4.10, t); c['feet'] = ft.out(); c.ft = ft; return t, c, False


# ---------------------------------------------------------------- short clips built from the idle pose
DEF = dict(pos=HIP0, hips=HROT0, spine=SP0, look=LOOK0, chest=v3(0, 0, 0)); RI0 = pyr(HROT0) @ pyr(SP0) @ CARRY_R; XI0 = CARRY_X + v3(0, -.10, -.02)


def base(t, **K):
    """idle pose with changes: lists are keys, None in a key means the idle value"""
    c = Ctl(fit=1, chain=1.25, carry=1., wc=1., feet=feet0(), right=dict(pole=v3(-.15, .1, -.2)), left=lh(t, []), **{k: np.tile(v, (len(t), 1)) for k, v in DEF.items()})
    for k, v in K.items(): c[k] = keys(t, [(a, DEF[k] if x is None else x) for a, x in v]) if isinstance(v, list) else v
    return c


def lh(t, K, **kw):
    """left (or right) hand in the air: (time, wrist, fingers, palm, curl); None = as in idle"""
    K = K or [(0, None, None, None, None)]; f = lambda i, d: keys(t, [(k[0], d if len(k) <= i or k[i] is None else k[i]) for k in K]); return dict(at=f(1, HANGL), fd=f(2, FDL), pl=f(3, PLL), curl=f(4, REL), grip=0., **kw)


def wp(t, c, K, carry):
    """way of the scythe: (time, grip in the space of the chest, matrix); None = on the shoulder"""
    q = [(k[0], XI0 if k[1] is None else k[1]) for k in K if k[1] is not False]; c['wx'] = keys(t, q) if q else None; c['wr'] = qkeys(t, [(k[0], RI0 if k[2] is None else k[2]) for k in K if len(k) > 2 and k[2] is not False]); c['carry'] = keys(t, carry); return c


rh = lambda t, zk, pk=((0, (-.15, .1, -.2)),), **kw: dict(z=keys(t, zk), pole=keys(t, list(pk)), **kw)
TRAIL_R = frame_((-.30, .86, .40), (-.35, -.25, -.90)); TRAIL_X = (-.38, .04, 1.12)                 # held low at the right side, blade behind him


def jump_start():
    """crouch, push off (the feet leave the ground at 0.22 s), knees come up"""
    T = .46; t = ts(T); c = base(t, chain=keys(t, [(0, 1.22), (.12, 1.22), (.32, .92), (T, .92)]), pos=[(0, None), (.14, (-.01, -.02, -.29)), (.22, (.0, -.05, .035)), (.30, (.0, -.045, .03)), (T, (0, -.02, .0))], hips=[(0, None), (.14, (20, -24, 2)), (.22, (6, -18, 0)), (.32, (2, -14, 0)), (T, (7, -14, 0))], spine=[(0, None), (.15, (22, 6, -4)), (.23, (-10, 2, 0)), (.33, (-4, 4, 0)), (T, (7, 6, 0))], look=[(0, None), (.14, (4, 0, 0)), (.24, (-12, 0, 0)), (T, (2, 0, 0))], wind=np.stack([0 * t, 0 * t, -4.2 * smooth(.2, .3, t)], 1))
    wp(t, c, [(0, None, None), (.12, None, None), (.30, (-.36, -.05, 1.24), frame_((-.36, .74, .56), (-.35, -.35, -.75))), (T, TRAIL_X, TRAIL_R)], [(0, 1), (.10, 1), (.24, 0), (T, 0)]); c['right'] = rh(t, [(0, CARRY_H), (.11, CARRY_H), (.32, .0), (T, .02)])
    c['left'] = lh(t, [(0,), (.14, (.36, .16, 1.02), (.1, .35, -.9), None, FIST), (.25, (.40, -.34, 1.36), (.25, -.85, .35), (-.5, .1, -.85), REL), (T, (.55, -.22, 1.24), (.75, -.55, -.10), (0, -.1, -1), OPEN)])
    ft = Feet(PN, t, dict(Left=(ST_L, YL), Right=(ST_R, YR))); a, b = ft.ball('Left'), ft.ball('Right'); ft.heel('Left', (.12, 0), (.22, 48)); ft.heel('Right', (.10, 0), (.22, 50)); ft.fly('Left', (.22, a[0], a[1], 0, 48), (.34, .13, -.22, .17, 34), (T, .13, -.27, .27, 16)); ft.fly('Right', (.22, b[0], b[1], 0, 50, YR), (.34, -.19, .14, .15, 62, -30), (T, -.15, .10, .20, 52, -18)); c['feet'] = ft.out(); c.ft = ft; return t, c, False


def jump_air():
    """in the air: knees drawn up, coat and hair stream upwards, the scythe drags behind"""
    T = 1.; t = tm(T); o = lambda ph=0., n=1: Z0(sn(t, T, n, ph)); z = 0 * t; c = base(t, chain=.92, wind=np.stack([.8 * sn(t, T, 2), .5 + z, 6.2 + .8 * sn(t, T, 3, 1.)], 1)); c['pos'] = v3(0, -.02, .0) + np.stack([.006 * o(1), z, .010 * o()], 1); c['hips'] = v3(7, -14, 0) + np.stack([1.6 * o(.5), 1.5 * o(1.2), 1.4 * o()], 1); c['spine'] = v3(7, 6, 0) + np.stack([1.6 * o(1.4), -1.5 * o(.6), -1.6 * o(.4)], 1); c['look'] = v3(2, 0, 0) + np.stack([2.2 * o(.3), z, z], 1)
    c['wx'] = v3(*TRAIL_X) + np.stack([.008 * o(), z, .014 * o(.8)], 1); c['wr'] = rot((1., 0, 0), np.radians(2.6 * o(.3))) @ TRAIL_R; c['carry'] = 0.; c['right'] = dict(z=.02, pole=v3(-.15, .1, -.2)); c['left'] = dict(at=v3(.55, -.22, 1.24) + np.stack([.014 * o(.4), .02 * o(1.6), .030 * o(.2)], 1), fd=v3(.75, -.55, -.10) + np.stack([z, z, .10 * o(-.4)], 1), pl=v3(0, -.1, -1), curl=np.stack([OPEN[j] + 4 * o(-.5 * j, 2) for j in range(4)], 1), grip=0.)
    q = dict(Left=((.13, -.27, .27), 16., YL), Right=((-.15, .10, .20), 52., -18.)); c['feet'] = {}
    for sd, (p, a, y) in q.items(): m = 1 if sd == 'Left' else -1; c['feet'][sd] = dict(at=v3(*p) - mv(rz(y), PN.P(sd + 'Toes') * (1, 1, 0) - PN.foot0[sd]) + np.stack([z, .018 * o(.9 * m), .014 * o(.4 + m)], 1), yaw=y, pitch=a + 3 * o(m))
    return t, c, True


def land():
    """touches the ground at frame 0, sinks deep, stands up and lays the scythe back on the shoulder"""
    T = .72; t = ts(T); c = base(t, chain=keys(t, [(0, .92), (.05, .92), (.40, 1.22), (T, 1.22)]), pos=[(0, (0, -.03, -.03)), (.045, (0, -.04, -.12)), (.13, (.0, -.05, -.345)), (.22, (.0, -.05, -.335)), (.48, (-.02, .0, -.10)), (.62, (-.022, .018, -.045)), (T, None)], hips=[(0, (5, -16, 0)), (.13, (21, -22, 1)), (.24, (20, -24, 2)), (.5, (4, -25, 3)), (T, None)], spine=[(0, (4, 6, 0)), (.05, (2, 6, 0)), (.15, (27, 6, -2)), (.24, (25, 8, -3)), (.5, (2, 9, -5)), (T, None)], look=[(0, (10, 0, 0)), (.14, (14, 0, 0)), (.26, (4, 0, 0)), (T, None)], wind=np.stack([0 * t, 0 * t, 6.0 * smooth(.08, 0, t)], 1))
    wp(t, c, [(0, TRAIL_X, TRAIL_R), (.03, TRAIL_X, TRAIL_R), (.15, (-.40, -.02, 1.12), frame_((-.34, .86, .38), (-.88, -.30, -.20))), (.26, (-.38, -.08, 1.15), frame_((-.36, .82, .45), (-.84, -.26, -.30))), (.40, (-.30, -.18, 1.32), frame_((-.26, .76, .60), (-.20, -.62, .66))), (.52, (-.24, -.22, 1.42), frame_((-.12, .74, .66), (.62, -.50, .52))), (.66, None, None), (T, None, None)], [(0, 0), (.42, 0), (.66, 1), (T, 1)]); c['right'] = rh(t, [(0, .02), (.24, .0), (.56, CARRY_H), (T, CARRY_H)]); c['dig'] = .04
    c['left'] = lh(t, [(0, (.52, -.20, 1.34), (.7, -.5, .2), (0, -.1, -1), OPEN), (.06, (.50, -.24, 1.40), (.65, -.55, .35), (0, -.1, -1), OPEN), (.17, (.30, -.44, 1.00), (.15, -.70, -.68), (-.1, .55, -.8), OPEN), (.27, (.30, -.40, 1.00), (.12, -.62, -.75), (-.3, .4, -.8), REL), (.60, (.30, -.08, .99)), (T,)])
    ft = Feet(PN, t, dict(Left=((.150, -.215, 0), YL), Right=((-.180, .235, 0), -40))); ft.heel('Left', (0, 24), (.05, 0)); ft.heel('Right', (0, 34), (.06, 8), (.13, 12), (.26, 10), (.36, 0)); ft.step('Left', .38, .52, ankle=ST_L, yaw=YL, lift=.03, off=14, land=-3); ft.step('Right', .50, .64, ankle=ST_R, yaw=YR, lift=.03, off=16, land=3); c['feet'] = ft.out(); c.ft = ft; c['lay'] = 0.; return t, c, False


# ---------------------------------------------------------------- dashes: the way of the body is given back as a table, the feet push off and land without sliding
DASH = {}


def dash(name, T, dist, dr, prof, body, lead, plant):
    """prof: (time, share of the way); body: overrides for base; lead: foot that leaves first; plant: (foot: leaves at, lands at, ball in the end)"""
    t = ts(T); dr = np.asarray(dr, float); W = lambda x: np.atleast_1d(keys(np.atleast_1d(np.asarray(x, float)), prof))[..., None] * dr * dist; way = keys(t, prof) * dist; v = np.gradient(way, t); DASH[name] = (T, dist, tuple(dr), [(round(a, 3), round(b * dist, 3)) for a, b in prof]); c = base(t, wind=-(v[:, None] * dr) * .8, **body(t)); ft = Feet(PN, t, dict(Left=(ST_L, YL), Right=(ST_R, YR)))
    for sd, (t0, t1, mids, off, land, end) in plant.items():
        b0 = ft.ball(sd).copy(); m = lambda x: W(x)[0]; ft.tr[sd]['b'] = []; ft.ground(sd, 0, t0, b0, m); b1 = b0 + v3(*end) + dr * dist; ft.ground(sd, t1, T, b1, m); y0 = YL if sd == 'Left' else YR; ft.heel(sd, (max(t0 - .08, 0), 0), (t0, off)); up = b0 - m(t0 + .018) * .55 - m(t0) * .45; dn = b1 - m(t1 - .02) - dr * .02
        ft.fly(sd, (t0 + .018, up[0], up[1], .030, off * 1.05), *[(k[0], *(np.asarray(k[1:3], float)), k[3], k[4]) for k in mids], (t1 - .02, dn[0], dn[1], .024, land)); ft.heel(sd, (t1, land), (t1 + .06, 0))
    c['feet'] = ft.out(); c.ft = ft; c.way = way[:, None] * dr; return t, c, False


def dash_forward():
    def body(t): return dict(pos=[(0, None), (.07, (-.01, -.05, -.20)), (.17, (.0, -.06, -.150)), (.27, (.0, -.05, -.14)), (.36, (.0, .03, -.225)), (.46, (-.01, .03, -.15)), (.62, None)], hips=[(0, None), (.07, (20, -26, 2)), (.17, (30, -20, 0)), (.27, (24, -16, 0)), (.37, (4, -24, 2)), (.48, (2, -26, 3)), (.62, None)], spine=[(0, None), (.07, (18, 8, -3)), (.18, (14, 12, 0)), (.28, (14, 12, 0)), (.39, (14, 4, -2)), (.50, (4, 7, -4)), (.62, None)], look=[(0, None), (.1, (6, 0, 0)), (.3, (4, 0, 0)), (.62, None)])
    t, c, l = dash('Dash_Forward', .62, 2.6, (0, -1, 0), [(0, 0), (.05, .02), (.10, .13), (.18, .44), (.27, .78), (.35, .94), (.43, 1.), (.62, 1.)], body, 'Left', dict(Left=(.05, .30, [(.12, .13, -.40, .10, 22), (.21, .13, -.50, .13, -4)], 24, -14, (0, 0, 0)), Right=(1 / 12, .40, [(.16, -.17, .50, .15, 78), (.28, -.18, .34, .13, 44)], 54, 10, (0, 0, 0))))
    wp(t, c, [(0, None, None), (.01, None, None), (.20, (-.35, .03, 1.12), frame_((-.29, .89, .33), (-.63, -.10, -.74))), (.28, (-.36, .06, 1.06), frame_((-.26, .95, .16), (-.66, -.10, -.70))), (.38, (-.34, -.12, 1.10), frame_((-.36, .88, .28), (-.60, -.15, -.75))), (.59, None, None), (.62, None, None)], [(0, 1), (.02, 1), (.17, 0), (.41, 0), (.59, 1), (.62, 1)]); c['right'] = rh(t, [(0, CARRY_H), (.03, CARRY_H), (.20, .02), (.40, .0), (.57, CARRY_H), (.62, CARRY_H)])
    c['left'] = lh(t, [(0,), (.08, (.34, -.30, 1.14), (.0, -.85, -.2), None, FIST), (.18, (.40, .22, 1.10), (.15, .75, -.55), (-.7, -.2, -.5), REL), (.29, (.42, .20, 1.14), (.2, .7, -.5), (-.7, -.2, -.5), REL), (.38, (.40, -.36, 1.18), (.2, -.85, -.1), (-.6, 0, -.7), OPEN), (.62,)]); c['dig'] = .04; c['lay'] = 0.; return t, c, l


def dash_back():
    def body(t): return dict(pos=[(0, None), (.07, (-.01, -.03, -.20)), (.16, (.0, .0, -.10)), (.26, (.0, .02, -.10)), (.35, (.0, -.02, -.235)), (.46, (-.02, .0, -.13)), (.62, None)], hips=[(0, None), (.08, (6, -26, 2)), (.17, (16, -24, 0)), (.27, (14, -24, 0)), (.36, (16, -24, 2)), (.62, None)], spine=[(0, None), (.08, (14, 8, -3)), (.18, (12, 8, 0)), (.28, (12, 6, 0)), (.37, (18, 6, -2)), (.62, None)], look=[(0, None), (.2, (4, 0, 0)), (.62, None)], bounce=keys(t, [(0, 0), (.08, -2), (.18, 9), (.28, 10), (.36, -3), (.46, 2), (.62, 0)]))
    t, c, l = dash('Dash_Back', .62, 2.2, (0, 1, 0), [(0, 0), (.05, .02), (.10, .12), (.18, .43), (.27, .78), (.35, .94), (.43, 1.), (.62, 1.)], body, 'Right', dict(Right=(.05, .30, [(.12, -.22, .32, .10, 40), (.21, -.22, .38, .11, 30)], 26, 26, (0, 0, 0)), Left=(.10, .40, [(.17, .17, -.54, .11, 6), (.28, .17, -.44, .11, 4)], 30, 14, (0, 0, 0))))
    c['left'] = lh(t, [(0,), (.08, (.33, -.10, .98), None, None, REL), (.18, (.46, -.42, 1.22), (.35, -.85, .10), (-.3, -.3, -.8), OPEN), (.28, (.46, -.40, 1.24), (.35, -.80, .20), (-.3, -.3, -.8), OPEN), (.38, (.36, -.30, 1.00), (.1, -.5, -.8), None, REL), (.62,)]); return t, c, l


def dash_side(m):
    n = 'Dash_Left' if m > 0 else 'Dash_Right'

    def body(t): return dict(pos=[(0, None), (.07, (-.05 * m - .01, .0, -.20)), (.16, (.0, .0, -.12)), (.26, (.02 * m, .0, -.12)), (.35, (-.08 * m, .0, -.235)), (.46, (-.04 * m - .01, .01, -.13)), (.62, None)], hips=[(0, None), (.08, (6, -24, 9 * m)), (.17, (9, -24 + 8 * m, 17 * m)), (.27, (9, -24 + 8 * m, 12 * m)), (.36, (9, -24, -12 * m)), (.48, (4, -24, -4 * m)), (.62, None)], spine=[(0, None), (.08, (12, 8, 4 * m)), (.18, (10, 8, -5 * m)), (.28, (10, 8, -4 * m)), (.37, (14, 8, 8 * m)), (.62, None)], look=[(0, None), (.2, (4, 6 * m, 0)), (.62, None)], bounce=keys(t, [(0, 0), (.08, -2), (.18, 7), (.28, 8), (.36, -3), (.46, 2), (.62, 0)]))
    lead = dict(Left=(.05, .30, [(.12, .36, -.27, .10, 14), (.21, .40, -.28, .11, 2)], 26, -4, (0, 0, 0)), Right=(1 / 12, .40, [(.16, -.60, .13, .12, 36), (.28, -.46, .13, .11, 24)], 46, 12, (0, 0, 0))) if m > 0 else dict(Right=(.05, .30, [(.12, -.48, .10, .10, 24), (.21, -.52, .10, .11, 8)], 28, 6, (0, 0, 0)), Left=(1 / 12, .40, [(.16, .55, -.24, .12, 32), (.28, .38, -.26, .11, 20)], 44, 8, (0, 0, 0)))
    t, c, l = dash(n, .62, 2.2, (m, 0, 0), [(0, 0), (.05, .02), (.10, .12), (.18, .43), (.27, .78), (.35, .94), (.43, 1.), (.62, 1.)], body, None, lead)
    c['left'] = lh(t, [(0,), (.08, (.36, -.16, 1.04), None, None, REL), (.18, (.62, -.18, 1.24) if m < 0 else (.44, -.30, 1.06), (.8, -.45, .1) if m < 0 else (.5, -.6, -.6), (-.1, -.2, -1), OPEN), (.28, (.60, -.18, 1.26) if m < 0 else (.44, -.30, 1.08), (.8, -.45, .2) if m < 0 else (.5, -.6, -.6), (-.1, -.2, -1), OPEN), (.38, (.44, -.28, 1.10), (.6, -.6, -.4), (-.4, 0, -.9), REL), (.62,)]); return t, c, l


# ---------------------------------------------------------------- guard, hits
BL = dict(pos=(-.015, .045, -.165), hips=(5, -30, 3), spine=(13, 14, -4), look=(7, 0, 0)); BLX = (-.17, -.49, 1.46); BLR = frame_((-.78, .16, .60), (.42, -.86, .28)); BLZ = (.0, -.50); BLA = dict(Left=(v3(.165, -.265, 0), 6.), Right=(v3(-.195, .265, 0), -50.))


def guard_feet(t, back=None):
    ft = Feet(PN, t, dict(Left=(ST_L, YL), Right=(ST_R, YR)) if back is None else BLA); return ft


def block_start():
    T = .25; t = ts(T); c = base(t, **{k: [(0, None), (.13, tuple(np.asarray(BL[k]) + v3(*o))), (T, BL[k])] for k, o in (('pos', (0, .012, -.02)), ('hips', (2, 0, 0)), ('spine', (4, 3, 0)), ('look', (0, 0, 0)))}); wp(t, c, [(0, None, None), (.02, None, None), (.10, (-.24, -.26, 1.48), frame_((-.36, .40, .84), (.30, -.80, .52))), (.18, tuple(np.asarray(BLX) + v3(0, -.03, .02)), BLR), (T, BLX, BLR)], [(0, 1), (.02, 1), (.12, 0), (T, 0)]); c['right'] = rh(t, [(0, CARRY_H), (.02, CARRY_H), (.17, BLZ[0]), (T, BLZ[0])]); c['left'] = dict(lh(t, [(0,), (.10, (.22, -.36, 1.10), (-.3, -.75, .1), (-.6, .3, -.3), OPEN), (T, (.18, -.36, 1.06), (-.3, -.75, .1), (-.6, .3, -.3), FIST)]), grip=keys(t, [(0, 0), (.05, 0), (.15, 1), (T, 1)]), z=BLZ[1])
    ft = guard_feet(t); ft.step('Left', .04, .15, ankle=BLA['Left'][0], yaw=6, lift=.03, off=12, land=-3); ft.step('Right', .09, .21, ankle=BLA['Right'][0], yaw=-50, lift=.03, off=14, land=4); c['feet'] = ft.out(); c.ft = ft; return t, c, False


def block_loop():
    T = 1.6; t = tm(T); o = lambda ph=0., n=1: Z0(sn(t, T, n, ph)); z = 0 * t; c = base(t); c['pos'] = v3(*BL['pos']) + np.stack([.004 * o(.7), .004 * o(1.), -.009 * o()], 1); c['hips'] = v3(*BL['hips']) + np.stack([.6 * o(), .8 * o(.6), z], 1); c['spine'] = v3(*BL['spine']) + np.stack([-1.3 * o(-.4), .7 * o(-.6), z], 1); c['look'] = v3(*BL['look']) + np.stack([.7 * o(-.8), 1.2 * o(.5), z], 1); c['wx'] = v3(*BLX) + np.stack([z, .004 * o(.4), .006 * o(-.5)], 1); c['wr'] = rot((1., 0, 0), np.radians(.8 * o(-.3))) @ BLR; c['carry'] = 0.; c['right'] = dict(z=BLZ[0], pole=v3(-.15, .1, -.2)); c['left'] = dict(z=BLZ[1], grip=1.); c['feet'] = {k: dict(at=v[0], yaw=v[1]) for k, v in BLA.items()}; return t, c, True


def block_hit():
    """a blow lands on the shaft: arms give way, the body takes it down into the legs, then pushes back"""
    T = .45; t = ts(T); c = base(t, **{k: [(0, BL[k]), (.05, tuple(np.asarray(BL[k]) + v3(*o))), (.12, tuple(np.asarray(BL[k]) + 1.12 * v3(*o))), (.26, tuple(np.asarray(BL[k]) - .16 * v3(*o))), (T, BL[k])] for k, o in (('pos', (0, .075, -.070)), ('hips', (-7, -4, 0)), ('spine', (-6, -8, 2)), ('look', (5, -5, 3)))}); X = v3(*BLX); wp(t, c, [(0, tuple(X), BLR), (.04, tuple(X + v3(.02, .13, .02)), rot((1., 0, 0), np.radians(-13)) @ BLR), (.11, tuple(X + v3(.02, .15, .01)), rot((1., 0, 0), np.radians(-16)) @ BLR), (.25, tuple(X + v3(0, -.035, 0)), rot((1., 0, 0), np.radians(4)) @ BLR), (T, tuple(X), BLR)], [(0, 0), (T, 0)]); s = (np.sin(t * 95) * np.exp(-t * 14))[:, None] * smooth(.0, .03, t)[:, None]; c['wx'] = c['wx'] + s * v3(.006, .010, .004); c['look'] = c['look'] + s * v3(1.5, 0, 1); c['right'] = dict(z=BLZ[0], pole=v3(-.15, .1, -.2)); c['left'] = dict(z=BLZ[1], grip=1.)
    ft = guard_feet(t, 1); ft.heel('Left', (0, 0), (.06, -5), (.14, -4), (.24, 0)); c['feet'] = ft.out(); c.ft = ft; return t, c, False


def block_end():
    T = .35; t = ts(T); c = base(t, **{k: [(0, BL[k]), (.10, tuple(np.asarray(BL[k]) * .7 + np.asarray(DEF[k]) * .3)), (.27, tuple(np.asarray(DEF[k]) * 1.03 - .03 * np.asarray(BL[k]))), (T, None)] for k in BL}); wp(t, c, [(0, BLX, BLR), (.12, (-.24, -.28, 1.46), frame_((-.38, .34, .86), (.34, -.74, .56))), (.28, None, None), (T, None, None)], [(0, 0), (.12, 0), (.30, 1), (T, 1)]); c['right'] = rh(t, [(0, BLZ[0]), (.05, BLZ[0]), (.27, CARRY_H), (T, CARRY_H)]); c['left'] = dict(lh(t, [(0, (.18, -.36, 1.06), (-.3, -.75, .1), (-.6, .3, -.3), FIST), (.12, (.25, -.34, 1.06), (.0, -.8, -.4), (-.7, .3, -.3), REL), (T,)]), grip=keys(t, [(0, 1), (.02, 1), (.13, 0), (T, 0)]), z=BLZ[1])
    ft = guard_feet(t, 1); ft.step('Left', .07, .19, ankle=ST_L, yaw=YL, lift=.03, off=12, land=-3); ft.step('Right', .17, .30, ankle=ST_R, yaw=YR, lift=.03, off=14, land=4); c['feet'] = ft.out(); c.ft = ft; return t, c, False


def hit():
    """a blow to the chest: the ribs go back first, the head whips after them, one short step catches the weight"""
    T = .56; t = ts(T); c = base(t, pos=[(0, None), (.07, (-.02, .095, -.075)), (.16, (-.02, .105, -.095)), (.34, (-.02, .03, -.055)), (T, None)], hips=[(0, None), (.07, (-7, -34, 5)), (.17, (-2, -32, 4)), (.36, (2, -23, 3)), (T, None)], spine=[(0, None), (.065, (-24, -4, 4)), (.16, (-8, 2, -2)), (.27, (11, 9, -6)), (.42, (3, 8, -5)), (T, None)], look=[(0, None), (.045, (10, 4, 0)), (.10, (-22, -12, 8)), (.24, (15, 3, -2)), (.40, (3, 0, 2)), (T, None)], bounce=keys(t, [(0, 0), (.05, -2), (.13, 12), (.24, 4), (.31, -2.5), (.40, 1.5), (T, 0)]))
    c['left'] = lh(t, [(0,), (.05, (.31, -.12, 1.02), None, None, OPEN), (.13, (.46, -.44, 1.18), (.35, -.85, .1), (-.4, -.1, -.9), OPEN), (.27, (.34, -.22, 1.02), (.1, -.5, -.85), None, REL), (T,)]); ft = Feet(PN, t, dict(Left=(ST_L, YL), Right=(ST_R, YR))); ft.step('Right', .05, .17, ankle=(-.180, .310, 0), yaw=-50, lift=.05, off=16, land=12); ft.heel('Left', (.02, 0), (.10, -9), (.22, 0)); ft.step('Right', .33, .47, ankle=ST_R, yaw=YR, lift=.03, off=18, land=3); c['feet'] = ft.out(); c.ft = ft; return t, c, False


def hit_heavy():
    """thrown back by a heavy blow: two staggering steps, bent double, slowly up again"""
    T = 1.15; t = ts(T); c = base(t, pos=[(0, None), (.08, (-.01, .12, -.10)), (.22, (.01, .20, -.17)), (.40, (.0, .16, -.23)), (.62, (-.01, .10, -.19)), (.92, (-.02, .03, -.07)), (T, None)], hips=[(0, None), (.08, (-13, -38, 6)), (.22, (6, -20, -5)), (.42, (15, -24, 2)), (.64, (12, -25, 3)), (.94, (2, -25, 3)), (T, None)], spine=[(0, None), (.07, (-30, -8, 6)), (.20, (4, 8, -4)), (.40, (34, 10, -5)), (.64, (28, 9, -5)), (.95, (4, 8, -5)), (T, None)], look=[(0, None), (.05, (12, 6, 0)), (.11, (-28, -20, 14)), (.28, (24, 6, -5)), (.45, (34, 4, 4)), (.68, (16, -2, 0)), (.92, (0, 0, 2)), (T, None)], bounce=keys(t, [(0, 0), (.05, -2), (.15, 20), (.28, 6), (.40, 10), (.52, 0), (.62, 2), (.8, 0), (T, 0)]))
    c['left'] = lh(t, [(0,), (.05, (.31, -.12, 1.02), None, None, OPEN), (.15, (.54, -.42, 1.34), (.5, -.75, .3), (-.3, -.2, -.9), OPEN), (.32, (.50, -.20, 1.10), (.55, -.6, -.5), (-.4, 0, -.9), OPEN), (.50, (.13, -.295, 1.16), (-.75, -.30, -.25), (-.1, .95, -.1), REL), (.72, (.14, -.285, 1.15), (-.75, -.30, -.25), (-.1, .95, -.1), REL), (T,)]); ft = Feet(PN, t, dict(Left=(ST_L, YL), Right=(ST_R, YR))); ft.step('Right', .05, .18, ankle=(-.190, .450, 0), yaw=-44, lift=.07, off=20, land=14); ft.step('Left', .20, .34, ankle=(.160, .010, 0), yaw=8, lift=.06, off=18, land=8); ft.step('Left', .70, .86, ankle=ST_L, yaw=YL, lift=.04, land=-6); ft.step('Right', .86, 1.03, ankle=ST_R, yaw=YR, lift=.04, off=24, land=3); c['feet'] = ft.out(); c.ft = ft; return t, c, False


def stun():
    """dazed: he hangs on the scythe that stands on its butt, knees soft, the head rolls"""
    T = 2.4; t = tm(T); o = lambda ph=0., n=1: sn(t, T, n, ph); z = 0 * t; c = base(t); c['pos'] = v3(-.045, -.03, -.175) + np.stack([.040 * o(), .020 * o(1.3), -.018 * o(.6, 2)], 1); c['hips'] = v3(12, -20, 0) + np.stack([2. * o(.6, 2), 3 * o(.5), 4.5 * o()], 1); c['spine'] = v3(24, 8, 0) + np.stack([3.5 * o(.2, 2), 4 * o(.9), -5 * o(-.35)], 1); c['look'] = v3(34, 0, 0) + np.stack([8 * o(1.57 - .7), 9 * o(-.5), 15 * o(-.7)], 1); c['gaze'] = .75
    B = v3(-.215, -.515, 0); w = nrm(np.stack([-.02 + .030 * o(-.15), .10 + .022 * o(1.1), z + 1], 1)); c['wr'] = frame_(w, v3(.55, -.80, 0)); c['wx'] = B + w * (-G.BUTT + .105); c['wc'] = 0.; c['carry'] = 0.; c['fit'] = 0; c['right'] = dict(z=.16, flip=1., pole=v3(-.3, .3, -.4)); c['left'] = dict(z=-.03, grip=1., flip=1., pole=v3(.3, .2, -.4)); c['master'] = 'None'
    c['feet'] = dict(Left=dict(at=v3(.165, -.12, 0), yaw=14.), Right=dict(at=v3(-.175, .20, 0), yaw=-34.)); return t, c, True


# ---------------------------------------------------------------- scythe on the chain
ARM = -(G.BUTT - .0855)                                                                          # from the ring to the middle grip
radial = lambda ph, e=0.: np.stack([np.sin(np.radians(ph)) * np.cos(np.radians(e)), -np.cos(np.radians(ph)) * np.cos(np.radians(e)), np.sin(np.radians(e)) + 0 * ph], 1)       # 0 = ahead, + = round to his left


def orbit(ph, H, L, e, lag=0.):
    """the scythe at the end of a tight chain, circling round the fist H: head outwards, blade ahead"""
    e = np.broadcast_to(np.asarray(e, float), ph.shape); u = radial(ph, e); w = radial(ph - lag, e); b = radial(ph + 90., 0.); return H + u * np.asarray(L)[:, None] + w * ARM, frame_(w, b), u


def onchain(H, u):
    return H, frame_(u, np.broadcast_to(v3(0, 0, -1.), u.shape))


LIP = .052; WHIRL0 = nrm(v3(.13, .22, .96)); HUB = v3(.25, -.265, 1.985)                      # the fist stays in front of the head and to its left, there the arm can lead the circle without wringing


def lasso(H, ph, a=24.):
    """fist of the whirl: the chain runs out of its upper end at H and turns freely there. the fist only leans towards the chain, its axis draws a cone; the forearm never twists along with the scythe.
    returns the tool for the fist and the way from the middle of the fist to H"""
    g = nrm(WHIRL0 + radial(ph) * np.tan(np.radians(a))); return (H - g * LIP, frame_(g, np.broadcast_to(v3(0, -1., 0), g.shape))), g * LIP


SPIN0 = -30.; SPIN_L = .78


def hub(ph): a = np.radians(ph + 70.); return HUB + np.stack([.055 * np.sin(a), -.055 * np.cos(a), .012 * np.sin(a)], 1)


def spin_body(t, ph): a = np.radians(ph + 180.); return np.stack([.022 * np.sin(a), -.022 * np.cos(a), 0 * a], 1), np.stack([-2.6 * np.cos(a), 0 * a, 2.6 * np.sin(a)], 1)


SPB = dict(pos=v3(-.01, .02, -.07), hips=v3(1, -12, 1), spine=v3(-3, 4, -8), look=v3(2, 0, 0)); SPR = dict(at=v3(-.50, -.16, 1.10), fd=v3(-.70, -.45, -.50), pl=v3(.15, .0, -1.)); PH_R = v3(.4, .15, .1)


def spin():
    """whirls the scythe overhead on its chain, the arm leads the circle, the body leans against the pull"""
    T = 1.; t = tm(T); ph = SPIN0 + 720. * t; H = hub(ph); X, R_, u = orbit(ph, H, np.full(len(t), SPIN_L), 1.5 + 3.5 * np.sin(np.radians(ph + 40)), 5.); dp, dr = spin_body(t, ph); c = base(t); c['pos'] = SPB['pos'] + dp; c['hips'] = SPB['hips'] + dr * .6; c['spine'] = SPB['spine'] + dr; c['look'] = np.tile(SPB['look'], (len(t), 1)) + dr * .3; c['fly'] = (X, R_, np.ones(len(t))); c['fit'] = 0; c['carry'] = 0.; c['wx'] = X; c['wr'] = R_; c['wc'] = 0.
    c['right'] = dict(grip=0., at=SPR['at'] - dp * .8, fd=SPR['fd'], pl=SPR['pl'], curl=(14., 18., 22., 26.)); tool, c['chain_lip'] = lasso(H, ph); c['left'] = dict(grip=1., tool=tool, oblique=48., pole=PH_R, clav=v3(0, 0, -6)); c['master'] = 'None'; c['chain'] = np.linalg.norm(X - R_[..., 2] * ARM - H, axis=1) + .02; c['chain_from'] = 1.; c['feet'] = {k: dict(at=v[0], yaw=v[1]) for k, v in SPF.items()}; c['wind'] = np.stack([1.2 * np.cos(np.radians(ph)), 1.2 * np.sin(np.radians(ph)), .4 + 0 * t], 1); return t, c, True


SPF = dict(Left=(v3(.170, -.170, 0), 8.), Right=(v3(-.190, .200, 0), -44.))


def spin_start():
    """lets the scythe slide off the shoulder, throws it round at the end of the chain and brings it up to speed"""
    T = 1.2; t = ts(T); ph = keys(t, [(0, -170), (.26, -152), (.40, -100), (.56, 18), (.76, 200), (.94, 402), (1.10, 618), (1.17, 668.4), (T, 690)]); ph = np.where(t > 1.10, 690 + 720 * (t - T), ph); k = smooth(.36, .46, t); H = keys(t, [(0, (.26, -.30, 1.10)), (.28, (.12, -.50, 1.30)), (.46, (.10, -.46, 1.50)), (.70, (.20, -.33, 1.87)), (.92, tuple(hub(np.array([402.]))[0])), (T, tuple(HUB))]); g = smooth(.85, 1.1, t)[:, None]; H = H * (1 - g) + hub(ph) * g; L = keys(t, [(0, .50), (.36, .52), (.60, .70), (.90, SPIN_L), (T, SPIN_L)]); e = keys(t, [(0, -4), (.4, -10), (.7, -3), (1., 0), (T, 0)]) + (1.5 + 3.5 * np.sin(np.radians(ph + 40))) * smooth(.7, 1.1, t); X, R_, u = orbit(ph, H, L, e, keys(t, [(0, 0), (.4, 0), (.6, 12), (1., 5), (T, 5)]))
    dp, dr = spin_body(t, ph); q = smooth(.6, 1.1, t)[:, None]; c = base(t, pos=[(0, None), (.22, (-.055, .08, -.12)), (.44, (.02, -.05, -.13)), (.75, (-.01, .02, -.08)), (T, tuple(SPB['pos']))], hips=[(0, None), (.24, (-1, -46, 4)), (.46, (6, 8, -2)), (.70, (3, -4, 0)), (T, tuple(SPB['hips']))], spine=[(0, None), (.26, (-2, -34, -6)), (.47, (9, 22, 5)), (.72, (0, 8, -6)), (T, tuple(SPB['spine']))], look=[(0, None), (.3, (3, -6, 0)), (T, tuple(SPB['look']))]); c['pos'] = c['pos'] + dp * q; c['hips'] = c['hips'] + dr * .6 * q; c['spine'] = c['spine'] + dr * q; c['look'] = c['look'] + dr * .3 * q
    c['wc'] = 1.; wp(t, c, [(0, None, None), (.10, (-.24, -.22, 1.54), frame_((-.12, .80, .58), (-.45, -.55, .70))), (.25, (-.42, -.32, 1.40), frame_((-.12, .94, .24), (-.80, -.25, .55))), (.34, (-.46, -.26, 1.36), frame_((-.80, .58, -.02), (-.58, -.80, .0))), (.42, (-.44, -.46, 1.30), frame_((-.99, .05, -.12), (-.05, -.99, .0))), (T, (-.44, -.46, 1.30), frame_((-.6, -.8, -.12), (.8, -.6, .0)))], [(0, 1), (.03, 1), (.15, 0), (T, 0)]); c['fly'] = (X, R_, k)
    gr = keys(t, [(0, 1), (.37, 1), (.44, 0), (T, 0)]); c['right'] = dict(rh(t, [(0, CARRY_H), (.06, CARRY_H), (.24, -.30), (T, -.30)]), grip=gr, release=.17, at=keys(t, [(0, (-.45, -.40, 1.30)), (.40, (-.40, -.44, 1.26)), (.54, (-.26, -.52, 1.27)), (.74, (-.42, -.30, 1.16)), (T, tuple(SPR['at']))]) - dp * .8 * q, fd=keys(t, [(0, (-.5, -.8, -.1)), (.45, (-.4, -.9, -.1)), (T, tuple(SPR['fd']))]), pl=keys(t, [(0, (.9, -.2, -.1)), (.40, (.9, -.2, -.1)), (.62, (.75, 0, -.7)), (.95, tuple(SPR['pl'])), (T, tuple(SPR['pl']))]), curl=keys(t, [(0, FIST), (.40, (40, 44, 48, 50)), (.48, OPEN), (T, (14., 18., 22., 26.))]))
    tool, c['chain_lip'] = lasso(H, ph); lg = keys(t, [(0, 0), (.10, 0), (.30, 1), (T, 1)]); c['left'] = dict(lh(t, [(0,), (.25, (.20, -.42, 1.30), (-.2, -.9, .2), (-.5, 0, -.8), REL), (T, (.25, -.27, 1.9), (-.2, -.3, .9), (-.5, -.3, 0), FIST)]), grip=lg, tool=tool, oblique=48., pole=np.stack([keys(t, [(0, 0), (.5, .2), (T, PH_R[0])]), .15 * smooth(.4, 1, t), .1 * smooth(.4, 1, t)], 1), clav=np.stack([0 * t, 0 * t, -6 * smooth(.4, .9, t)], 1)); c['chain'] = np.maximum(keys(t, [(0, 1.22), (.3, .8), (.42, .6), (T, .5)]), (np.linalg.norm(X - R_[..., 2] * ARM - H, axis=1) + .02) * smooth(.30, .42, t)); c['chain_from'] = lg; c['solid'] = keys(t, [(0, 1), (.34, 1), (.42, 0), (T, 0)])
    ft = Feet(PN, t, dict(Left=(ST_L, YL), Right=(ST_R, YR))); ft.step('Left', .26, .42, ankle=SPF['Left'][0], yaw=8, lift=.05); ft.pivot('Right', .32, .48, -26, 14); ft.step('Right', .56, .72, ankle=SPF['Right'][0], yaw=-44, lift=.04, land=6, off=18); c['feet'] = ft.out(); c.ft = ft; return t, c, False


def spin_end():
    """pulls the chain in, catches the shaft at his right side and lets it swing on to the shoulder"""
    T = 1.15; t = ts(T); ph = SPIN0 + 720 * t; tc = .50; k0 = 262.; ph = np.where(t < .10, ph, keys(t, [(0, -30), (.10, 42), (.20, 112), (.34, 194), (tc, k0), (.62, 292), (T, 300)])); H = keys(t, [(0, tuple(hub(np.array([SPIN0]))[0])), (.10, (.24, -.28, 1.94)), (.30, (.19, -.36, 1.62)), (tc, (.06, -.42, 1.25)), (T, (.08, -.40, 1.18))]); g = smooth(.12, 0, t)[:, None]; H = H * (1 - g) + hub(ph) * g; L = keys(t, [(0, SPIN_L), (.14, SPIN_L), (.36, .46), (tc, .20), (T, .20)]); e = (1.5 + 3.5 * np.sin(np.radians(ph + 40))) * smooth(.2, 0, t) + keys(t, [(0, 0), (.2, -3), (tc, -8), (T, -8)]); X, R_, u = orbit(ph, H, L, e, keys(t, [(0, 5), (.3, 0), (tc, -4), (T, 0)])); i = int(round(tc * FPS)); dp, dr = spin_body(t, ph); q = smooth(.3, 0, t)[:, None]
    c = base(t, pos=[(0, tuple(SPB['pos'])), (.30, (-.01, .03, -.10)), (.52, (-.04, .06, -.14)), (.72, (-.05, .05, -.11)), (.98, (-.025, .02, -.055)), (T, None)], hips=[(0, tuple(SPB['hips'])), (.30, (2, -4, 0)), (.52, (3, -27, 3)), (.70, (0, -40, 4)), (.98, (1, -26, 3)), (T, None)], spine=[(0, tuple(SPB['spine'])), (.30, (4, 10, 0)), (.52, (6, -14, -5)), (.72, (0, -26, -7)), (.98, (3, 6, -5)), (T, None)], look=[(0, tuple(SPB['look'])), (.40, (3, -22, 0)), (.60, (3, -16, 0)), (.85, (3, 0, 2)), (T, None)]); c['pos'] = c['pos'] + dp * q; c['hips'] = c['hips'] + dr * .6 * q; c['spine'] = c['spine'] + dr * q; c['look'] = c['look'] + dr * .3 * q
    wp(t, c, [(0, False, R_[i]), (tc, False, R_[i]), (.64, False, frame_((-.66, .74, .08), (-.60, -.60, .50))), (.80, False, frame_((-.30, .78, .55), (.10, -.62, .78))), (1.02, False, None), (T, False, None)], [(0, 0), (.72, 0), (1.02, 1), (T, 1)]); c['wx'] = keys(t, [(0, tuple(X[i])), (tc, tuple(X[i])), (.60, (-.72, .36, 1.24)), (.80, (-.42, .20, 1.44)), (T, (-.22, .15, 1.50))]); c['wc'] = 0.; c['fly'] = (X, R_, smooth(tc + .08, tc, t)); c['solid'] = smooth(.5, .62, t)
    c['right'] = dict(rh(t, [(0, -.74), (tc + .02, -.74), (.70, -.46), (.92, CARRY_H), (T, CARRY_H)]), grip=keys(t, [(0, 0), (.40, 0), (tc + .01, 1), (T, 1)]), at=keys(t, [(0, tuple(SPR['at'])), (.30, (-.40, -.30, 1.28)), (tc, (-.42, -.36, 1.30)), (T, (-.4, -.3, 1.2))]), fd=keys(t, [(0, tuple(SPR['fd'])), (.35, (-.7, -.6, .1)), (T, (-.6, -.7, .1))]), pl=keys(t, [(0, tuple(SPR['pl'])), (.4, (.5, -.6, .3)), (T, (.5, -.6, .3))]), curl=keys(t, [(0, (14., 18., 22., 26.)), (.3, OPEN), (.42, OPEN), (T, FIST)]))
    tool, c['chain_lip'] = lasso(H, ph); lg = keys(t, [(0, 1), (.52, 1), (.66, 0), (T, 0)]); c['left'] = dict(lh(t, [(0, (.13, -.3, 1.5), (-.2, -.9, .2), (-.5, 0, -.8), FIST), (.60, (.24, -.34, 1.12), (-.1, -.8, -.4), (-.7, 0, -.5), REL), (.98,), (T,)]), grip=lg, tool=tool, oblique=48., pole=np.stack([keys(t, [(0, PH_R[0]), (.5, .1), (T, 0)]), .15 * smooth(.5, 0, t), .1 * smooth(.5, 0, t)], 1), clav=np.stack([0 * t, 0 * t, -6 * smooth(.3, 0, t)], 1)); r = X - R_[..., 2] * ARM; c['chain'] = np.maximum(keys(t, [(0, .5), (tc, .6), (.8, 1.1), (T, 1.22)]), (np.linalg.norm(r - H, axis=1) + .02) * smooth(tc + .05, tc, t)); c['chain_from'] = lg
    ft = Feet(PN, t, dict(Left=(SPF['Left'][0], 8.), Right=(SPF['Right'][0], -44.))); ft.step('Left', .70, .84, ankle=ST_L, yaw=YL, lift=.03); ft.step('Right', .86, 1.0, ankle=ST_R, yaw=YR, lift=.03, land=4, off=14); ft.heel('Left', (.40, 0), (.55, 10), (.68, 6)); c['feet'] = ft.out(); c.ft = ft; return t, c, False


HOOK_X, HOOK_R = v3(0, -4.0, .905), frame_((0, -.970, -.245), (0, .245, -.970))                   # the blade bites the ground more than four metres ahead
AW = dict(pos=v3(-.03, .115, -.185), hips=v3(-9, -30, 4), spine=v3(-7, 4, -3), look=v3(4, 0, 0)); AWH = v3(.13, -.47, 1.21); AWF = dict(Left=(v3(.150, -.270, 0), 6.), Right=(v3(-.195, .345, 0), -54.)); AWR = dict(at=v3(-.52, .10, 1.10), fd=v3(-.60, .20, -.75), pl=v3(.30, -.35, -.80))
ring = lambda X, R_: X - R_[..., 2] * ARM


def away():
    """holds the tight chain, the whole weight against it"""
    T = 1.6; t = tm(T); o = lambda ph=0., n=1: Z0(sn(t, T, n, ph)); z = 0 * t; c = base(t); c['pos'] = AW['pos'] + np.stack([.006 * o(.5), .010 * o(), -.006 * o(.4)], 1); c['hips'] = AW['hips'] + np.stack([-1.2 * o(), z, z], 1); c['spine'] = AW['spine'] + np.stack([-1.4 * o(-.4), 1.6 * o(-.2), z], 1); c['look'] = AW['look'] + np.stack([.8 * o(-.6), 1.4 * o(.8), z], 1); c['wc'] = 0.; c['wx'] = np.tile(HOOK_X, (len(t), 1)); c['wr'] = rot((1., 0, 0), np.radians(.35 * o(0, 4))) @ HOOK_R; c['fit'] = 0; c['carry'] = 0.; c['master'] = 'None'
    H = AWH + np.stack([.003 * o(1, 3), .012 * o(-.2) + .0025 * o(0, 7), .003 * o(.3, 5)], 1); B = ring(c['wx'], c['wr']); u = nrm(B - H); c['left'] = dict(grip=1., tool=onchain(H, u), oblique=50.); c['chain_from'] = 1.; c['chain'] = np.linalg.norm(B - H, axis=1) * 1.004; c['right'] = dict(grip=0., at=AWR['at'] + np.stack([z, .010 * o(-.7), .008 * o(-.9)], 1), fd=AWR['fd'], pl=AWR['pl'], curl=np.stack([22 + 5 * j + 4 * o(-.5 * j) for j in range(4)], 1)); c['feet'] = {k: dict(at=v[0], yaw=v[1]) for k, v in AWF.items()}; return t, c, True


def throw():
    """draws the scythe far back over the shoulder and hurls it: it turns over once, the chain runs out of the sleeve, the blade bites, the chain snaps tight"""
    T = 1.2; t = ts(T); tr_, hit_ = .46, .80; c = base(t, pos=[(0, None), (.16, (-.045, .09, -.09)), (.32, (-.060, .135, -.135)), (.42, (.0, -.06, -.150)), (.52, (.03, -.175, -.190)), (.70, (.02, -.170, -.170)), (.83, (.01, -.215, -.160)), (.98, (-.03, .070, -.195)), (T, tuple(AW['pos']))], hips=[(0, None), (.18, (-4, -46, 4)), (.32, (-7, -54, 5)), (.42, (8, -6, 0)), (.54, (16, 12, -3)), (.72, (12, 8, -2)), (.84, (13, 6, -2)), (.99, (-6, -26, 3)), (T, tuple(AW['hips']))], spine=[(0, None), (.20, (-14, -30, -6)), (.33, (-21, -36, -8)), (.44, (12, 14, 2)), (.55, (26, 30, 5)), (.72, (18, 22, 4)), (.84, (20, 20, 4)), (.99, (-9, 0, -3)), (T, tuple(AW['spine']))], look=[(0, None), (.3, (-4, 0, 0)), (.55, (6, 0, 0)), (T, tuple(AW['look']))])
    wp(t, c, [(0, False, None), (.13, False, frame_((-.16, .84, .52), (-.30, -.45, .84))), (.31, False, frame_((-.20, .97, .12), (-.12, -.14, .98))), (.36, False, frame_((-.16, .80, .58), (-.08, -.58, .80))), (.41, False, frame_((-.09, .24, .96), (0, -.97, .24))), (tr_, False, frame_((-.03, -.36, .93), (0, -.93, -.36))), (.54, False, frame_((0, -.96, .28), (0, -.28, -.96))), (.64, False, frame_((.02, -.99, -.12), (0, .12, -.99))), (hit_, False, HOOK_R), (T, False, HOOK_R)], [(0, 1), (.03, 1), (.18, 0), (T, 0)]); q = np.exp(-np.maximum(t - hit_, 0) * 16) * (t > hit_); c['wr'] = rot((1., 0, 0), np.radians(5 * np.sin((t - hit_) * 62) * q)) @ c['wr']
    hold_ = keys(t, [(0, (-.24, .12, 1.52)), (.14, (-.30, .20, 1.66)), (.31, (-.36, .34, 1.72)), (.37, (-.34, .04, 1.96)), (.42, (-.31, -.38, 2.00)), (tr_, (-.27, -.67, 1.91)), (.56, (-.17, -1.74, 1.82)), (.67, (-.03, -2.98, 1.42)), (hit_, tuple(HOOK_X)), (T, tuple(HOOK_X))]); c['wx'] = hold_; c['wc'] = 0.; c['solid'] = keys(t, [(0, 1), (.36, 1), (.42, 0), (T, 0)]); g = keys(t, [(0, 1), (tr_ - .02, 1), (tr_ + .02, 0), (T, 0)]); c['dig'] = -.2; c['fit'] = c['stick'] = smooth(tr_ + .015, tr_ - .02, t)
    c['right'] = dict(rh(t, [(0, CARRY_H), (.06, CARRY_H), (.24, -.42), (T, -.42)], ((0, (-.15, .1, -.2)), (.3, (-.3, .2, .5)), (.6, (0, 0, 0)))), grip=g, release=.16, at=keys(t, [(0, (-.2, -.45, 1.4)), (tr_, (-.16, -.49, 1.42)), (.56, (-.10, -.46, 1.20)), (.70, (-.08, -.35, 1.09)), (.98, (-.44, .02, 1.12)), (T, tuple(AWR['at']))]), fd=keys(t, [(0, (0, -1, 0)), (.50, (.05, -.95, -.2)), (.68, (.30, -.75, -.6)), (T, tuple(AWR['fd']))]), pl=keys(t, [(0, (.2, 0, -1)), (.36, (.2, 0, -1)), (tr_, (.98, 0, .15)), (.56, (.90, .15, -.35)), (.72, (.3, .3, -.9)), (T, tuple(AWR['pl']))]), curl=keys(t, [(0, FIST), (tr_, (50, 52, 54, 56)), (.53, OPEN), (.75, REL), (T, (22, 27, 32, 37))]))
    B = ring(c['wx'], c['wr']); H = keys(t, [(0, (.26, -.66, 1.20)), (.44, (.26, -.66, 1.20)), (.60, (.20, -.74, 1.28)), (.80, (.16, -.80, 1.34)), (.86, (.15, -.84, 1.32)), (.99, (.14, -.42, 1.20)), (T, tuple(AWH))]); u = nrm(B - H); lg = smooth(.40, .58, t); c['left'] = dict(lh(t, [(0,), (.20, (.14, -.45, 1.36), (-.1, -.95, .1), (-.4, .2, -.9), OPEN), (.33, (.14, -.48, 1.44), (-.1, -.95, .15), (-.4, .2, -.9), OPEN), (.48, (.28, -.42, 1.24), (.1, -.95, .0), (-.6, .1, -.8), OPEN), (.62, (.20, -.49, 1.40), (.0, -.98, .05), (-.7, .0, -.7), OPEN), (.80, (.17, -.49, 1.40), (.0, -.98, .0), (-.8, .0, -.6), REL)]), grip=lg, tool=onchain(H, u), oblique=50., tight=keys(t, [(0, .55), (.70, .55), (.80, 1), (T, 1)])); d = np.linalg.norm(B - H, axis=1); c['chain_from'] = lg; c['chain'] = np.where(t < .40, 1.3, np.maximum(1.3, d * (1.05 - .046 * smooth(.74, .82, t)))); c['master'] = 'Right'
    ft = Feet(PN, t, dict(Left=(ST_L, YL), Right=(ST_R, YR))); ft.step('Right', .04, .20, ankle=AWF['Right'][0], yaw=-54, lift=.05, off=18, land=12); ft.step('Left', .24, .42, ankle=(.150, -.440, 0), yaw=8, lift=.10); ft.pivot('Right', .34, .48, -20, 24); ft.heel('Right', (.48, 30), (.60, 40), (.84, 38), (.96, 6), (1.02, 0)); ft.tr['Right']['y'] += [(.86, -20), (1.0, -54)]; ft.step('Left', .88, 1.02, ankle=AWF['Left'][0], yaw=6, lift=.04, off=8, land=-10); c['feet'] = ft.out(); c.ft = ft; return t, c, False


def catch():
    """tears the scythe out of the ground, it flies back butt first, the right hand takes it out of the air and its weight carries it over on to the shoulder"""
    T = 1.3; t = ts(T); tc = .56; c = base(t, pos=[(0, tuple(AW['pos'])), (.12, (-.02, .02, -.170)), (.26, (.03, .15, -.190)), (.40, (.03, .14, -.150)), (.54, (-.01, -.06, -.110)), (.66, (-.04, .11, -.170)), (.90, (-.035, .06, -.090)), (1.12, (-.022, .02, -.052)), (T, None)], hips=[(0, tuple(AW['hips'])), (.12, (4, -30, 3)), (.27, (-6, 14, -4)), (.40, (-2, 14, -3)), (.55, (6, -12, 0)), (.68, (-6, -42, 5)), (.92, (-1, -34, 4)), (T, None)], spine=[(0, tuple(AW['spine'])), (.12, (8, -4, 0)), (.28, (-12, 32, 5)), (.41, (-6, 24, 4)), (.55, (8, 6, 0)), (.68, (-14, -26, -6)), (.92, (-4, -4, -6)), (T, None)], look=[(0, tuple(AW['look'])), (.38, (-6, 0, 0)), (.56, (-4, -4, 0)), (.80, (-2, -6, 0)), (T, None)])
    wp(t, c, [(0, False, HOOK_R), (.20, False, HOOK_R), (.29, False, frame_((-.02, -.97, .10), (0, -.10, -.99))), (.42, False, frame_((-.05, -.94, .34), (-.10, -.33, -.94))), (tc, False, frame_((-.13, -.58, .80), (-.10, -.80, -.58))), (.66, False, frame_((-.26, -.20, .94), (.10, -.97, -.18))), (.77, False, frame_((-.32, .25, .91), (.35, -.86, .36))), (.88, False, frame_((-.26, .66, .70), (.40, -.62, .68))), (1.06, False, None), (T, False, None)], [(0, 0), (.78, 0), (1.06, 1), (T, 1)]); c['wx'] = keys(t, [(0, tuple(HOOK_X)), (.20, tuple(HOOK_X)), (.29, (-.03, -3.62, 1.12)), (.42, (-.16, -2.15, 1.62)), (tc, (-.395, -.925, 1.89)), (.66, (-.38, -.41, 1.715)), (.77, (-.40, -.155, 1.61)), (.90, (-.32, .06, 1.62)), (T, (-.22, .15, 1.52))]); c['wc'] = 0.; c['dig'] = -.2; c['solid'] = smooth(.60, .72, t); c['fit'] = c['stick'] = smooth(tc - .01, tc + .02, t)
    c['right'] = dict(rh(t, [(0, -.50), (.72, -.50), (.92, CARRY_H), (T, CARRY_H)], ((0, (0, 0, 0)), (.7, (-.3, .1, .1)), (T, (-.15, .1, -.2)))), grip=smooth(tc - .07, tc, t), at=keys(t, [(0, tuple(AWR['at'])), (.26, (-.46, .14, 1.12)), (.42, (-.34, -.40, 1.44)), (tc, (-.30, -.56, 1.52)), (T, (-.3, -.5, 1.5))]), fd=keys(t, [(0, tuple(AWR['fd'])), (.24, (-.45, -.25, -.85)), (.32, (-.35, -.80, -.25)), (.42, (-.1, -.95, .3)), (T, (-.1, -.95, .3))]), pl=keys(t, [(0, tuple(AWR['pl'])), (.40, (.75, -.1, .1)), (T, (.75, -.1, .1))]), curl=keys(t, [(0, (22, 27, 32, 37)), (.38, OPEN), (.50, OPEN), (tc + .02, FIST), (T, FIST)]))
    B = ring(c['wx'], c['wr']); H = keys(t, [(0, tuple(AWH)), (.12, (.14, -.66, 1.27)), (.27, (.34, -.10, 1.10)), (.42, (.34, -.14, 1.12)), (T, (.34, -.2, 1.05))]); u = nrm(B - H); lg = keys(t, [(0, 1), (.36, 1), (.46, 0), (T, 0)]); c['left'] = dict(lh(t, [(0,), (.40, (.36, -.10, 1.10), (-.2, -.85, -.2), (-.8, 0, -.5), FIST), (.62, (.38, -.18, 1.06), (.1, -.7, -.7), (-.8, 0, -.4), REL), (.95,), (T,)]), grip=lg, tool=onchain(H, u), oblique=50.); d = np.linalg.norm(B - H, axis=1); c['chain_from'] = lg; c['chain'] = np.maximum(keys(t, [(0, 1.), (tc, 1.15), (T, 1.22)]), d * (1.004 + .16 * smooth(.26, .40, t)))
    ft = Feet(PN, t, {k: v for k, v in AWF.items()}); ft.heel('Left', (.18, 0), (.28, -8), (.40, 0)); ft.step('Left', .44, .57, ankle=(.150, -.320, 0), yaw=4, lift=.04); ft.step('Right', .82, .96, ankle=ST_R, yaw=YR, lift=.03, off=16, land=6); ft.step('Left', .98, 1.12, ankle=ST_L, yaw=YL, lift=.03, off=10, land=-4); c['feet'] = ft.out(); c.ft = ft; return t, c, False


def circle():
    """like a hammer thrower: both fists on the chain, two full turns, the scythe mows everything round him; caught in full swing and led out to the left"""
    T = 2.45; t = ts(T); tc = 1.36; ph = keys(t, [(0, -170), (.26, -152), (.40, -100), (.54, 8), (.74, 178), (.94, 368), (1.12, 548), (tc, 640), (1.50, 750), (T, 900)]); i = int(round(tc * FPS)); ps = keys(t, [(0, -24), (.26, -52), (.40, -12), (.54, 18), (.74, 192), (.94, 384), (1.12, 566), (1.30, 690), (1.46, 730), (1.66, 742), (2.0, 706), (T, 696)]); k = smooth(.36, .46, t); lean = keys(t, [(0, 0), (.5, 0), (.7, 1), (1.16, 1), (1.36, 0), (T, 0)])
    c = base(t, spine=[(0, None), (.24, (-2, -34, -6)), (.42, (10, -4, 0)), (.58, (-6, -8, 0)), (1.12, (-12, -8, 0)), (1.32, (4, -22, 0)), (1.46, (10, 4, 4)), (1.62, (12, 34, 8)), (1.80, (8, 24, 5)), (2.12, (2, 8, -5)), (T, None)], look=[(0, None), (.3, (3, -6, 0)), (1.5, (4, 0, 0)), (T, None)], gaze=keys(t, [(0, 1), (.42, 1), (.56, .1), (1.18, .1), (1.36, 1), (T, 1)])); u0 = radial(ph); c['pos'] = keys(t, [(0, tuple(HIP0)), (.24, (-.055, .08, -.13)), (.46, (.0, -.05, -.17)), (1.1, (.0, -.02, -.18)), (1.40, (.0, -.06, -.17)), (1.62, (.02, -.06, -.18)), (2.05, (-.03, .015, -.075)), (T, tuple(HIP0))]) - u0 * (.075 * lean)[:, None]; c['hips'] = np.stack([keys(t, [(0, HROT0[0]), (.3, 0), (.5, 4), (.8, -3), (1.2, -3), (1.5, 6), (2.1, 2), (T, HROT0[0])]), ps, keys(t, [(0, HROT0[2]), (.26, 4), (.5, 0), (1.3, 0), (1.6, -4), (T, HROT0[2])])], 1)
    ctr = c['pos'] + v3(0, 0, 1.20); H = ctr + radial(ph + 4 * lean) * keys(t, [(0, .38), (.56, .33), (.8, .312), (1.14, .312), (tc, .27), (T, .27)])[:, None] + v3(0, 0, -.08); H = keys(t, [(0, (.26, -.30, 1.10)), (.28, (.12, -.50, 1.28)), (.44, (.02, -.50, 1.22)), (T, (.02, -.50, 1.22))]) * (1 - smooth(.42, .56, t))[:, None] + H * smooth(.42, .56, t)[:, None]; L = keys(t, [(0, .50), (.36, .52), (.60, .85), (.90, 1.18), (1.12, 1.18), (1.26, .62), (tc, .14), (T, .14)]); e = keys(t, [(0, -4), (.40, -9), (.6, -7), (1.1, -6), (tc, -6), (T, -6)]) + 3.5 * np.sin(np.radians(ph - 60)) * lean; X, R_, u = orbit(ph, H, L, e, keys(t, [(0, 0), (.4, 0), (.6, 9), (1.1, 3), (tc, -3), (T, 0)]))
    n = nrm(v3(.12, .05, .99)); s4 = [(a, r) for a, r in swing(n, R_[i][:, 2], None, [(tc, 0), (1.46, 78), (1.56, 142), (1.68, 178), (1.86, 186)])]; wp(t, c, [(0, None, None), (.10, (-.24, -.22, 1.54), frame_((-.12, .80, .58), (-.45, -.55, .70))), (.25, (-.42, -.32, 1.40), frame_((-.12, .94, .24), (-.80, -.25, .55))), (.34, (-.46, -.26, 1.36), frame_((-.80, .58, -.02), (-.58, -.80, .0))), (.42, (-.44, -.46, 1.30), frame_((-.99, .05, -.12), (-.05, -.99, .0))), (.80, (-.44, -.40, 1.16)), (1.33, (-.44, -.40, 1.16)), (tc, (-.43, -.42, 1.165), s4[0][1])] + [(a, False, r) for a, r in s4[1:]] + [(1.41, (-.33, -.49, 1.18)), (1.46, (-.17, -.53, 1.19)), (1.51, (-.03, -.54, 1.18)), (1.57, (.08, -.50, 1.17)), (1.68, (.15, -.44, 1.15)), (1.88, (.15, -.41, 1.17)), (2.03, (.03, -.36, 1.27), frame_((.52, .56, .64), (.42, .30, -.85))), (2.16, (-.11, -.32, 1.38), frame_((.12, .70, .70), (.60, -.60, .52))), (2.36, (-.165, -.27, 1.42), None), (T, (-.165, -.27, 1.42), None)], [(0, 1), (.03, 1), (.15, 0), (2.10, 0), (2.36, 1), (T, 1)]); c['fist'] = (t > tc - .03) * 1.; c['fly'] = (X, R_, k * smooth(tc + .07, tc - .01, t)); c['solid'] = keys(t, [(0, 1), (.34, 1), (.42, 0), (tc, 0), (1.5, 1), (T, 1)])
    c['right'] = dict(rh(t, [(0, CARRY_H), (.06, CARRY_H), (.24, -.36), (.33, -.40), (.44, -.80), (.9, -.80), (1.0, -.76), (tc + .02, -.76), (1.60, -.62), (2.0, -.56), (2.30, CARRY_H), (T, CARRY_H)]), grip=1., tool=None, tight=keys(t, [(0, 1), (1.14, 1), (1.20, .25), (tc - .03, .25), (tc + .02, 1), (T, 1)])); lg = keys(t, [(0, 0), (.10, 0), (.30, 1), (tc - .04, 1), (tc + .06, 0), (1.50, 0), (1.62, 1), (1.94, 1), (2.06, 0), (T, 0)]); on = smooth(.35, .43, t) * smooth(tc - .06, tc - .20, t); bk = (t > 1.45) * 1.; c['stick'] = smooth(tc, tc + .08, t) + smooth(.38, .33, t); c['right']['hold'] = c['stick']

    def rtool(S, X_, Rw):
        a = H + u * .088; z = c['right']['z']; g = X_ + Rw[..., 2] * z[:, None]; j = int(round(tc * FPS)); w = (t > .8) & (t < j / FPS); h = .030 * (1 - np.exp((t[w] - j / FPS) / .030)); g[w] = g[j] - (g[j + 1] - g[j]) * FPS * h[:, None]; R2 = Rw.copy(); R2[w] = Rw[j] @ rexp(-rlog(T_(Rw[j]) @ Rw[j + 1])[None] * FPS * h[:, None]);                    # the palm waits where the shaft will come by and goes along with it before it closes
        Ra = frame_(u, np.broadcast_to(v3(0, 0, -1.), u.shape)); Rn = R2 @ partial(T_(R2) @ Ra, on); return g * (1 - on)[:, None] + a * on[:, None] - Rn[..., 2] * z[:, None], Rn

    c['left_z'] = keys(t, [(0, -.86), (tc, -.86), (1.45, -.34), (1.7, -.34), (2.0, -.28), (T, -.28)])

    up = .0 + 1.5 * smooth(.26, .38, t) * smooth(.66, .52, t); gu = nrm(u + np.stack([0 * up, 0 * up, up], 1)); lp = LIP * smooth(0, .8, up)[:, None] * gu; c['chain_lip'] = lp

    def ltool(S, X_, Rw): z = c['left_z']; a, r = onchain(H - lp, gu); Rn = r @ partial(T_(r) @ Rw, bk); return a * (1 - bk)[:, None] + (X_ + Rw[..., 2] * z[:, None]) * bk[:, None] - Rn[..., 2] * z[:, None], Rn
    c['right']['tool'] = rtool; c['right']['oblique'] = 45.; c['left'] = dict(lh(t, [(0,), (.25, (.20, -.42, 1.30), (-.2, -.9, .2), (-.5, 0, -.8), REL), (tc, (.06, -.50, 1.18), (-.2, -.9, .1), (-.5, .2, -.8), REL), (1.47, (.38, -.40, 1.12), (.35, -.85, .1), (-.4, .1, .8), OPEN), (1.58, (.42, -.40, 1.10), (.2, -.95, .1), (-.3, .2, .9), OPEN), (2.0, (.40, -.34, 1.20), (.1, -.8, -.4), (-.7, .1, .2), REL), (2.34, None, None, None, None), (T,)]), grip=lg, tool=ltool, oblique=45., hold=bk * lg, z=c['left_z']); c['chain'] = np.maximum(keys(t, [(0, 1.22), (.3, .8), (.42, .6), (1.3, .6), (1.6, 1.3), (T, 1.25)]), (np.linalg.norm(ring(X, R_) - H, axis=1) + .02) * smooth(.30, .42, t) * smooth(tc + .06, tc, t)); c['chain_from'] = lg * smooth(tc + .10, tc, t)
    WL, WR = v3(.150, -.300, 0), v3(-.190, .300, 0); ft = Feet(PN, t, dict(Left=(ST_L, YL), Right=(ST_R, YR))); ft.step('Left', .24, .40, ankle=WL, yaw=8, lift=.05); ft.pivot('Right', .32, .48, -20, 16)
    for j, (a, b, m) in enumerate(((.52, .94, .73), (.94, 1.34, 1.13))): y = 360 * j; ft.pivot('Left', a, m, y + 135, 14); ft.step('Right', a - .02, m, ankle=(.02, -.235, 0), yaw=y + 172, lift=.10, land=12); ft.pivot('Right', m + .02, b - .01, y + 318, 14); ft.step('Left', m + .02, b, ankle=WL, yaw=y + 368, lift=.10, land=8)
    ft.step('Right', 1.35, 1.50, ankle=WR, yaw=360 + 326, lift=.05, land=12)
    ft.step('Left', 1.98, 2.14, ankle=ST_L, yaw=720 + YL, lift=.03, off=12, land=-4); ft.step('Right', 2.14, 2.30, ankle=ST_R, yaw=720 + YR, lift=.03, off=14, land=5); c['feet'] = ft.out(); c.ft = ft; return t, c, False


# ---------------------------------------------------------------- ritual form: upright, the scythe stands beside him, the left hand leads the threads
STAND = -G.BUTT + .108                                                                           # height of the middle grip when the scythe stands on its butt
RI = dict(pos=v3(-.010, .0, -.022), hips=v3(-1, -14, 1.5), spine=v3(-5, 8, -2), look=v3(-5, 0, 5)); RIB = v3(-.40, -.20, 0); RIW = nrm(v3(-.05, .02, 1)); RIBL = v3(-.83, -.56, 0); RIX = RIB + RIW * STAND; RIR = frame_(RIW, RIBL); RIZ = .22
RIF = dict(Left=(v3(.125, -.115, 0), 10.), Right=(v3(-.135, .115, 0), -34.)); RIL = dict(at=v3(.36, -.36, 1.30), fd=v3(.30, -.90, .30), pl=v3(-.1, .15, 1.)); RIC = (12., 17., 24., 31.); RIP_ = v3(-.35, .25, -.2)


def rbase(t, **K):
    """ritual stance with changes; None = the value of the stance"""
    c = Ctl(fit=0, master='None', chain=1.95, carry=0., wc=0., wx=np.tile(RIX, (len(t), 1)), wr=np.tile(RIR, (len(t), 1, 1)), wind=v3(0, 0, .9), feet={k: dict(at=v[0], yaw=v[1]) for k, v in RIF.items()}, right=dict(z=RIZ, grip=1., pole=RIP_), left=lr(t, []), **{k: np.tile(v, (len(t), 1)) for k, v in RI.items()})
    for k, v in K.items(): c[k] = keys(t, [(a, RI[k] if x is None else x) for a, x in v]) if isinstance(v, list) else v
    return c


def lr(t, K, side=1, **kw):
    """left hand (side 1) or right hand (-1) in the ritual clips: (time, wrist, fingers, palm, curl); None = as in the stance"""
    K = K or [(0, None, None, None, None)]; m = v3(side, 1, 1); f = lambda i, d: keys(t, [(k[0], d if len(k) <= i or k[i] is None else k[i]) for k in K]); return dict(at=f(1, RIL['at'] * m), fd=f(2, RIL['fd'] * m), pl=f(3, RIL['pl'] * m), curl=f(4, RIC), grip=0., spread=7., **kw)


def ritual_idle():
    """slow breath, the head leans aside, the fingers of the left hand play as if they held threads"""
    T = 4.; t = tm(T); z = 0 * t; o = lambda ph=0., n=1: Z0(sn(t, T, n, ph)); c = rbase(t); c['pos'] = RI['pos'] + np.stack([.010 * o(.6), .006 * o(1.8), -.005 * o()], 1); c['hips'] = RI['hips'] + np.stack([.4 * o(), 1.2 * o(.6), .8 * o(.6)], 1); c['spine'] = RI['spine'] + np.stack([-1.5 * o(-.2), 1.8 * o(-.5), -.8 * o(.6)], 1); c['look'] = RI['look'] + np.stack([1.4 * o(-.9), 5. * o(-1.2), 2.4 * o(-.4)], 1)
    sway = rot((1., 0, 0), np.radians(.5 * o(-.4))) @ rot((0, 1., 0), np.radians(.6 * o(.7))); c['wr'] = sway @ RIR; c['wx'] = RIB + mv(sway, RIW) * STAND
    c['left'] = dict(at=RIL['at'] + np.stack([.012 * o(.9), .012 * o(-.5), .020 * o(-.3)], 1), fd=RIL['fd'] + np.stack([.10 * o(1.1), z, .08 * o(-.8)], 1), pl=RIL['pl'] + np.stack([.16 * o(.4, 2), z, z], 1), curl=np.stack([RIC[j] + (13 - 1.5 * j) * o(-.95 * j, 3) * .55 + 9 * o(-.95 * j + .8, 2) * .5 for j in range(4)], 1), grip=0., spread=7. + 3 * o(.5, 2), clav=np.stack([z, z, -1.2 * o(-.3)], 1)); return t, c, True


def gz(R): return -.004 - np.einsum('fj,pj->fp', R[:, 2], WPTS).min(1)                           # height of the middle grip for a blade that just scratches the ground


def ritual_activate():
    """draws a circle on the ground with the point of the blade, plants the scythe in the middle (1.82 s: the form changes), the power throws his head back, he straightens into the ritual stance"""
    T = 3.; t = ts(T); hit_ = 1.82; YR_ = lambda v: v + v3(0, 360, 0); ps = keys(t, [(0, -16), (.24, -50), (.38, -48), (.56, 10), (.92, 185), (1.20, 322), (1.38, 368), (1.52, 372), (1.70, 350), (hit_, 344), (2.4, 350), (T, 354)]); sy = keys(t, [(0, SP0[1]), (.24, -14), (.5, -8), (1.3, -8), (1.5, 2), (hit_, 2), (2.4, 6), (T, RI['spine'][1])]); K = lambda *a: keys(t, list(a)); z = 0 * t
    c = rbase(t); c['pos'] = K((0, HIP0), (.24, (-.045, .06, -.12)), (.42, (.0, -.02, -.185)), (1.30, (.0, -.02, -.185)), (1.52, (-.005, -.01, -.09)), (1.68, (-.01, -.015, .000)), (1.76, (-.01, -.02, -.04)), (hit_, (-.015, -.045, -.16)), (1.94, (-.015, -.05, -.205)), (2.10, (-.015, -.03, -.16)), (2.38, (-.01, .02, -.030)), (2.62, (-.01, .01, -.016)), (T, RI['pos'])); c['hips'] = np.stack([K((0, HROT0[0]), (.24, 3), (.45, 8), (1.3, 7), (1.68, -4), (hit_, 9), (1.95, 12), (2.38, -6), (T, RI['hips'][0])), ps - sy, K((0, HROT0[2]), (.3, 4), (.6, -3), (1.3, -3), (1.7, 0), (T, RI['hips'][2]))], 1)
    c['spine'] = np.stack([K((0, SP0[0]), (.24, 2), (.45, 14), (1.3, 13), (1.68, -13), (hit_, 20), (1.94, 27), (2.12, 14), (2.38, -21), (2.60, -18), (T, RI['spine'][0])), sy, K((0, SP0[2]), (.3, -6), (.6, 4), (1.3, 4), (1.7, 0), (T, RI['spine'][2]))], 1); c['look'] = K((0, LOOK0), (.3, (8, -4, 0)), (.5, (14, 0, 0)), (1.3, (10, 0, 0)), (1.66, (-10, 0, 0)), (hit_, (14, 0, 0)), (1.96, (26, 0, 0)), (2.14, (8, 0, -2)), (2.40, (-33, 0, 2)), (2.62, (-27, 2, 4)), (T, RI['look'])); c['gaze'] = K((0, 1), (.40, 1), (.52, .1), (1.24, .1), (1.48, 1), (T, 1))
    fw = radial(ps); wd = radial(ps - 80., -9.); bd = nrm(v3(0, 0, -.66) + radial(ps - 170.) * .75); R1 = frame_(wd, bd); X1 = c['pos'] * (1, 1, 0) + fw * .345 + wd * .43; X1[:, 2] = gz(R1) + .30 * smooth(.42, .30, t) + .5 * smooth(1.36, 1.5, t); k = smooth(.22, .40, t) * smooth(1.60, 1.40, t); i0, i1 = [int(round(a * FPS)) for a in (.40, 1.40)]
    q = [(0, RI0), (.12, frame_((-.12, .80, .58), (-.45, -.55, .70))), (.26, frame_((-.72, .62, .30), (-.40, -.50, -.60))), (.40, R1[i0]), (1.40, R1[i1]), (1.54, frame_((-.72, -.12, .68), (-.55, -.45, -.62))), (1.68, frame_((-.10, .06, 1.), (-.62, -.78, 0))), (hit_, RIR), (T, RIR)]; c['wr'] = qkeys(t, q); c['wx'] = K((0, (-.20, .02, 1.50)), (.12, (-.29, .07, 1.47)), (.26, (-.52, .11, 1.24)), (.40, X1[i0]), (1.40, X1[i1]), (1.54, (-.50, -.56, 1.24)), (1.68, (-.41, -.30, 1.42)), (hit_, RIX), (T, RIX)); c['fly'] = (X1, R1, k)
    s_ = (np.sin((t - hit_) * 80) * np.exp(-np.maximum(t - hit_, 0) * 11) * (t > hit_))[:, None]; c['wr'] = rot((1., 0, 0), np.radians(1.8 * s_[:, 0])) @ c['wr']; c['carry'] = K((0, 1), (.03, 1), (.16, 0), (T, 0))
    c['right'] = dict(z=K((0, CARRY_H), (.05, CARRY_H), (.26, -.24), (1.36, -.24), (1.62, .06), (1.9, .08), (2.3, RIZ), (T, RIZ)), grip=1., pole=K((0, (-.15, .1, -.2)), (1.5, (-.15, .1, -.2)), (2., RIP_), (T, RIP_))); c['left'] = dict(lr(t, [(0, HANGL, FDL, PLL, REL), (.20, (.26, -.32, 1.16), (-.4, -.8, -.1), (-.5, .2, -.8), OPEN), (1.46, (.22, -.36, 1.14), (.0, -.95, .0), (-.6, .0, -.7), REL), (1.66, (.37, -.22, 1.60), (.1, -.45, .88), (-.75, -.5, -.2), FIST), (1.74, (.36, -.30, 1.52), (.05, -.75, .6), (-.8, -.2, -.3), FIST), (1.84, (.35, -.32, 1.10), (.05, -.90, -.40), (-.9, .1, .1), FIST), (1.96, (.36, -.28, 1.08), (.1, -.85, -.45), (-.9, .1, .1), FIST), (2.12, (.48, -.26, 1.02), (.6, -.6, -.5), (.1, -.75, .5), (8, 11, 15, 19)), (2.38, (.62, -.03, 1.24), (.88, -.30, .20), (.1, -.62, .75), OPEN), (2.62, (.56, -.20, 1.34), (.62, -.66, .36), (.0, -.3, .95), (5, 8, 12, 16)), (T,)]), grip=K((0, 0), (.16, 0), (.34, 1), (1.36, 1), (1.47, 0), (T, 0)), z=K((0, -.62), (T, -.62))); c['master'] = 'None'
    c['chain'] = K((0, 1.22), (.08, 1.18), (.36, .86), (1.36, .90), (1.62, 1.62), (hit_, 1.7), (T, 1.95)); c['wind'] = np.stack([z, z, K((0, 0), (hit_ - .02, 0), (hit_ + .10, 6.5), (2.35, 5.4), (T, .9))], 1)
    WL = v3(.150, -.300, 0); ft = Feet(PN, t, dict(Left=(ST_L, YL), Right=(ST_R, YR))); ft.step('Left', .20, .36, ankle=WL, yaw=8, lift=.05); ft.pivot('Right', .28, .46, -20, 16); ft.pivot('Left', .46, .92, 135, 14); ft.step('Right', .44, .92, ankle=(.02, -.235, 0), yaw=172, lift=.09, land=12); ft.pivot('Right', .94, 1.36, 318, 14); ft.step('Left', .94, 1.36, ankle=(.135, -.200, 0), yaw=368, lift=.09, land=8); ft.step('Right', 1.38, 1.54, ankle=(-.150, .130, 0), yaw=324, lift=.05, land=12); ft.heel('Left', (1.52, 0), (1.66, 22), (1.76, 20), (hit_, 0)); ft.heel('Right', (1.56, 0), (1.66, 22), (1.76, 20), (hit_, 0)); ft.step('Left', 2.46, 2.62, ankle=RIF['Left'][0], yaw=370, lift=.03, off=12, land=-3); ft.step('Right', 2.66, 2.82, ankle=RIF['Right'][0], yaw=326, lift=.03, off=12, land=4); c['feet'] = ft.out(); c.ft = ft; return t, c, False


def ritual_tech_1():
    """the binding: the left hand strikes forward, takes hold of something unseen, closes and tears it back"""
    T = 1.6; t = ts(T); sh_ = (np.sin(t * 70) * smooth(.36, .44, t) * smooth(.66, .58, t))[:, None]
    c = rbase(t, pos=[(0, None), (.22, (.0, .055, -.075)), (.35, (.015, -.105, -.135)), (.60, (.015, -.110, -.140)), (.66, (.01, -.10, -.150)), (.80, (-.02, .030, -.150)), (1.0, (-.02, .022, -.140)), (1.34, (-.01, .008, -.032)), (T, None)], hips=[(0, None), (.22, (-2, 6, 2)), (.35, (9, -36, 0)), (.60, (9, -37, 0)), (.80, (-3, 4, 0)), (1.0, (-2, 3, 0)), (1.34, (-1, -12, 1)), (T, None)], spine=[(0, None), (.23, (-9, 24, 3)), (.36, (12, -16, -3)), (.60, (12, -17, -3)), (.67, (14, -18, -3)), (.81, (-6, 20, 3)), (1.0, (-4, 19, 2)), (1.34, (-5, 9, -2)), (T, None)], look=[(0, None), (.22, (2, 0, 0)), (.36, (5, 0, 0)), (.66, (9, 0, 0)), (.82, (-2, 4, 0)), (1.1, (-1, 2, 3)), (T, None)])
    c['left'] = lr(t, [(0,), (.22, (.42, -.12, 1.52), (-.05, -.55, .85), (.0, -.9, -.4), (40, 44, 48, 52)), (.35, (.545, -.330, 1.44), (.72, -.69, .10), (.0, -.15, -1), OPEN), (.56, (.555, -.335, 1.44), (.72, -.69, .10), (.0, -.15, -1), (9, 12, 16, 20)), (.66, (.535, -.310, 1.41), (.72, -.69, .0), (-.75, -.25, .60), FIST), (.80, (.36, .02, 1.13), (.18, -.95, .20), (-.35, .10, .95), FIST), (1.02, (.36, .0, 1.13), (.18, -.95, .20), (-.35, .10, .95), FIST), (1.36, (.37, -.30, 1.27), None, None, RIC), (T,)]); c['left']['spread'] = keys(t, [(0, 7), (.35, 12), (.58, 12), (.7, 3), (T, 7)]); c['left']['at'] = c['left']['at'] + sh_ * v3(.003, .002, .004); c['wind'] = np.stack([0 * t, 1.6 * smooth(.3, .4, t) * smooth(.8, .6, t), .9 + 2.6 * smooth(.62, .72, t) * smooth(1.3, .9, t)], 1)
    c['right']['pole'] = keys(t, [(0, RIP_), (.16, (-.7, .3, .2)), (.36, RIP_), (.62, RIP_), (.80, (-.9, .3, .5)), (1.02, (-.9, .3, .5)), (1.4, RIP_), (T, RIP_)]); c['right']['oblique'] = 42.; c['wr'] = rot((1., 0, 0), np.radians(keys(t, [(0, 0), (.22, -2), (.36, 5), (.62, 5), (.82, -4), (1.05, -3), (T, 0)]))) @ RIR; c['wx'] = RIB + c['wr'][..., 2] * STAND
    ft = Feet(PN, t, {k: v for k, v in RIF.items()}); ft.step('Left', .20, .34, ankle=(.150, -.400, 0), yaw=6, lift=.06, land=-10); ft.heel('Right', (.26, 0), (.36, 20), (.62, 22), (.78, 0)); ft.heel('Left', (.68, 0), (.80, -7), (.96, -5), (1.04, 0)); ft.step('Left', 1.08, 1.26, ankle=RIF['Left'][0], yaw=10, lift=.04, off=14, land=-4); c['feet'] = ft.out(); c.ft = ft; return t, c, False


def ritual_tech_2():
    """the judgement: the scythe leaves his hand, whirls above him, both arms come down and it strikes the ground before him; then it returns to the hand"""
    T = 2.8; t = ts(T); K = lambda *a: keys(t, list(a)); hit_ = 1.24; ca = 2.06; up = v3(0, 0, 1.); A0 = np.degrees(np.arctan2(RIBL[0], -RIBL[1]))
    # the whirl tips over into the stroke: its axis sinks from straight up to straight left while the scythe keeps turning, so the last half round is the blow itself
    om = K((0, 0), (.20, 0), (.50, 420), (.72, 1500), (.92, 2200), (1.05, 1500), (1.12, 1450), (hit_, 2500), (T, 2500)) * (t <= hit_); ph = np.concatenate([[0], np.cumsum(.5 * (om[1:] + om[:-1]))]) / FPS; jh = int(round(hit_ * FPS)); pf = 107.44 - A0; pf += 360 * np.round((ph[jh] - pf) / 360); ph = np.where(np.arange(len(t)) < jh, ph * (1 + (pf / ph[jh] - 1) * smooth(.4, 1., t)), pf)
    tip = smooth(.90, 1.13, t); el = np.radians(83 * smooth(.28, .62, t) + 7 * tip); w1 = nrm(RIW * np.cos(el)[:, None] + radial(ph + A0 - 90) * np.sin(el)[:, None]); R1 = rot((0, 1., 0), np.pi / 2 * tip) @ frame_(w1, radial(ph + A0)); X1 = K((0, RIX), (.15, RIX), (.22, RIX + v3(.01, -.03, .08)), (.46, (-.28, -.46, 2.02)), (.70, (-.04, -.58, 2.52)), (.94, (.0, -.60, 2.72)), (1.05, (.0, -.68, 2.80)), (T, (.0, -.68, 2.80)))
    q2 = frame_((0, -.955, -.30), (0, .30, -.955)); jb = int(round(1.05 * FPS)); Xh = v3(0, -1.72, .0); Xh[2] = -.13 - (WPTS @ q2[2]).min(); up_ = frame_((0, .20, .98), (0, -.98, .20)); c = rbase(t); s_ = np.sin((t - hit_) * 66) * np.exp(-np.maximum(t - hit_, 0) * 12) * (t > hit_)
    R2 = qkeys(t, [(0, q2), (hit_, q2), (1.62, q2), (1.74, frame_((-.10, -.74, .66), (-.10, -.66, -.74))), (1.90, frame_((-.10, .05, 1), (-.40, -.92, 0))), (ca, RIR), (T, RIR)]); R2 = rot((1., 0, 0), np.radians(2.6 * s_)) @ R2; X2 = K((0, X1[jb]), (1.05, X1[jb]), (1.13, (.0, -.78, 2.76)), (1.19, (.0, -1.22, 1.90)), (hit_, Xh), (1.60, Xh), (1.74, (-.16, -1.20, 1.42)), (1.90, (-.38, -.55, 1.62)), (ca, RIX + v3(0, 0, .20)), (2.18, RIX + v3(0, 0, .16)), (2.27, RIX), (T, RIX)); h = smooth(1.05, 1.10, t); c['wx'] = X1 * (1 - h)[:, None] + X2 * h[:, None]; c['wr'] = np.where((np.arange(len(t)) < jh)[:, None, None], R1, R2)
    c['pos'] = K((0, RI['pos']), (.16, (-.01, .0, -.075)), (.44, (-.01, .01, -.010)), (.95, (.0, .012, .012)), (1.08, (.0, .012, .008)), (1.18, (.0, -.05, -.10)), (1.28, (.0, -.09, -.235)), (1.42, (.0, -.09, -.245)), (1.62, (.0, -.07, -.19)), (1.90, (-.01, -.02, -.07)), (ca, (-.01, .0, -.045)), (2.29, (-.015, -.01, -.085)), (2.5, (-.01, .0, -.03)), (T, RI['pos'])); c['hips'] = K((0, RI['hips']), (.44, (-6, -8, 0)), (1.05, (-9, -4, 0)), (1.18, (6, -4, 0)), (1.28, (18, -4, 0)), (1.44, (18, -4, 0)), (1.66, (9, -8, 0)), (ca, (0, -16, 1)), (2.3, (2, -15, 1)), (T, RI['hips'])); c['spine'] = K((0, RI['spine']), (.18, (4, 5, -2)), (.46, (-14, 4, 0)), (1.05, (-22, 0, 0)), (1.18, (10, 0, 0)), (1.28, (30, 0, 0)), (1.44, (30, 0, 0)), (1.66, (13, -4, 0)), (ca, (-3, -2, -2)), (2.3, (4, 4, -2)), (T, RI['spine'])); c['look'] = K((0, RI['look']), (.2, (0, 0, 0)), (.46, (-26, 0, 0)), (1.05, (-30, 0, 0)), (1.20, (0, 0, 0)), (1.30, (12, 0, 0)), (1.6, (6, 0, 0)), (ca, (-2, -8, 0)), (T, RI['look']))
    cu = t * 0; ci = lambda a: np.stack([.055 * np.cos(np.radians(ph + a)), .045 * np.sin(np.radians(ph + a)), 0 * t], 1) * (smooth(.4, .6, t) * smooth(1.06, .94, t))[:, None]; D_ = (30., 34., 38., 44.)
    c['right'] = dict(lr(t, [(0,), (.20, (-.36, -.34, 1.34), (-.2, -.9, .3), (0, .1, 1), OPEN), (.46, (-.44, -.24, 1.62), (-.35, -.55, .72), (.1, .3, .95), OPEN), (.92, (-.40, -.20, 1.74), (-.30, -.42, .85), (.1, .3, .95), D_), (1.06, (-.29, -.20, 1.88), (-.1, -.25, .95), (.2, -.9, .2), FIST), (1.18, (-.28, -.42, 1.54), (-.05, -.95, .1), (.2, 0, -1), FIST), (1.27, (-.33, -.36, 1.10), (-.15, -.80, -.55), (.1, .3, -.9), (62, 66, 70, 72)), (1.46, (-.34, -.36, 1.10), (-.15, -.80, -.55), (.1, .3, -.9), OPEN), (1.70, (-.46, -.36, 1.42), (-.35, -.90, .25), (.25, -.3, .9), OPEN), (1.94, (-.44, -.28, 1.36), (-.35, -.90, .1), (.85, -.2, .2), OPEN), (ca, (-.42, -.26, 1.34), (-.4, -.85, 0), (.85, -.2, .1), FIST), (T,)], -1), z=K((0, RIZ), (.3, RIZ), (.6, .02), (1.7, .02), (T, RIZ)), grip=K((0, 1), (.13, 1), (.21, 0), (ca - .09, 0), (ca, 1), (T, 1)), pole=RIP_)
    c['right']['z'] = K((0, RIZ), (.3, RIZ), (.6, .02), (ca + .02, .02), (2.5, RIZ), (T, RIZ))
    c['left'] = lr(t, [(0,), (.20, (.35, -.35, 1.26), None, None, RIC), (.46, (.44, -.24, 1.62), (.35, -.55, .72), (-.1, .3, .95), OPEN), (.92, (.40, -.20, 1.74), (.30, -.42, .85), (-.1, .3, .95), D_), (1.06, (.29, -.20, 1.88), (.1, -.25, .95), (-.2, -.9, .2), FIST), (1.18, (.28, -.42, 1.54), (.05, -.95, .1), (-.2, 0, -1), FIST), (1.27, (.33, -.36, 1.10), (.15, -.80, -.55), (-.1, .3, -.9), (62, 66, 70, 72)), (1.46, (.34, -.36, 1.10), (.15, -.80, -.55), (-.1, .3, -.9), OPEN), (1.80, (.40, -.26, 1.16), (.3, -.85, -.1), (-.5, .2, .4), REL), (2.35, (.37, -.34, 1.27)), (T,)]); c['right']['at'] = c['right']['at'] + ci(0); c['left']['at'] = c['left']['at'] + ci(180)
    c['chain'] = K((0, 1.95), (.3, 1.95), (.6, 2.0), (1.1, 2.1), (hit_, 2.2), (1.7, 2.1), (T, 1.95)); c['wind'] = np.stack([0 * t, 0 * t, K((0, .9), (.4, 4), (1.0, 5.), (1.18, 0), (1.27, 6), (1.6, 2), (T, .9))], 1); ft = Feet(PN, t, {k: v for k, v in RIF.items()})
    ft.heel('Left', (.24, 0), (.48, 18), (1.06, 27), (1.20, 0)); ft.heel('Right', (.24, 0), (.48, 18), (1.04, 27)); ft.step('Left', 1.08, 1.23, ankle=(.165, -.300, 0), yaw=8, lift=.05, off=24, land=4); ft.heel('Right', (1.12, 26), (1.28, 34), (1.5, 30), (1.74, 0)); ft.step('Left', 1.80, 1.98, ankle=RIF['Left'][0], yaw=10, lift=.04, off=14, land=-4); c['feet'] = ft.out(); c.ft = ft; return t, c, False


def ritual_end():
    """closes the hand, the power goes out (0.30 s: the form changes back), he throws the scythe up along his palm and lays it on the shoulder"""
    T = 1.2; t = ts(T); K = lambda *a: keys(t, list(a)); c = rbase(t); c['fit'] = K((0, 0), (.3, 0), (.5, 1), (T, 1)); c['master'] = 'None'
    c['pos'] = K((0, RI['pos']), (.16, (-.01, .01, -.075)), (.30, (-.02, .0, -.105)), (.44, (-.02, .0, -.030)), (.66, (-.025, .02, -.030)), (.80, (-.03, .025, -.075)), (T, HIP0)); c['hips'] = K((0, RI['hips']), (.28, (3, -18, 2)), (.5, (-2, -26, 3)), (.8, (1, -26, 4)), (T, HROT0)); c['spine'] = K((0, RI['spine']), (.28, (10, -4, -3)), (.46, (-4, -4, -6)), (.80, (4, 4, -7)), (T, SP0)); c['look'] = K((0, RI['look']), (.22, (12, 0, 2)), (.5, (-3, -5, 0)), (.8, (3, 0, 2)), (T, LOOK0))
    c['wr'] = qkeys(t, [(0, RIR), (.16, RIR), (.30, frame_((-.10, .0, 1), (-.45, -.89, 0))), (.46, frame_((-.20, .22, .95), (-.05, -.98, .2))), (.64, frame_((-.16, .58, .80), (.55, -.62, .56))), (.82, RI0), (T, RI0)]); c['wx'] = K((0, RIX), (.17, RIX), (.32, (-.42, -.24, 1.32)), (.46, (-.37, -.18, 1.74)), (.62, (-.30, -.02, 1.76)), (.80, (-.23, .12, 1.56)), (T, (-.22, .15, 1.50))); c['carry'] = K((0, 0), (.58, 0), (.86, 1), (T, 1)); c['solid'] = K((0, 0), (.4, 0), (.6, 1), (T, 1)); c['wc'] = 0.
    c['right'] = dict(z=K((0, RIZ), (.28, RIZ - .02), (.48, -.42), (.70, CARRY_H), (T, CARRY_H)), grip=1., pole=K((0, RIP_), (.7, (-.15, .1, -.2)), (T, (-.15, .1, -.2))), tight=K((0, 1), (.27, 1), (.34, .72), (.46, .72), (.56, 1), (T, 1))); c['left'] = lr(t, [(0,), (.14, (.35, -.35, 1.32), None, None, OPEN), (.26, (.31, -.33, 1.26), (.1, -.9, .1), (-.5, .2, .8), FIST), (.40, (.33, -.24, 1.12), (.05, -.7, -.7), (-.9, .1, .3), FIST), (.72, (.31, -.08, .995), FDL, PLL, REL), (T, HANGL, FDL, PLL, REL)]); c['left']['spread'] = K((0, 7), (.3, 3), (T, 3)); c['chain'] = K((0, 1.95), (.3, 1.7), (.8, 1.25), (T, 1.22)); c['wind'] = np.stack([0 * t, 0 * t, K((0, .9), (.2, .9), (.4, -2.), (.8, 0), (T, 0))], 1)
    ft = Feet(PN, t, {k: v for k, v in RIF.items()}); ft.step('Right', .36, .52, ankle=ST_R, yaw=YR, lift=.04, off=16, land=5); ft.step('Left', .60, .76, ankle=ST_L, yaw=YL, lift=.03, off=12, land=-4); c['feet'] = ft.out(); c.ft = ft; return t, c, False


# ---------------------------------------------------------------- the end
def _idle_hand():
    """wrist, fingers and palm of the hanging left hand in the world, frame 0 of Idle"""
    t = np.zeros(1); S = Solve(SK, t); c = Ctl(pos=HIP0, hips=HROT0, spine=SP0, look=LOOK0); PN.body(S, c); U = S.D[0, IX['UpperChest']]; return S.X[0, IX['UpperChest']] + U @ (HANGL - RP('UpperChest')), U @ FDL, U @ PLL


FALL_D = nrm(v3(-.80, -.60, 0)); FALL_B = nrm(v3(.60, -.80, 0)); DB = v3(-.27, -.70, 0)


def death():
    """struck, he props himself on the scythe, the knees give way, a last breath on his knees, then he falls forward and the scythe tips over beside him"""
    T = 2.9; t = ts(T); K = lambda *a: keys(t, list(a)); z = 0 * t; aL, aF, aP = _idle_hand(); end_ = v3(.085, -.700, -.842)
    c = Ctl(fit=0, master='None', chain=K((0, 1.22), (.5, 1.6), (1.4, 1.6), (2.0, 2.0), (T, 2.0)), wc=0., air=K((0, 1), (2.0, 1), (2.4, 0), (T, 0)))
    c['pos'] = K((0, HIP0), (.07, (-.02, .085, -.07)), (.20, (-.03, .06, -.13)), (.42, (-.03, -.09, -.17)), (.62, (-.03, -.17, -.26)), (.86, (-.02, -.215, -.455)), (.94, (-.02, -.215, -.475)), (1.06, (-.02, -.21, -.462)), (1.34, (-.02, -.205, -.462)), (1.50, (-.02, -.225, -.468)), (1.70, (.015, -.330, -.500)), (1.86, (.055, -.530, -.610)), (1.97, (.080, -.665, -.780)), (2.04, end_), (2.12, end_ + v3(0, -.004, .010)), (2.24, end_), (T, end_))
    c['hips'] = K((0, HROT0), (.07, (-10, -34, 5)), (.20, (2, -30, 0)), (.42, (16, -20, -3)), (.66, (18, -16, 0)), (.88, (14, -12, 0)), (.98, (17, -12, 0)), (1.34, (13, -10, 0)), (1.50, (14, -4, 0)), (1.70, (26, 3, 1)), (1.86, (52, 7, 2)), (1.98, (80, 9, 3)), (2.04, (88, 9, 3)), (2.12, (87, 9, 3)), (2.24, (88, 9, 3)), (T, (88, 9, 3)))
    c['spine'] = K((0, SP0), (.065, (-26, -4, 5)), (.20, (10, 6, -4)), (.42, (30, 2, 0)), (.66, (32, 4, 0)), (.90, (38, 2, 0)), (1.10, (26, 0, 0)), (1.36, (18, 2, -2)), (1.52, (26, 4, 0)), (1.72, (30, 6, 0)), (1.90, (14, 8, 0)), (2.03, (-3, 8, 0)), (2.10, (-6, 8, 0)), (2.22, (-2, 8, 0)), (T, (-2, 8, 0)))
    c['look'] = K((0, LOOK0), (.045, (10, 4, 0)), (.11, (-24, -14, 8)), (.24, (18, 0, 0)), (.46, (30, 0, 0)), (.90, (46, 0, 4)), (1.12, (20, 0, 2)), (1.34, (4, 0, 4)), (1.52, (26, 0, 6)), (1.8, (40, 10, 0)), (T, (40, 10, 0))); c['gaze'] = K((0, 1), (1.52, 1), (1.92, 0), (T, 0)); c['head'] = K((0, (0, 0, 0)), (1.5, (0, 0, 0)), (1.92, (-16, 34, 0)), (2.04, (-6, 62, 0)), (2.12, (-9, 64, 0)), (2.24, (-6, 66, 0)), (T, (-6, 66, 0)))
    th = K((0, 6), (1.30, 6)); u = np.maximum(t - 1.30, 0) / .235; th = np.minimum(7 * np.cosh(u), 90.); tl = t[np.argmax(th >= 90)]; bo = lambda a, w_, h_: h_ * np.clip(1 - ((t - a - w_ / 2) / (w_ / 2)) ** 2, 0, 1); th = th - bo(tl, .14, 4.) - bo(tl + .14, .08, 1.2); w = nrm(v3(0, 0, 1.) * np.cos(np.radians(th))[:, None] + FALL_D * np.sin(np.radians(th))[:, None]); R1 = frame_(w, FALL_B); zf = STAND * np.cos(np.radians(th)) + .045 * np.sin(np.radians(th)); X1 = DB + FALL_D * (STAND * np.sin(np.radians(th)))[:, None]; X1[:, 2] = zf; j = int(round(.44 * FPS))
    c['wr'] = R1 @ partial(T_(R1) @ qkeys(t, [(0, RI0), (.14, frame_((-.20, .66, .72), (-.30, -.62, .72))), (.28, frame_((-.16, .05, .98), (.30, -.95, .10))), (.44, R1[j]), (T, R1[j])]), smooth(.46, .42, t)); c['wx'] = K((0, (-.20, .02, 1.50)), (.14, (-.26, -.06, 1.46)), (.28, (-.30, -.46, 1.36)), (.44, X1[j]), (T, X1[j])) * smooth(.46, .42, t)[:, None] + X1 * smooth(.42, .46, t)[:, None]; c['carry'] = K((0, 1), (.05, 1), (.20, 0), (T, 0)); q_ = (np.sin((t - .45) * 75) * np.exp(-np.maximum(t - .45, 0) * 14) * (t > .45)); c['wr'] = rot((1., 0, 0), np.radians(1.2 * q_)) @ c['wr']
    c['right'] = dict(sp='world', at=K((0, (-.3, -.7, 1.0)), (1.36, (-.30, -.74, .80)), (1.50, (-.26, -.80, .62)), (1.70, (-.18, -.98, .34)), (1.94, (-.15, -1.24, .085)), (2.04, (-.16, -1.38, .062)), (T, (-.16, -1.38, .062))), fd=K((0, (-.1, -.9, -.4)), (1.6, (-.1, -.8, -.6)), (1.94, (-.2, -.97, .02)), (T, (-.25, -.97, .04))), pl=K((0, (.6, 0, -.8)), (1.7, (.3, 0, -.95)), (2.0, (0, 0, -1)), (T, (0, .02, -1))), curl=K((0, FIST), (1.42, (40, 44, 48, 50)), (1.7, REL), (2.04, (4, 5, 6, 8)), (2.5, (11, 13, 15, 18)), (T, (11, 13, 15, 18))), grip=K((0, 1), (1.36, 1), (1.47, 0), (T, 0)), z=K((0, CARRY_H), (.07, CARRY_H), (.30, .02), (.50, .10), (.90, -.16), (1.36, -.22), (T, -.22)), pole=K((0, (-.15, .1, -.2)), (.9, (-.6, .4, .2)), (1.4, (-.6, .4, .2)), (1.9, (-1.2, -.5, .3)), (2.02, (-1.2, -.62, .2)), (T, (-1.2, -.62, .2))))
    c['left'] = dict(sp='world', at=K((0, aL), (.05, aL + v3(.02, -.04, .03)), (.13, (.40, -.40, 1.16)), (.30, (.10, -.60, 1.10)), (1.24, (.06, -.72, .72)), (1.40, (.14, -.62, .52)), (1.60, (.28, -.70, .36)), (1.80, (.44, -.92, .15)), (1.92, (.50, -1.14, .080)), (2.04, (.52, -1.26, .078)), (T, (.52, -1.26, .078))), fd=K((0, aF), (.13, (.3, -.9, .1)), (.30, (-.4, -.8, 0)), (1.3, (.1, -.7, -.7)), (1.8, (.1, -.80, -.55)), (1.94, (.12, -.98, .0)), (T, (.16, -.98, .04))), pl=K((0, aP), (.13, (-.4, 0, -.9)), (1.3, (-.6, 0, -.7)), (1.8, (0, .5, -.8)), (1.94, (0, 0, -1)), (T, (0, .02, -1))), curl=K((0, REL), (.13, OPEN), (1.3, REL), (1.8, OPEN), (2.1, (3, 4, 5, 7)), (2.55, (9, 11, 13, 16)), (T, (9, 11, 13, 16))), grip=K((0, 0), (.20, 0), (.40, 1), (1.16, 1), (1.27, 0), (T, 0)), z=K((0, -.24), (.50, -.16), (.90, -.42), (T, -.44)), pole=K((0, (0, 0, 0)), (1.6, (0, 0, 0)), (1.9, (1.2, -.5, -.6)), (2.02, (1.2, -.30, -1.2)), (T, (1.2, -.30, -1.2))))
    ft = Feet(PN, t, dict(Left=(ST_L, YL), Right=(ST_R, YR))); o = lambda x, y, yaw, sd: v3(x, y, 0); ft.step('Right', .05, .19, ankle=(-.150, .345, 0), yaw=-26, lift=.05, off=16, land=20); ft.step('Left', .24, .46, ankle=(.140, .345, 0), yaw=8, lift=.07, off=30, land=34); f = ft.out()
    for sd, m, a0, y0 in (('Left', 1, .345, 8.), ('Right', -1, .345, -26.)):
        q = f[sd]; k = smooth(.50, .88, t); y1 = K((0, 0), (.50, 0), (.88, 1), (T, 1)); q['yaw'] = q['yaw'] * (1 - k) + k * m * 7.; e = K((0, a0), (.50, a0), (.90, .365), (1.60, .365), (1.96, .650), (2.04, .655), (T, .655)); q['at'] = np.stack([q['at'][:, 0] * (1 - k) + k * m * .135, np.where(t < .50, q['at'][:, 1], e), q['at'][:, 2] + .085 * np.sin(np.pi * np.clip((t - 1.62) / .42, 0, 1)) + .036 * smooth(1.62, 1.95, t)], 1); q['pitch'] = np.where(t < .5, q['pitch'], K((.5, 34 if m > 0 else 12), (.72, 60), (.90, 74), (1.62, 74), (1.98, 0), (T, 0))); q['tip'] = K((0, 0), (1.62, 0), (2.0, 137), (T, 139)); q['toe'] = K((0, 0), (1.62, 0), (1.98, 0), (T, 0)); q['knee'] = K((0, 0), (T, 0)); q['low'] = K((0, 0), (.55, 0), (.90, 30), (1.60, 35), (1.90, 20), (2.04, 90), (T, 90))
    c['feet'] = f; c['chest'] = v3(0, 0, 0); c['kneel'] = True
    c['drape'] = dict(grip=.25, still=K((0, 0), (1.95, 0), (2.15, 3), (2.5, 9), (T, 12)), rise=K((0, 0), (1.95, 0), (2.10, 14), (T, 30)), loose=K((0, 1), (1.9, 1), (2.3, 4), (T, 4)), hang=K((0, .55), (1.8, .55), (2.1, .95), (T, .95)))      # fallen cloth and hair lie down and stay
    c['mane'] = dict(inner=9., limit=(60., 45., 40., 40., 40., 40.), grip=.2, still=K((0, 0), (1.95, 0), (2.10, 2), (2.6, 6), (T, 10)), rise=K((0, 0), (1.95, 0), (2.06, 60), (T, 90))); return t, c, False


# ---------------------------------------------------------------- parts of the long combo, and the way home after each of them
KIND = dict(wr='m', curl='c', **{k: 'v' for k in 'pos hips spine low chest look head eyes wind wx at fd pl pole clav'.split()})


def seq(k, v, F):
    """a track with one value per frame, whether it was constant or not"""
    v = np.asarray(v, float); sh = dict(m=(3, 3), c=(4,), v=(3,)).get(KIND.get(k), ()); return v if v.ndim > len(sh) else np.broadcast_to(v, (F,) + sh)


def join(a, b, i, n, flow=0):
    """controls a up to frame i, then b (n frames, b[0] is frame i)"""
    o = Ctl()
    for k in set(a) | set(b):
        if k in ('ft', 'master'): continue
        if isinstance(a.get(k, b.get(k)), dict): o[k] = join({'grip': 1., **a.get(k, {})} if k == 'right' else a.get(k, {}), {'grip': 1., **b.get(k, {})} if k == 'right' else b.get(k, {}), i, n, 0 if k == 'feet' else flow); continue
        if k in ('sp', 'fist'): o[k] = a[k]; continue
        d = dict(gaze=1., solid=1., dig=.03, stick=1., tight=1., thumb=np.nan, spread=3.); x, y = (d.get(k, 0.) if v is None else v for v in (a.get(k), b.get(k))); y = np.array(seq(k, y, n)); X = seq(k, x, i + 1)[:i]
        if flow and np.ndim(x) > 0 and len(x) > i + flow:                                             # the strike swings on for a few frames before the arms and the body turn back
            z = np.asarray(x)[i:i + flow]; u = np.arange(flow) / flow; w = u * u * (3 - 2 * u)
            if z.dtype.kind == 'f' and z.shape == y[:flow].shape and np.isfinite(z).all() and np.isfinite(y[:flow]).all(): y[:flow] = between_rot(z, y[:flow], w) if z.shape[1:] == (3, 3) else z + (y[:flow] - z) * w.reshape((-1,) + (1,) * (z.ndim - 1))
        o[k] = np.concatenate([X, y])
    return o


WAY = {1: [(.17, (.02, -.36, 1.24), frame_((.52, .56, .64), (.42, .30, -.85))), (.30, (-.12, -.32, 1.36), frame_((.12, .70, .70), (.60, -.60, .52)))], 2: [(.17, (-.30, -.32, 1.26), frame_((-.56, .56, .61), (-.10, -.75, .65)))], 3: [(.15, (-.06, -.34, 1.44), frame_((.12, .34, .93), (.55, -.80, .20)))], 4: [(.17, (.02, -.36, 1.24), frame_((.52, .56, .64), (.42, .30, -.85))), (.30, (-.12, -.32, 1.36), frame_((.12, .70, .70), (.60, -.60, .52)))]}; REC = .62


def recover(n):
    """after strike n: the scythe goes home to the shoulder, the feet step back into the stance"""
    t0, a, _ = combo(); i = int(round(C_END[n - 1] * FPS)); T = REC; t = ts(T); u = np.clip(t / T, 0, 1); q_ = {1: .06, 2: .045, 3: .012, 4: .06}[n]; t = np.minimum(t - q_ * (1 - np.exp(-t / q_)) + q_ * u * u * (3 - 2 * u), T); t[-1] = T; Y = 360. if n == 4 else 0.; g = lambda v: v[i]; q = lambda k, d, sc=1.: keys(t, [(0, g(a[k])), (T - .06, d), (T, d)]); f = a['feet']; hy = HROT0 + v3(0, Y, 0)
    c = Ctl(fit=1, chain=keys(t, [(0, .58), (.12, .62), (.28, .92), (.50, 1.20), (T, 1.22)]), wc=1., dig=.03, gaze=1., slide=.8, fist=1); c['pos'] = keys(t, [(0, g(a['pos'])), (.30, .35 * g(a['pos']) + .65 * HIP0 + v3(0, 0, -.015)), (T - .06, HIP0), (T, HIP0)]); c['hips'] = q('hips', hy); c['spine'] = keys(t, [(0, g(a['spine'])), (.28, .30 * g(a['spine']) + .70 * SP0 + v3(2, 0, -2)), (T - .06, SP0), (T, SP0)]); c['look'] = q('look', LOOK0)
    wp(t, c, [(0, tuple(g(a['wx'])), g(a['wr']))] + WAY[n] + [(.50, (-.165, -.27, 1.42), None), (T, (-.165, -.27, 1.42), None)], [(0, 0), (.24, 0), (.52, 1), (T, 1)]); c['wr'] = wkeys(t, [(0, g(a['wr']))] + [(k[0], k[2]) for k in WAY[n]] + [(.50, RI0), (T, RI0)]); zR, zL, gL = g(a['right']['z']), g(a['left']['z']), float(g(a['left']['grip'])); c['right'] = rh(t, [(0, zR), (.06, zR), (.42, CARRY_H), (T, CARRY_H)]); c['left'] = dict(lh(t, [(0, (.22, -.34, 1.18), (-.2, -.7, -.5), None, REL), (.16, (.24, -.32, 1.16), (-.1, -.7, -.6), None, REL), (.42, (.31, -.09, 1.01)), (T - .04,), (T,)]), grip=keys(t, [(0, gL), (.05, gL * gL), (.36 if gL > .99 else .12, 0), (T, 0)]), z=zL)
    at = lambda sd: (f[sd]['at'][i] * (1, 1, 0), float(f[sd]['yaw'][i])); ft = Feet(PN, t, {sd: at(sd) for sd in ('Left', 'Right')})
    for sd, a_, y_, (x0, x1) in (('Left', ST_L, YL + Y, (.08, .24) if n != 1 else (.24, .40)), ('Right', ST_R, YR + Y, (.27, .43) if n != 1 else (.06, .22))): p0 = float(f[sd]['pitch'][i]); ft.tr[sd]['p'] = [(0., p0)]; ft.heel(sd, (max(x0 - .08, .02), p0)); ft.step(sd, x0, x1, ankle=a_, yaw=y_, lift=.045, off=max(18., p0), land=-4 if sd == 'Left' else 5)
    c['feet'] = ft.out(); c = join(a, c, i, len(t), 8); c.ft = ft; c['lay'] = 1.; return ts((i + len(t) - 1) / FPS), c, False, (i, i + len(t) - 1)


class Part:
    """frames i..j of a longer solution"""
    def __init__(s, S, i, j):
        s.sk, s.F = S.sk, j - i + 1; s.t = np.arange(s.F) / FPS; s.D, s.X, s.S = S.D[i:j + 1], S.X[i:j + 1], S.S[i:j + 1]; s.weapon = tuple(a[i:j + 1] for a in S.weapon); s.log_chain = S.log_chain[i:j + 1]
    i, ws, local, skin, frame = Solve.i, Solve.ws, Solve.local, Solve.skin, Solve.frame


part = lambda n: (lambda: ('Combo_Full', 0 if n == 1 else C_END[n - 2], C_END[n - 1])); _CACHE = {}
CLIPS = dict(Idle=idle, Walk=walk, Run=run, Jump_Start=jump_start, Jump_Air=jump_air, Land=land, Dash_Forward=dash_forward, Dash_Back=dash_back, Dash_Left=lambda: dash_side(1), Dash_Right=lambda: dash_side(-1), Block_Start=block_start, Block_Loop=block_loop, Block_Hit=block_hit, Block_End=block_end, Hit=hit, Hit_Heavy=hit_heavy, Stun=stun, Combo_Full=combo, **{f'Combo_{n}': part(n) for n in range(1, 6)}, **{f'Combo_{n}_Recover': (lambda n=n: recover(n)) for n in range(1, 5)}, Scythe_Spin_Start=spin_start, Scythe_Spin=spin, Scythe_Spin_End=spin_end, Scythe_Throw=throw, Scythe_Away=away, Scythe_Catch=catch, Circle_Attack=circle, Ritual_Activate=ritual_activate, Ritual_Idle=ritual_idle, Ritual_Tech_1=ritual_tech_1, Ritual_Tech_2=ritual_tech_2, Ritual_End=ritual_end, Death=death)


GROUND = dict(Walk=(0, WALK_V, 0), Run=(0, RUN_V, 0))                                              # how the ground moves under him when he walks on the spot
AUDIT = dict(tool=('blade', 'pole', 'metal'), shaft=('Scythe', G.BUTT, G.TOP), arm=('arm_R', 'cuff', 'hand_L', 'hand_R', 'sleeve'), trunk=('torso', 'tank', 'coat'))
PAIRS = [(a, 'Idle') for a in 'Land Dash_Forward Dash_Back Dash_Left Dash_Right Block_End Hit Hit_Heavy Combo_5 Combo_Full Combo_1_Recover Combo_2_Recover Combo_3_Recover Combo_4_Recover Scythe_Spin_End Scythe_Catch Circle_Attack Ritual_End'.split()] + [('Jump_Start', 'Jump_Air'), ('Jump_Air', 'Land'), ('Block_Start', 'Block_Loop'), ('Block_Loop', 'Block_Hit'), ('Block_Hit', 'Block_Loop'), ('Block_Loop', 'Block_End'), ('Scythe_Spin_Start', 'Scythe_Spin'), ('Scythe_Spin', 'Scythe_Spin_End'), ('Scythe_Throw', 'Scythe_Away'), ('Scythe_Away', 'Scythe_Catch'), ('Ritual_Activate', 'Ritual_Idle'), ('Ritual_Idle', 'Ritual_Tech_1'), ('Ritual_Tech_1', 'Ritual_Idle'), ('Ritual_Idle', 'Ritual_Tech_2'), ('Ritual_Tech_2', 'Ritual_Idle'), ('Ritual_Idle', 'Ritual_End')] + [(f'Combo_{n}', f'Combo_{n + 1}') for n in range(1, 5)] + [(f'Combo_{n}', f'Combo_{n}_Recover') for n in range(1, 5)] + [('Idle', a) for a in 'Jump_Start Dash_Forward Dash_Back Dash_Left Dash_Right Block_Start Hit Hit_Heavy Combo_1 Combo_Full Scythe_Spin_Start Scythe_Throw Circle_Attack Ritual_Activate Death'.split()]


MEET = dict(Jump_Start=('Idle', 'Jump_Air'), Land=('Jump_Air', 'Idle'), Dash_Forward=('Idle', 'Idle'), Dash_Back=('Idle', 'Idle'), Dash_Left=('Idle', 'Idle'), Dash_Right=('Idle', 'Idle'), Block_Start=('Idle', 'Block_Loop'), Block_Hit=('Block_Loop', 'Block_Loop'), Block_End=('Block_Loop', 'Idle'), Hit=('Idle', 'Idle'), Hit_Heavy=('Idle', 'Idle'), Combo_Full=('Idle', 'Idle'), **{f'Combo_{n}_Recover': (('Combo_Full', C_END[n - 1]), 'Idle') for n in range(1, 5)}, Scythe_Spin_Start=('Idle', 'Scythe_Spin'), Scythe_Spin_End=('Scythe_Spin', 'Idle'), Scythe_Throw=('Idle', 'Scythe_Away'), Scythe_Catch=('Scythe_Away', 'Idle'), Circle_Attack=('Idle', 'Idle'), Ritual_Activate=('Idle', 'Ritual_Idle'), Ritual_Tech_1=('Ritual_Idle', 'Ritual_Idle'), Ritual_Tech_2=('Ritual_Idle', 'Ritual_Idle'), Ritual_End=('Ritual_Idle', 'Idle'), Death=('Idle', None))
SOFT = [i for i, q in enumerate(SK.names) if any(k in q for k in ('Hair', 'Bangs', 'Coat', 'Sash'))]


def hang(c, P, name, i=0):
    """the chain begins as the clip before leaves it and comes to rest as the next one finds it"""
    PN.goal = []
    if P is None: return
    a, b = MEET[name]; PN.goal = [PN.aims(SK, P[x], f, 'Scythe') for x, f in ((a, i), (b, -1)) if x is not None and x in P]
    if a is not None and P.get(('more', a)) is not None: c['chain0'] = (*P['more', a], i)
    if b is not None and P.get(('more', b)) is not None: c['chain1'] = P['more', b][1]
    c['ends'] = (P.get(a) if i == 0 else None, P.get(b))


# how hard the legs push the coat, found clip by clip with pushfit.py (how much of the cloth ends up in the legs, how evenly it moves)
BEND = (130., 60., 40., 34.)                                                                           # for knees raised high
COATSET = {**{k: dict(push=.03) for k in ('Run', 'Jump_Start', 'Dash_Forward', 'Block_End', 'Ritual_Activate')}, 'Land': dict(limit=BEND), 'Death': dict(floor=.045), 'Dash_Left': dict(push=.03, limit=BEND), 'Dash_Right': dict(push=.03, limit=(130., 80., 60., 50.)), **{k: dict(push=.04) for k in ('Dash_Back', 'Combo_4_Recover', 'Scythe_Spin_End', 'Circle_Attack')}, **{k: dict(push=.03, its=6) for k in ('Hit', 'Hit_Heavy', 'Combo_Full', 'Combo_2_Recover', 'Scythe_Throw', 'Ritual_Tech_2', 'Ritual_End')}}
COATSET.update({'Combo_Full': dict(push=.045, its=10), 'Ritual_Activate': dict(push=.06, its=10), 'Dash_Forward': dict(push=.045, its=10), **{k: dict(push=.03, its=10) for k in ('Dash_Back', 'Combo_3_Recover', 'Combo_4_Recover', 'Ritual_Tech_1', 'Jump_Start')}})
COATSET.update(__import__('json').loads(__import__('os').environ.get('COATSET', '{}')))


ASIDE = dict(Combo_Full=2, Combo_1_Recover=2)                                                      # the scythe itself passes close to the raised thigh


def _solved(name): t, c, loop = CLIPS[name]()[:3]; c['coat'], c['aside'] = COATSET.get(name, {}), ASIDE.get(name, 1); hang(c, POSES.d if name in MEET else None, name); S = solve(t, c, loop); return S if loop or name not in MEET else meet(S, *[None if k is None else POSES.d.get(k) for k in MEET[name]], slow=SOFT, rope_=CB)


# for the demo video and the documents: speed over the ground, moment the feet leave it, change of the form, size of the shadow map
SPEED = dict(Walk=WALK_V, Run=RUN_V); LEAVE = dict(Jump_Start=.22); SWITCH = dict(Ritual_Activate=(1.82, 'R'), Ritual_End=(.30, '')); SHADOW = (2.35, (0, 0, .9))
POSES = Poses('out/rovan/poses.pkl', ['rovan_anim.py', 'rovan_rig.py', 'rovan_model.py', 'fighter.py', 'cloth.py', 'skel.py', 'cover.py', 'cover_rovan.npz'], ['Idle', 'Jump_Air', 'Block_Loop', 'Scythe_Spin', 'Scythe_Away', 'Ritual_Idle'] + [('Combo_Full', x) for x in C_END[:4]], _solved, lambda S, f: (S.log_chain[f - 1].copy(), S.log_chain[f].copy()))


def bake(name):
    q = CLIPS[name]()
    if isinstance(q[0], str):                                                                    # a part of a longer clip
        if q[0] not in _CACHE: _CACHE[q[0]] = bake(q[0])
        b = _CACHE[q[0]]; i, j = int(round(q[1] * FPS)), int(round(q[2] * FPS)); S = Part(b['S'], i, j); return dict(name=name, S=S, loop=False, t=S.t, c=b['c'], log={k: v[i:j + 1] for k, v in b['log'].items()})
    t, c, loop = q[:3]; c['coat'], c['aside'] = COATSET.get(name, {}), ASIDE.get(name, 1); P = POSES.load() if name in MEET else None; t0 = t; hang(c, P, name, q[3][0] if len(q) > 3 else 0); S = solve(t, c, loop); log = dict(PN.log)
    if len(q) > 3: i, j = q[3]; S = Part(S, i, j); log = {k: v[i:j + 1] for k, v in log.items()}; t = S.t
    if P is not None: a, b = MEET[name]; was = grips_of(S); meet(S, None if a is None else P[a], None if b is None else P[b], slow=SOFT, rope_=CB, far=2.); en = (a is not None, b is not None); tuck(S, en, c.get('mend', False), c.get('lay', 1.)); g = np.broadcast_to(np.asarray(c['left'].get('grip', 0.), float), (len(t0),)); nudge(S, en, g if len(g) == S.F else g[q[3][0]:q[3][1] + 1]); relink(S, was, en); i = IX['Scythe']; S.weapon = (S.X[:, i], S.D[:, i])
    for q in BANGSTOP: fence(S, *q)
    return dict(name=name, S=S, loop=loop, t=t, c=c, log=log)
