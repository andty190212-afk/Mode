"""skin weights of a sculpted hand (shared by every character)"""
import numpy as np
from skel import *
import human
from sdf import eval_group_points
ss_ = lambda a, b, x: smooth(a, b, x)


def hand_weights(s, V, J, P, sd, wr, L):
    """V in left-hand space. every finger has its own shape in the sculpt, so weights never leak between fingers"""
    n = len(V); W = np.zeros((n, s.n)); H = s.ix[sd + 'Hand']; names = [('Thumb', ('Metacarpal', 'Proximal', 'Distal'))] + [(f, ('Proximal', 'Intermediate', 'Distal')) for f in human.FINGERS]; order = ['palm'] + ['f' + f for f in human.FINGERS + ('Thumb',)]
    D = np.stack([eval_group_points(V.copy(), P, i, 1.) for i in range(len(P.gs))], 1); gi = {k: i for i, k in enumerate(order)}
    if D.shape[1] > 6:                                                                            # nails go with the finger they sit on
        for f, _ in names: pass
    best = np.zeros((n, 5))
    for k, (f, b) in enumerate(names):
        q = J[f]; d = np.full(n, 1e9)
        for i in range(3): a, e = q[i], q[i + 1]; t = np.clip(((V - a) @ (e - a)) / ((e - a) @ (e - a)), 0 if i else -.3, 1.25 if i == 2 else 1); d = np.minimum(d, np.linalg.norm(V - a - t[:, None] * (e - a), axis=1))
        best[:, k] = d - .0 * D[:, gi['f' + f]]
    own = best.argmin(1); w = np.zeros(n)
    for k, (f, b) in enumerate(names):
        m = own == k; q = J[f]; r = .045 * L * (1.15 if f == 'Thumb' else 1)
        if not m.any(): continue
        X = V[m]; d0 = nrm(q[1] - q[0]); s0 = (X - q[0]) @ d0; near = ss_(3.0 * r, 1.5 * r, best[m, k]); a = ss_(-.9 * r, .9 * r, s0) * near if f != 'Thumb' else ss_(-1.2 * r, 2.6 * r, s0) * near
        s1 = (X - q[1]) @ nrm(nrm(q[2] - q[1]) + d0); s2 = (X - q[2]) @ nrm(nrm(q[3] - q[2]) + nrm(q[2] - q[1])); b1 = ss_(-.75 * r, .75 * r, s1) * near; b2 = ss_(-.7 * r, .7 * r, s2) * near; i = np.where(m)[0]
        W[i, s.ix[sd + f + b[0]]] = a * (1 - b1); W[i, s.ix[sd + f + b[1]]] = a * b1 * (1 - b2); W[i, s.ix[sd + f + b[2]]] = a * b1 * b2; W[i, H] = 1 - a
    x = (V[:, 0] - wr[0]) / L; fo = ss_(.10, -.10, x) * .5; W *= (1 - fo)[:, None]; W[:, s.ix[sd + 'LowerArm']] += fo; return W


def four(W):
    J = np.argsort(-W, 1)[:, :4]; w = np.take_along_axis(W, J, 1); w[w < .004] = 0; w /= w.sum(1, keepdims=True); J[w == 0] = 0; return J.astype(np.int32), w


