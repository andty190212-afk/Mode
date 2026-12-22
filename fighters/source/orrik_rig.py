"""skeleton and skin weights of Orrik, spider form: a creature rig of its own, hard shell segments stay rigid, only membranes bend"""
import numpy as np, pickle
from scipy.spatial import cKDTree
from skel import *
import orrik_model as G, orrik_asm as A, human, profile as pf
from handrig import hand_weights, four, ss_
from sdf import catmull
Z0 = v3(0, 0, 0); BUND = ('Top', 'Top_L', 'Top_R', 'Back', 'Back_L', 'Back_R', 'Mane', 'Mane_L', 'Mane_R'); EDGE = .40


def axp(t): return G.ab(t)[0]


def skeleton():
    s = Skel(); s.add('Root', None, (0, 0, 0)); s.add('Body', 'Root', (0, .10, 1.72), tail=(0, .10, 2.10)); s.add('Abdomen1', 'Body', (0, .86, 1.89), tail=axp(.40)); s.add('Abdomen2', 'Abdomen1', axp(.40), tail=axp(.70)); s.add('Abdomen3', 'Abdomen2', axp(.70), tail=axp(.92)); s.add('Tail', 'Abdomen3', (0, 3.22, 1.52), tail=(0, 3.06, .58))
    for sd, i in A.LEGS:
        f = G.leg_frame(sd, i)[0]; p = f'Leg{sd}{i + 1}_'; side = nrm(np.cross(f(G.KNEE) - f(Z0), v3(0, 0, 1)))
        def bone(n, par, a, b): d = nrm(f(b) - f(a)); s.add(p + n, par, f(a), np.stack([side, d, nrm(np.cross(side, d))], 1), f(b))
        bone('Coxa', 'Body', G.COXA, Z0); bone('Femur', p + 'Coxa', Z0, G.KNEE); bone('Knee', p + 'Femur', G.KNEE, G.KNEE + (G.ANK - G.KNEE) * .2); bone('Tibia', p + 'Femur', G.KNEE, G.ANK); bone('Claw', p + 'Tibia', G.ANK, G.TIP)
    s.add('Spine', 'Body', (0, -.58, 1.98), pf.rest('Spine')); s.add('Chest', 'Spine', (0, -.68, 2.42), pf.rest('Chest')); s.add('Neck', 'Chest', (0, -.82, 3.00), pf.rest('Neck')); s.add('Head', 'Neck', (0, -.93, 3.17), pf.rest('Head'), (0, -1.0, 3.50)); J = human.hand_joints(G.WRI, G.HAND_L)
    for sd, m in (('Left', 1), ('Right', -1)):
        q = lambda p: np.asarray(p, float) * (m, 1, 1); R = lambda k: pf.rest(sd + k); s.add(sd + 'Shoulder', 'Chest', q((.10, -.72, 2.72)), R('Shoulder')); s.add(sd + 'UpperArm', sd + 'Shoulder', q(G.SHO), R('UpperArm')); s.add(sd + 'LowerArm', sd + 'UpperArm', q(G.ELB), R('LowerArm')); s.add(sd + 'Hand', sd + 'LowerArm', q(G.WRI), R('Hand'), q(J['Middle'][0]))
        for f, names in [('Thumb', ('Metacarpal', 'Proximal', 'Distal'))] + [(f, ('Proximal', 'Intermediate', 'Distal')) for f in human.FINGERS]:
            for k, n in enumerate(names): s.add(sd + f + n, sd + 'Hand' if k == 0 else sd + f + names[k - 1], q(J[f][k]), R(f + n), q(J[f][k + 1]))
    for sd, m in (('L', 1), ('R', -1)):
        q = lambda x, y, z: v3(x * m, y, z); s.add('Fang_' + sd, 'Head', q(.098, -1.03, 3.165), tail=q(.128, -1.455, 2.835)); s.add('FangInner_' + sd, 'Head', q(.052, -1.05, 3.120), tail=q(.030, -1.335, 2.860))
        for a, (P, r) in enumerate(G.PALP):
            C = catmull(P * (m, 1, 1), 61); k = 3 - a; par = 'Head'
            for j in range(k): n = f'Palp{a + 1}_{j + 1}_{sd}'; s.add(n, par, C[int(60 * j / k)], tail=C[int(60 * (j + 1) / k)]); par = n
        for j in range(len(G.STRIP)):
            C = G.strip_curve(j) * (m, 1, 1); a, b, c = C[int(59 * EDGE)], C[int(59 * .68)], C[-1]; s.add(f'Skirt{j + 1}_1_{sd}', 'Body', a, tail=b); s.add(f'Skirt{j + 1}_2_{sd}', f'Skirt{j + 1}_1_{sd}', b, tail=c)
    Q = G.quill_list()
    for b in BUND: C = np.mean([catmull(P, 21) for P, r, n in Q if n == b], 0); par = 'Chest' if b.startswith('Mane') else 'Head'; s.add('Quill' + b.replace('_', '1_') if '_' in b else 'Quill' + b + '1', par, C[2], tail=C[11]); s.add('Quill' + b.replace('_', '2_') if '_' in b else 'Quill' + b + '2', 'Quill' + b.replace('_', '1_') if '_' in b else 'Quill' + b + '1', C[11], tail=C[-1])
    return s.done()


qn = lambda b, k: 'Quill' + (b.replace('_', f'{k}_') if '_' in b else f'{b}{k}')


def abdomen(s, X, W):
    """bones along the abdomen by the nearest point of its axis; ribs and venom use one rule, so they never cut through each other"""
    t = cKDTree(G.AX[:, :3]).query(X)[1] / 399; a0, a1, a2, a3 = ss_(-.02, .05, t), ss_(.26, .52, t), ss_(.58, .80, t), ss_(.88, .97, t); w = np.zeros((len(X), s.n)); w[:, s.ix['Body']] = 1 - a0; w[:, s.ix['Abdomen1']] = a0 * (1 - a1); w[:, s.ix['Abdomen2']] = a0 * a1 * (1 - a2); w[:, s.ix['Abdomen3']] = a0 * a1 * a2 * (1 - a3); w[:, s.ix['Tail']] = a0 * a1 * a2 * a3; return w


def weights(s, M):
    V, lab = M['V'], M['label']; W = np.zeros((len(V), s.n)); ix = s.ix; geo = pickle.load(open('out/orrik/geo.pkl', 'rb')); g = lambda k: np.where(lab == k)[0]; Lv = geo['joint']['V']; dF, dT, dC = nrm(G.KNEE), nrm(G.ANK - G.KNEE), nrm(G.TIP - G.ANK); D = np.stack([np.linalg.norm(Lv - v3(-.08, 0, -.04), axis=1), np.linalg.norm(Lv - G.KNEE, axis=1), np.linalg.norm(Lv - G.ANK, axis=1)], 1).argmin(1)
    for sd, i in A.LEGS:
        p = f'Leg{sd}{i + 1}_'; t = f'_{sd}{i + 1}'; W[g('femur' + t), ix[p + 'Femur']] = 1; W[g('tibia' + t), ix[p + 'Tibia']] = 1; W[g('claw' + t), ix[p + 'Claw']] = 1; m = g('joint' + t); w = np.zeros((len(m), s.n)); h = D == 0; a = ss_(-.10, .07, Lv[h] @ dF); w[h, ix[p + 'Coxa']] = 1 - a; w[h, ix[p + 'Femur']] = a
        k = D == 1; X = Lv[k] - G.KNEE; u = np.maximum(X @ dT, 0) - np.maximum(X @ -dF, 0); a, b = ss_(-.075, -.005, u), ss_(.005, .075, u); w[k, ix[p + 'Femur']] = 1 - a; w[k, ix[p + 'Knee']] = a * (1 - b); w[k, ix[p + 'Tibia']] = a * b; k = D == 2; a = ss_(-.045, .045, (Lv[k] - G.ANK) @ dC); w[k, ix[p + 'Tibia']] = 1 - a; w[k, ix[p + 'Claw']] = a; W[m] = w
    W[g('thorax'), ix['Body']] = 1
    for k in ('cage', 'sac'): m = g(k); W[m] = abdomen(s, V[m], W)
    for k in ('chest', 'coat', 'belt'): m = g(k); z = V[m, 2]; a = ss_(2.10, 2.52, z); n = ss_(2.92, 3.08, z) * (k == 'chest'); W[m, ix['Spine']] = 1 - a; W[m, ix['Chest']] = a * (1 - n); W[m, ix['Neck']] = a * n
    m = g('collar'); a = .30 * ss_(3.02, 3.28, V[m, 2]); W[m, ix['Chest']] = 1 - a; W[m, ix['Neck']] = a; P = G.hands_model()[0].compile(); J = human.hand_joints(G.WRI, G.HAND_L)
    for sd, S_ in (('_L', 'Left'), ('_R', 'Right')):
        q = v3(1 if sd == '_L' else -1, 1, 1); B = lambda n: ix[S_ + n]
        for k in ('glass', 'cap'): W[g(k + sd), ix['Spine']] = 1
        m = g('cap' + sd); W[m[np.abs(V[m, 0]) < .1], ix['Spine']] = 1
        m = g('sleeve' + sd); x = np.abs(V[m, 0]); c, a, b = ss_(.30, .16, x) * .6, ss_(.23, .45, x), ss_(.90, 1.12, x); W[m, ix['Chest']] = (1 - a) * c; W[m, B('Shoulder')] = (1 - a) * (1 - c); W[m, B('UpperArm')] = a * (1 - b); W[m, B('LowerArm')] = a * b
        m = g('pauldron' + sd); a = ss_(.26, .56, np.abs(V[m, 0])) * .92; W[m, B('Shoulder')] = 1 - a; W[m, B('UpperArm')] = a; m = g('forearm' + sd); x = np.abs(V[m, 0]); a = ss_(.92, 1.10, x); b = ss_(1.62, 1.74, x) * .5; W[m, B('UpperArm')] = 1 - a; W[m, B('LowerArm')] = a * (1 - b); W[m, B('Hand')] = a * b; W[g('bracer' + sd), B('LowerArm')] = 1
        m = g('hand' + sd); W[m] = hand_weights(s, V[m] * q, J, P, S_, G.WRI, G.HAND_L); W[g('fang' + sd), ix['Fang' + sd]] = 1; W[g('fang2' + sd), ix['FangInner' + sd]] = 1
        for k in ('lens', 'rim'): W[g(k + sd), ix['Head']] = 1
        p = geo['palps']; A_ = p['attr'][p['weld']]; m = g('palps' + sd)
        for a in (0, 1):
            k = 3 - a; h = A_[:, 1] == a; u = A_[h, 0] * k
            for j in range(k): lo = 1 if j == 0 else ss_(j - .35, j + .35, u); hi = 0 if j == k - 1 else ss_(j + .65, j + 1.35, u); W[m[h], ix[f'Palp{a + 1}_{j + 1}{sd}']] = lo * (1 - hi)
        p = geo['strips']; A_ = p['attr'][p['weld']]; m = g('strips' + sd); v = A_[:, 0]; a, b, c = ss_(.02, .16, v), ss_(EDGE - .06, EDGE + .10, v), ss_(.60, .76, v); W[m, ix['Spine']] = 1 - a; W[m, ix['Body']] = a * (1 - b)
        for j in range(len(G.STRIP)): h = A_[:, 2] == j; W[m[h], ix[f'Skirt{j + 1}_1{sd}']] = (a * b * (1 - c))[h]; W[m[h], ix[f'Skirt{j + 1}_2{sd}']] = (a * b * c)[h]
    m = g('mask'); X = V[m]; a = ss_(3.17, 3.06, X[:, 2]) * ss_(-1.08, -.99, X[:, 1]); W[m, ix['Head']] = 1 - a; W[m, ix['Neck']] = a; p = geo['quills']; A_ = p['attr'][p['weld']]; m = g('quills'); t = A_[:, 0]; Q = G.quill_list(); a, b = ss_(.10, .30, t), ss_(.42, .72, t)
    for i, (_, _, n) in enumerate(Q): h = A_[:, 1] == i; W[m[h], ix['Chest' if n.startswith('Mane') else 'Head']] = 1 - a[h]; W[m[h], ix[qn(n, 1)]] = (a * (1 - b))[h]; W[m[h], ix[qn(n, 2)]] = (a * b)[h]
    z = np.where(W.sum(1) < .5)[0]
    if len(z): print('no weights:', sorted(set(lab[z])), len(z))
    return four(W)


if __name__ == '__main__':
    s = skeleton(); M = A.assemble(); J, w = weights(s, M); print(s.n, 'bones', J.shape, 'sum', w.sum(1).min().round(4), w.sum(1).max().round(4), 'finite', np.isfinite(w).all()); np.savez('out/orrik/rig.npz', J=J, W=w)
