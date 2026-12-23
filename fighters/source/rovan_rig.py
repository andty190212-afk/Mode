"""skeleton and skin weights of Rovan: SkeletonProfileHumanoid for the body, extra chains for coat, hair and sash, scythe and chain on bones of their own"""
import numpy as np, pickle
from skel import *
import rovan_model as G, rovan_asm as A, human, profile as pf
from handrig import hand_weights, four, ss_
from sdf import catmull
JT = G.JT; TW = [.10, .24, .38, .53, .68, .84, 1.]                                             # joints of the long tail along its curve
COAT = [[f'Coat{chr(65 + i)}{c + 1}_{{}}' for c in range(len(p['ch']))] for i, p in enumerate(G.PANEL)]
NS = (3, 2)                                                                                     # bones of the two ends of the sash
SCYTHE = [f'Chain_{i + 1:02d}' for i in range(G.NCH)]


def humanoid(s, JT, TOE, J, eyes=None, eye_tail=.03):
    """bones and rest pose exactly as Godot's profile wants them"""
    s.add('Root', None, (0, 0, 0)); par = 'Root'
    for k in ('Hips', 'Spine', 'Chest', 'UpperChest', 'Neck', 'Head'): s.add(k, par, JT[k], pf.rest(k), None if k != 'Head' else JT[k] + v3(0, 0, .22)); par = k
    if eyes is not None:
        for sd, m in (('Left', 1), ('Right', -1)): e = eyes * (m, 1, 1); s.add(sd + 'Eye', 'Head', e, pf.rest(sd + 'Eye'), e - v3(0, eye_tail, 0))
    for sd, m in (('Left', 1), ('Right', -1)):
        q = lambda p: np.asarray(p, float) * (m, 1, 1); R = lambda k: pf.rest(sd + k)
        for k, p in (('Shoulder', 'UpperChest'), ('UpperArm', sd + 'Shoulder'), ('LowerArm', sd + 'UpperArm'), ('Hand', sd + 'LowerArm')): s.add(sd + k, p, q(JT[k]), R(k), q(J['Middle'][0]) if k == 'Hand' else None)
        for f, names in [('Thumb', ('Metacarpal', 'Proximal', 'Distal'))] + [(f, ('Proximal', 'Intermediate', 'Distal')) for f in human.FINGERS]:
            for k, n in enumerate(names): s.add(sd + f + n, sd + 'Hand' if k == 0 else sd + f + names[k - 1], q(J[f][k]), R(f + n), q(J[f][k + 1]))
    for sd, m in (('Left', 1), ('Right', -1)):
        q = lambda p: np.asarray(p, float) * (m, 1, 1); par = 'Hips'
        for k in ('UpperLeg', 'LowerLeg', 'Foot', 'Toes'): s.add(sd + k, par, q(JT[k]), pf.rest(sd + k), q(TOE) if k == 'Toes' else None); par = sd + k


def tube(s, par, names, P):
    """chain of bones along the points P"""
    for i, n in enumerate(names): s.add(n, par, P[i], tail=P[i + 1]); par = n


def skeleton():
    s = Skel(); J = human.hand_joints(G.WRI, G.HAND_L); humanoid(s, JT, G.TOE, J, G.EYE); C = catmull(G.TAIL, 401); tube(s, 'Head', [f'HairTail_{i + 1}' for i in range(len(TW) - 1)], [C[int(400 * t)] for t in TW])
    for sd, m in (('L', 1), ('R', -1)): tube(s, 'Head', [f'Bangs_{i + 1}_{sd}' for i in (0, 1)], [v3(m * .050, -.088, 1.800), v3(m * .072, -.094, 1.735), v3(m * .078, -.088, 1.655)])
    for i, p in enumerate(G.PANEL):
        for c in range(len(p['ch'])): tube(s, 'Hips', [COAT[i][c].format(k + 1) for k in range(p['K'])], G.panel_chain(i, c))
    for j in (0, 1): C = G.sash_curve(j, 61); n = NS[j]; tube(s, 'Hips', [f'Sash{"AB"[j]}_{k + 1}' for k in range(n)], [C[int(60 * k / n)] for k in range(n + 1)])
    s.add('Scythe', 'RightHand', G.SCY, C2G.T); s.add('ScytheTip', 'Scythe', G.SCY + G.BLADE[-1], C2G.T); s.add('ScytheRing', 'Scythe', G.SCY + v3(0, 0, G.BUTT - .0855), C2G.T)
    for i, (R, x) in enumerate(G.chain_frames()): s.add(SCYTHE[i], 'LeftLowerArm', x, np.stack([R[:, 0], R[:, 2], np.cross(R[:, 0], R[:, 2])], 1), x + R[:, 2] * G.SEG)
    return s.done()


def trunk(s, X, W=None):
    """share of the spine bones for points of the torso and everything worn on it"""
    ix = s.ix; z = X[:, 2] - .10 * np.clip(-X[:, 1], -.1, .1) * 0; W = np.zeros((len(X), s.n)) if W is None else W; a, b, c, n = ss_(1.005, 1.105, z), ss_(1.125, 1.245, z), ss_(1.245, 1.375, z), ss_(1.505, 1.585, z - .25 * np.clip(-X[:, 1] - .02, 0, .1)); n = n * ss_(.125, .070, np.abs(X[:, 0])); W[:, ix['Hips']] = 1 - a; W[:, ix['Spine']] = a * (1 - b); W[:, ix['Chest']] = a * b * (1 - c); W[:, ix['UpperChest']] = a * b * c * (1 - n); W[:, ix['Neck']] = a * b * c * n; return W


def shoulder(s, X, W, sd, m, lo=.120, hi=.262, z0=1.355, z1=1.445):
    """hands the outer part of the torso over to clavicle and arm"""
    x = X[:, 0] * m; v = ss_(z0, z1, X[:, 2] + .35 * np.clip(x - .16, 0, .1)); a = ss_(lo, hi, x) * v; c = ss_(.045, .150, x) * ss_(1.40, 1.47, X[:, 2]) * .55; q = np.maximum(a, 0); W *= (1 - np.maximum(q, c))[:, None]; W[:, s.ix[sd + 'Shoulder']] += np.maximum(c - q, 0) + q * (1 - ss_(0, .55, q)) * .8; W[:, s.ix[sd + 'UpperArm']] += q - q * (1 - ss_(0, .55, q)) * .8; return W


def arm_line(s, x, W, sd, z=None, wrist=.4):
    """arm tube: clavicle, upper arm, forearm, a little of the hand; x along the arm"""
    a, b, c = ss_(.120, .262, x), ss_(JT['LowerArm'][0] - .050, JT['LowerArm'][0] + .045, x), ss_(WR_ - .035, WR_ + .02, x) * wrist; q = (1 - ss_(0, .55, a)) * .8; ix = s.ix; W[:, ix[sd + 'Shoulder']] = (1 - a) * .55 + a * q; W[:, ix['UpperChest']] = (1 - a) * .45; W[:, ix[sd + 'UpperArm']] = a * (1 - q) * (1 - b); W[:, ix[sd + 'LowerArm']] = a * (1 - q) * b * (1 - c); W[:, ix[sd + 'Hand']] = a * (1 - q) * b * c; return W


WR_ = JT['Hand'][0]


def leg_line(s, X, W, seat=True):
    """trousers: hips, thighs, shins"""
    ix = s.ix; x, y, z = X.T; r = ss_(-.030, .030, x); a = ss_(.990, .815, z + .10 * np.clip(np.abs(x) - .10, 0, .1)); b = ss_(JT['LowerLeg'][2] + .060, JT['LowerLeg'][2] - .060, z); W[:, ix['Hips']] = 1 - a
    for sd, q in (('Left', r), ('Right', 1 - r)): W[:, ix[sd + 'UpperLeg']] = a * q * (1 - b); W[:, ix[sd + 'LowerLeg']] = a * q * b
    return W


def boot_line(s, X, W, sd):
    y, z = X[:, 1], X[:, 2]; q = z - .55 * np.clip(-y - .005, 0, .1); f = ss_(.165, .080, q); t = ss_(-.080, -.122, y) * ss_(.10, .07, z); ix = s.ix; W[:, ix[sd + 'LowerLeg']] = 1 - f; W[:, ix[sd + 'Foot']] = f * (1 - t); W[:, ix[sd + 'Toes']] = f * t; return W


def head_line(s, X, W):
    z = X[:, 2] + .38 * np.clip(-X[:, 1], -.02, .09); h = ss_(1.600, 1.668, z); c = ss_(1.555, 1.500, X[:, 2]); ix = s.ix; W[:, ix['Head']] = h; W[:, ix['Neck']] = (1 - h) * (1 - c); W[:, ix['UpperChest']] = (1 - h) * c; return W


def along(s, W, m, names, t, base):
    """t: 0..1 along a chain of bones, with soft joints; base = share kept by the parent"""
    n = len(names); u = t * n
    for k, b in enumerate(names): lo = 1. if k == 0 else ss_(k - .42, k + .42, u); hi = 0. if k == n - 1 else ss_(k + .58, k + 1.42, u); W[m, s.ix[b]] += (1 - base) * lo * (1 - hi)
    return W


def lining(M, W, m, mid, far=.020):
    """the inner side of a thin cloth moves exactly like the outer side above it, so that it never comes through. m: vertices of the cloth, mid(X): points inside the body, seen from there the outside looks away"""
    from scipy.spatial import cKDTree
    X = M['V'][m].astype(float); _, rep, inv = np.unique(np.round(X, 6), axis=0, return_index=True, return_inverse=True); inv = inv.ravel(); P = X[rep]; at = np.full(len(M['V']), -1); at[m] = inv; T = at[M['T']]; T = T[(T >= 0).all(1)]; fn = np.cross(P[T[:, 1]] - P[T[:, 0]], P[T[:, 2]] - P[T[:, 0]]); N = np.zeros_like(P)
    for k in range(3): np.add.at(N, T[:, k], fn)
    N = nrm(N + 1e-15); side = (nrm(P - mid(P)) * N).sum(1); out, tr = np.where(side > .05)[0], cKDTree(P); wo = W[m][rep]; wn = wo.copy(); to = cKDTree(P[out]); n = 0
    for i in np.where(side < -.05)[0]:
        q = [j for j in tr.query_ball_point(P[i], far) if N[j] @ N[i] < -.6 and (P[i] - P[j]) @ N[i] > .0005 and side[j] > .05]
        if not q: continue
        j = q[int(np.argmin([np.linalg.norm(np.cross(P[i] - P[k], N[i])) for k in q]))]; h = (P[i] - P[j]) @ N[i]; d, k = to.query(P[i] - N[i] * h, 5); g = 1 / (d + .0015) ** 2; g = g * (N[out[k]] @ N[j] > .5); w = (wo[out[k]] * (g / g.sum())[:, None]).sum(0) if g.sum() > 0 else wo[j]; b = ss_(far, far * .7, h); wn[i] = wo[i] * (1 - b) + w * b; n += 1
    W[m] = wn[inv]; print('lining follows the outside:', n, 'of', len(P)); return W


def weights(s, M):
    V, lab = M['V'], M['label']; W = np.zeros((len(V), s.n)); ix = s.ix; geo = pickle.load(open('out/rovan/geo.pkl', 'rb')); g = lambda k: np.where(lab == k)[0]; at = lambda k: geo[k]['attr'][geo[k]['weld']]
    m = g('head'); W[m] = head_line(s, V[m], W[m]); m = g('eyes'); l = V[m, 0] > 0; W[m[l], ix['LeftEye']] = 1; W[m[~l], ix['RightEye']] = 1
    for k in ('hair', 'tie'): W[g(k), ix['Head']] = 1
    m = g('tail'); C = catmull(G.TAIL, 401); from scipy.spatial import cKDTree
    t = cKDTree(C).query(V[m])[1] / 400; u = np.interp(t, TW, np.linspace(0, 1, len(TW))); base = ss_(.13, .055, t); W[m, ix['Head']] = base; along(s, W, m, [f'HairTail_{i + 1}' for i in range(len(TW) - 1)], u, base)
    m = g('bangs'); z = V[m, 2]; t = np.clip((1.800 - z) / (1.800 - 1.655), 0, 1); base = ss_(.30, .0, t); W[m, ix['Head']] = base; r = ss_(-.02, .02, V[m, 0])
    for sd, q in (('L', r), ('R', 1 - r)): w = np.zeros((len(m), s.n)); along(s, w, np.arange(len(m)), [f'Bangs_{i}_{sd}' for i in (1, 2)], t, base); W[m] += w * q[:, None]
    for k in ('torso', 'tank', 'coat', 'collar', 'sash', 'emblem'):
        m = g(k); X = V[m]; w = trunk(s, X)
        if k in ('sash', 'emblem'): w[:] = 0; a = ss_(1.03, 1.11, X[:, 2]) * .6; w[:, ix['Hips']] = 1 - a; w[:, ix['Spine']] = a
        if k == 'collar': w[:] = 0; a = .30 * ss_(1.55, 1.63, X[:, 2]); w[:, ix['UpperChest']] = 1 - a; w[:, ix['Neck']] = a
        if k in ('torso', 'tank', 'coat'): shoulder(s, X, w, 'Left', 1); shoulder(s, X, w, 'Right', -1)
        W[m] = w
    m = g('sleeve'); W[m] = arm_line(s, V[m, 0], W[m], 'Left', wrist=0); k = ss_(.262, .208, V[m, 0])[:, None]; w = trunk(s, V[m]); shoulder(s, V[m], w, 'Left', 1); W[m] = W[m] * (1 - k) + w * k; m = g('cuff'); W[m, ix['LeftLowerArm']] = 1; m = g('arm_R'); W[m] = arm_line(s, -V[m, 0], W[m], 'Right', wrist=.35); k = ss_(.262, .208, -V[m, 0])[:, None]; w = trunk(s, V[m]); shoulder(s, V[m], w, 'Right', -1); W[m] = W[m] * (1 - k) + w * k; m = g('guard_R'); a = .45 + .55 * ss_(.17, .31, -V[m, 0]); W[m, ix['RightShoulder']] = 1 - a; W[m, ix['RightUpperArm']] = a
    P = G.hands_model()[0].compile(); J = human.hand_joints(G.WRI, G.HAND_L)
    for sd, S_, q in (('_L', 'Left', 1), ('_R', 'Right', -1)): m = g('hand' + sd); W[m] = hand_weights(s, V[m] * (q, 1, 1), J, P, S_, G.WRI, G.HAND_L); m = g('boot' + sd); W[m] = boot_line(s, V[m], W[m], S_)
    m = g('trouser'); W[m] = leg_line(s, V[m], W[m]); m = g('panels'); a = at('panels'); v, d, ph, pi = a[:, 0], a[:, 3], a[:, 4], a[:, 5]
    for i, p in enumerate(G.PANEL):
        ch = np.array(p['ch'], float); h = pi == i; L = np.interp(ph[h], *p['L']); base = ss_(G.HANG + .034, G.HANG - .004, d[h]); t = np.clip((d[h] - G.HANG) / (L - G.HANG), 0, 1); W[m[h], ix['Hips']] = base; w = np.zeros((h.sum(), s.n))
        for c in range(len(ch)):
            hat = np.interp(ph[h], ch, np.eye(len(ch))[c]); z = np.zeros((h.sum(), s.n)); along(s, z, np.arange(h.sum()), [COAT[i][c].format(k + 1) for k in range(p['K'])], t, base); w += z * hat[:, None]
        W[m[h]] += w
    m = g('sashends'); a = at('sashends')
    for j in (0, 1): h = a[:, 3] == j; base = ss_(.10, .0, a[h, 0]); W[m[h], ix['Hips']] = base; along(s, W, m[h], [f'Sash{"AB"[j]}_{k + 1}' for k in range(NS[j])], a[h, 0], base)
    for k in A.SCY: W[g(k), ix['Scythe']] = 1
    for i in range(2 * G.NCH): W[g(f'link_{i}'), ix[SCYTHE[i // 2]]] = 1
    lining(M, W, g('coat'), lambda X: np.stack([0 * X[:, 0], .02 + 0 * X[:, 0], np.minimum(X[:, 2], 1.40)], 1))
    z = np.where(W.sum(1) < .5)[0]
    if len(z): print('no weights:', sorted(set(lab[z])), len(z))
    return four(W)


def trunk_profile():
    """half width, middle and half depth of the clothed body at every height (rest pose), measured on the mesh"""
    import os
    if not os.path.exists('out/rovan/trunk.npz'):
        import rovan_asm; from audit import torso; M = rovan_asm.assemble(); Z, o = torso(M['V'], M['label'], ('torso', 'tank', 'coat')); np.savez('out/rovan/trunk.npz', Z=Z, o=o)
    d = np.load('out/rovan/trunk.npz'); return d['Z'], d['o']


if __name__ == '__main__':
    s = skeleton(); M = A.assemble(); J, w = weights(s, M); print(s.n, 'bones', J.shape, 'sum', w.sum(1).min().round(4), w.sum(1).max().round(4), 'finite', np.isfinite(w).all()); np.savez('out/rovan/rig.npz', J=J, W=w)
