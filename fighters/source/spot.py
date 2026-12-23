"""zooms in on pixels of facecheck pictures. usage: spot.py out view:px,py ..."""
import sys, numpy as np
from PIL import Image
import asm, rovan_anim as an, rovan_asm as A, rast
from sheet import draw
out = sys.argv[1]; H0 = 760; M = A.assemble(); d = np.load('out/rovan/rig.npz'); J, W = d['J'], d['W']; S = an.bake('Idle')['S']; h = S.X[0, an.IX['Head']]; R = S.D[0, an.IX['Head']]; rn = asm.viewer(M, 'out/rovan', 2048, A.EMIS, metal=A.METAL); E = ((-1.1, -1.5, .15), (0., -1.9, .1), (1.1, -1.5, .15)); K = S.skin()[0]; V = np.empty_like(M['V']); N = np.empty_like(M['N']); G = np.empty((len(V), 4)); rast.skin(M['V'], M['N'], M['TG'], J, W, K, V, N, G); T = M['T']; ims = []
for a in sys.argv[2:]:
    v, q = a.split(':'); x, y = map(float, q.split(',')); e = h + R @ np.array(E[int(v)]); t = h + R @ np.array((0, -.03, .10)); f = t - e; f /= np.linalg.norm(f); r = np.cross(f, (0, 0, 1)); r /= np.linalg.norm(r); u = np.cross(r, f); k = np.tan(np.radians(9) / 2); D = f + r * ((x + .5) / H0 * 2 - 1) * k - u * ((y + .5) / H0 * 2 - 1) * k; D /= np.linalg.norm(D)
    e1, e2 = V[T[:, 1]] - V[T[:, 0]], V[T[:, 2]] - V[T[:, 0]]; h_ = np.cross(D, e2); q_ = (e1 * h_).sum(1); g = 1 / np.where(abs(q_) > 1e-14, q_, 1); s = e - V[T[:, 0]]; uu = g * (s * h_).sum(1); c = np.cross(s, e1); vv = g * (c @ D); tt = g * (e2 * c).sum(1); m = np.where((abs(q_) > 1e-14) & (uu >= 0) & (vv >= 0) & (uu + vv <= 1) & (tt > 0))[0]; m = m[np.argsort(tt[m])][:4]
    for i in m: print(a, M['label'][T[i, 0]], 'tri', i, 'depth', tt[i].round(4), 'rest', M['V'][T[i]].round(4).tolist(), 'uv', M['UV'][T[i]].round(4).tolist())
    p = e + D * tt[m[0]]
    for fov in (1.6, .5): ims.append(draw(rn, M, J, W, S, 0, (tuple(e), tuple(p), fov), 700, kc=(2.3, 2.2, 2.05), amb=((.24, .24, .25), (.45, .48, .52)), sres=2048, asp=1.))
Image.fromarray(np.concatenate([np.concatenate(ims[i:i + 2], 1) for i in range(0, len(ims), 2)], 0)).save(out)
