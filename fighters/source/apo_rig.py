"""skeleton and skin weights of the human Orrik: SkeletonProfileHumanoid with a jaw for the beak, chains for the coat, the mane of quills, flask, bottles and the cane"""
import numpy as np, pickle
from skel import *
import apo_model as G, human, profile as pf
from handrig import hand_weights, four, ss_
from rovan_rig import humanoid, tube, along
JT = G.JT; WR_ = JT['Hand'][0]
COAT = [[f'Coat{chr(65 + i)}{c + 1}_{{}}' for c in range(len(p['ch']))] for i, p in enumerate(G.PANEL)]
MANE = (('R2', -100.), ('R1', -50.), ('C', 0.), ('L1', 50.), ('L2', 100.))                        # bundles of quills: name, angle from the back
HOLD = ('CoatA5_1', 'CoatB5_1')                                                                # the hanging things ride on the coat: parents of flask and bottles


VIAL = 0                                                                                       # the one on top of the bandolier leaves it when he throws


def load():
    """the finished skeleton from disk (building it needs the sculpt engine)"""
    s = Skel(); s.__dict__.update(pickle.load(open('out/apo/skel.pkl', 'rb'))); return s


def quill_base():
    """azimuth (0 = back, + = left), foot, tip of every quill"""
    Q = G.quill_list(); P = np.array([q[0] for q in Q]); return np.degrees(np.arctan2(P[:, 1, 0], P[:, 1, 1] - .03)), P[:, 0], P[:, 3]


def bundle(k):
    """axis of a bundle: foot, middle, tip"""
    a, f, t = quill_base(); w = np.exp(-((a - MANE[k][1]) / 16.) ** 2); w = w / w.sum(); b, e = w @ f, w @ t; return np.array([b, b + (e - b) * .5, e])


def skeleton():
    s = Skel(); J = human.hand_joints(G.WRI, G.HAND_L); humanoid(s, JT, G.TOE, J, G.LENS[0][0]); s.add('Jaw', 'Head', JT['Jaw'], pf.rest('Jaw'), v3(0, -.245, 1.830))
    for k, (n, _) in enumerate(MANE): tube(s, 'UpperChest', [f'Quills{n}_{i}' for i in (1, 2)], bundle(k))
    for i, p in enumerate(G.PANEL):
        for c in range(len(p['ch'])): tube(s, 'Hips', [COAT[i][c].format(k + 1) for k in range(p['K'])], G.panel_chain(i, c))
    P, q, o = G.flask_at(); s.add('Flask', HOLD[0], P, tail=P + o - v3(0, 0, .058))
    for i in range(3): P, q, l, z = G.hanger(i); s.add(f'Bottle_{i + 1}', HOLD[1], P, tail=P - v3(0, 0, l + .068 * z))
    c, d = G.vials()[VIAL][:2]; s.add('Vial', 'UpperChest', c - d * .034, tail=c + d * .040)       # the flying vial: neck -> bottom
    s.add('Cane', 'RightHand', G.CANE, C2G.T); s.add('CaneKnob', 'Cane', G.CANE + v3(0, 0, G.KNOB), C2G.T); s.add('CaneTip', 'Cane', G.CANE + v3(0, 0, G.TIP), C2G.T); return s.done()


# ---------------------------------------------------------------- weights that depend only on the place, so everything worn on top of each other moves together
def trunk(s, X):
    ix = s.ix; z = X[:, 2]; W = np.zeros((len(X), s.n)); a, b, c, n = ss_(1.150, 1.268, z), ss_(1.278, 1.402, z), ss_(1.405, 1.535, z), ss_(1.690, 1.775, z - .25 * np.clip(-X[:, 1] - .02, 0, .1)); n = n * ss_(.125, .070, np.abs(X[:, 0])); W[:, ix['Hips']] = 1 - a; W[:, ix['Spine']] = a * (1 - b); W[:, ix['Chest']] = a * b * (1 - c); W[:, ix['UpperChest']] = a * b * c * (1 - n); W[:, ix['Neck']] = a * b * c * n; return W


LO, HI = .114, .256


def shoulder(s, X, W, sd, m):
    """hands the outer part of the torso over to clavicle and arm"""
    x = X[:, 0] * m; v = ss_(1.512, 1.602, X[:, 2] + .35 * np.clip(x - .155, 0, .1)); q = ss_(LO, HI, x) * v; c = ss_(.045, .148, x) * ss_(1.555, 1.625, X[:, 2]) * .55; k = q * (1 - ss_(0, .55, q)) * .8; W *= (1 - np.maximum(q, c))[:, None]; W[:, s.ix[sd + 'Shoulder']] += np.maximum(c - q, 0) + k; W[:, s.ix[sd + 'UpperArm']] += q - k; return W


WRB = (WR_ - .040, WR_ + .014)                                                                      # the wrist bends between these two places, bandage and hand alike


def arm_line(s, x, sd, wrist=0.):
    """tube of the arm: clavicle, upper arm, forearm, a little of the hand"""
    W = np.zeros((len(x), s.n)); a, b, c = ss_(LO, HI, x), ss_(JT['LowerArm'][0] - .050, JT['LowerArm'][0] + .045, x), ss_(*WRB, x) * wrist; q = (1 - ss_(0, .55, a)) * .8; ix = s.ix; W[:, ix[sd + 'Shoulder']] = (1 - a) * .55 + a * q; W[:, ix['UpperChest']] = (1 - a) * .45; W[:, ix[sd + 'UpperArm']] = a * (1 - q) * (1 - b); W[:, ix[sd + 'LowerArm']] = a * (1 - q) * b * (1 - c); W[:, ix[sd + 'Hand']] = a * (1 - q) * b * c; return W


def worn(s, X):
    """coat, mantle, waistcoat, belts, brass: one field for the whole upper body, on the arms the field of the sleeves"""
    W = trunk(s, X)
    for sd, m in (('Left', 1), ('Right', -1)):
        W = shoulder(s, X, W, sd, m); x = X[:, 0] * m; k = ss_(.165, .225, x) * ss_(1.50, 1.58, X[:, 2] + .30 * np.clip(x - .17, 0, .2)); i = k > 0
        if i.any(): W[i] = W[i] * (1 - k[i])[:, None] + arm_line(s, x[i], sd) * k[i][:, None]
    return W


def skirt(s, ph, d, pi=None):
    """coat below the waist: angle (degrees), distance below the waist; pi: which half (None: by the angle)"""
    n = len(ph); W = np.zeros((n, s.n)); base = ss_(.150, .046, d); W[:, s.ix['Hips']] = base; ph = np.mod(ph, 360.); pi = (ph > 180).astype(int) if pi is None else pi
    for i, p in enumerate(G.PANEL):
        h = np.where(pi == i)[0]
        if not len(h): continue
        ch = np.array(p['ch'], float); L = np.interp(ph[h], *p['L']); t = np.clip((d[h] - G.HANGZ) / (L - G.HANGZ), 0, 1); w = np.zeros((len(h), s.n))
        for c in range(len(ch)): hat = np.interp(ph[h], ch, np.eye(len(ch))[c]); z = np.zeros((len(h), s.n)); along(s, z, np.arange(len(h)), [COAT[i][c].format(k + 1) for k in range(p['K'])], t, base[h]); w += z * hat[:, None]
        W[h] += w
    return W


def leg_line(s, X):
    """trousers: hips, thighs, shins"""
    ix = s.ix; W = np.zeros((len(X), s.n)); x, y, z = X.T; r = ss_(-.030, .030, x); a = ss_(1.110, .930, z + .10 * np.clip(np.abs(x) - .10, 0, .1)); b = ss_(JT['LowerLeg'][2] + .062, JT['LowerLeg'][2] - .062, z); W[:, ix['Hips']] = 1 - a
    for sd, q in (('Left', r), ('Right', 1 - r)): W[:, ix[sd + 'UpperLeg']] = a * q * (1 - b); W[:, ix[sd + 'LowerLeg']] = a * q * b
    return W


def boot_line(s, X, sd):
    W = np.zeros((len(X), s.n)); y, z = X[:, 1], X[:, 2]; q = z - .55 * np.clip(-y - .005, 0, .1); f = ss_(.178, .088, q); t = ss_(-.086, -.130, y) * ss_(.11, .075, z); ix = s.ix; W[:, ix[sd + 'LowerLeg']] = 1 - f; W[:, ix[sd + 'Foot']] = f * (1 - t); W[:, ix[sd + 'Toes']] = f * t; return W


def head_line(s, X):
    """hood and scarf: on the shoulders they lie like the coat, above the chin they go with the head"""
    z = X[:, 2] + .30 * np.clip(-X[:, 1], -.02, .10); h = ss_(1.775, 1.862, z); c = ss_(1.775, 1.705, X[:, 2]); W = worn(s, X) * ((1 - h) * c)[:, None]; W[:, s.ix['Head']] += h; W[:, s.ix['Neck']] += (1 - h) * (1 - c); return W


def weights(s, M):
    V, lab = M['V'], M['label']; W = np.zeros((len(V), s.n)); ix = s.ix; geo = pickle.load(open('out/apo/geo.pkl', 'rb')); g = lambda k: np.where(lab == k)[0]; at = lambda k: geo[k]['attr'][geo[k]['weld']]
    for k in ('mask', 'lens_L', 'lens_R', 'rim_L', 'rim_R'): W[g(k), ix['Head']] = 1
    W[g('jaw'), ix['Jaw']] = 1
    for k in ('hood', 'scarf'): W[g(k)] = head_line(s, V[g(k)])
    for k in ('coat', 'mantle', 'vest', 'buttons', 'gem'): W[g(k)] = worn(s, V[g(k)])
    m = g('gem'); W[m] = worn(s, V[m].mean(0)[None]); m = g('glass'); C = np.array([v[0] for v in G.vials()]); i = np.linalg.norm(V[m][:, None] - C[None], axis=2).argmin(1); W[m] = worn(s, C)[i]                                                # glass does not bend
    W[m[i == VIAL]] = 0; W[m[i == VIAL], ix['Vial']] = 1; m = g('buttons'); c, d = G.vials()[VIAL][:2]; x = V[m] - c; h = x @ d; r = np.linalg.norm(x - h[:, None] * d, axis=1); k = (abs(h) < .062) & (r < .0135); W[m[k]] = 0; W[m[k], ix['Vial']] = 1
    m = g('belt'); X = V[m]; w = worn(s, X); d = G.WZ - X[:, 2]; ph = np.degrees(np.arctan2(X[:, 0], -(X[:, 1] - .013))); k = ss_(.022, .034, d)[:, None]; W[m] = w * (1 - k) + skirt(s, ph, np.maximum(d, 0)) * k
    for sd, S_, q in (('_L', 'Left', 1), ('_R', 'Right', -1)): m = g('sleeve' + sd); W[m] = arm_line(s, V[m, 0] * q, S_); m = g('arm' + sd); W[m] = arm_line(s, V[m, 0] * q, S_, 1.); m = g('boot' + sd); W[m] = boot_line(s, V[m], S_)
    P = G.hands_model()[0].compile(); J = human.hand_joints(G.WRI, G.HAND_L)
    for sd, S_, q in (('_L', 'Left', 1), ('_R', 'Right', -1)): m = g('hand' + sd); w = hand_weights(s, V[m] * (q, 1, 1), J, P, S_, G.WRI, G.HAND_L); e = ix[S_ + 'LowerArm']; l = w[:, e].copy(); w[:, e] = 0; o = l > .999; w[o] = 0; w[o, ix[S_ + 'Hand']] = 1; w /= w.sum(1, keepdims=True); k = ss_(*WRB, V[m, 0] * q)[:, None]; w *= k; w[:, e] = 1 - k[:, 0]; W[m] = w
    m = g('trouser'); W[m] = leg_line(s, V[m]); m = g('panels'); a = at('panels'); W[m] = skirt(s, a[:, 4], a[:, 3], a[:, 5].astype(int))
    m = g('quills'); a = at('quills'); az = quill_base()[0][np.round(a[:, 1]).astype(int)]; cen = np.array([q for _, q in MANE])
    for k, (n, _) in enumerate(MANE): hat = np.interp(az, cen, np.eye(len(cen))[k]); w = np.zeros((len(m), s.n)); along(s, w, np.arange(len(m)), [f'Quills{n}_{i}' for i in (1, 2)], a[:, 0], 0.); W[m] += w * hat[:, None]
    for k in ('flask', 'cage'): W[g(k), ix['Flask']] = 1
    H = np.array([G.hanger(i)[0] for i in range(3)])[:, :2]
    for k in ('bottles', 'trinket'):
        m = g(k); X = V[m]; b = np.linalg.norm(X[:, None, :2] - H[None], axis=2).argmin(1)
        for i in range(3): W[m[b == i], ix[f'Bottle_{i + 1}']] = 1
        l = X[:, 0] > 0; W[m[l]] = 0; W[m[l], ix['Flask']] = 1
    for k in ('cane', 'canebrass', 'knob'): W[g(k), ix['Cane']] = 1
    z = np.where(W.sum(1) < .5)[0]
    if len(z): print('no weights:', sorted(set(lab[z])), len(z))
    return four(W)


def trunk_profile():
    """half width, middle and half depth of the clothed body at every height (rest pose), measured on the mesh"""
    import os
    if not os.path.exists('out/apo/trunk.npz'):
        import apo_asm; M = apo_asm.assemble(); V = M['V'][np.isin(M['label'], ('coat', 'belt', 'vest', 'panels'))]; V = V[abs(V[:, 0]) < .30]; Z = np.arange(.70, 1.70, .04); o = []
        for z in Z:
            q = V[abs(V[:, 2] - z) < .03]; w = np.percentile(abs(q[:, 0]), 92) if z < 1.52 else np.interp(z, [1.52, 1.60, 1.70], [.140, .150, .120]); f, b = np.percentile(q[abs(q[:, 0]) < .10, 1], [4, 96]); o.append((w, (f + b) / 2, (b - f) / 2))
        np.savez('out/apo/trunk.npz', Z=Z, o=np.array(o))
    d = np.load('out/apo/trunk.npz'); return d['Z'], d['o']


if __name__ == '__main__':
    import apo_asm as A
    s = skeleton(); M = A.assemble(); J, w = weights(s, M); print(s.n, 'bones', J.shape, 'sum', w.sum(1).min().round(4), w.sum(1).max().round(4), 'finite', np.isfinite(w).all()); np.savez('out/apo/rig.npz', J=J, W=w); pickle.dump(s.__dict__, open('out/apo/skel.pkl', 'wb')); hum = [k for k in pf.PAR if k in s.ix]; print(len(hum), 'of', len(pf.PAR), 'bones of the humanoid profile (with Root)')
