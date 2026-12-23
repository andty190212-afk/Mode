"""which links go through what, in one frame. usage: crosswhat.py clip f,f,.."""
import sys; clip, fr = sys.argv[1], [int(x) for x in sys.argv[2].split(',')]; sys.argv = ['x', clip]
from chaincross import *
S = an.bake(clip)['S']; K = S.skin(); V, N, G4 = np.empty_like(M['V']), np.empty_like(M['N']), np.empty((len(M['V']), 4)); ch = an.CB; tl = lab[TRI[:, 0]]
for f in fr:
    rast.skin(M['V'], M['N'], M['TG'], J, W, K[f], V, N, G4); s = S.S[f, ch]; A = S.X[f, ch]; B = A + mv(S.D[f, ch], (an.SK.tail - an.SK.P)[ch]) * s[:, None]; print('frame', f)
    for l in sorted(set(tl)):
        r = np.zeros(len(ch), np.int64); cross(np.ascontiguousarray(A, float), np.ascontiguousarray(B, float), np.ascontiguousarray(V, float), np.ascontiguousarray(TRI[tl == l], np.int64), r); r[s < .3] = 0
        for i in np.where(r)[0]: print(f'   {l:8s} link {i:2d} {r[i]} times  from {A[i].round(2)} to {B[i].round(2)}')
