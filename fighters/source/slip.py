"""why a foot slides: ball and heel on the ground, frame by frame. usage: slip.py who clip t0 t1 Left|Right"""
import sys, importlib, numpy as np
from skel import *
who, clip, a, b, sd = sys.argv[1:]; an = importlib.import_module(who + '_anim'); B = an.bake(clip); S = B['S']; I = an.IX; P = an.SK.P
f0, f1 = int(float(a) * an.FPS), int(float(b) * an.FPS); v = np.asarray(getattr(an, 'GROUND', {}).get(clip, (0, 0, 0)), float) / an.FPS; w = B['c'].get('way')
for f in range(max(f0, 1), min(f1 + 1, S.F)):
    q = []
    for bone, p in ((sd + 'Toes', P[I[sd + 'Toes']] * (1, 1, 0)), (sd + 'Toes', v3(P[I[sd + 'Toes']][0], an.PN.tip, 0)), (sd + 'Foot', v3(P[I[sd + 'Foot']][0], an.PN.heel, 0))):
        g = lambda k: S.X[k, I[bone]] + S.D[k, I[bone]] @ (p - P[I[bone]]); d = g(f) - g(f - 1) - v
        if w is not None: d = d + np.asarray(w[f] - w[f - 1])
        q.append(f'z{g(f)[2] * 100:5.1f} slip{np.linalg.norm(d[:2]) * 100:5.2f}')
    y = B['c']['feet'][sd]; print(f'{f / an.FPS:.3f} ball {q[0]} | tip {q[1]} | heel {q[2]} cm | leg {B["log"][sd + "Leg"][f]:.3f} yaw {np.asarray(y["yaw"]).reshape(-1)[min(f, np.size(y["yaw"]) - 1)]:.0f} pitch {np.asarray(y.get("pitch", 0)).reshape(-1)[min(f, np.size(y.get("pitch", 0)) - 1)]:.0f}')
