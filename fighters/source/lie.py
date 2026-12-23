"""heights (cm) and speeds of loose parts at the end of a clip. usage: lie.py who clip step part,part [from]"""
import sys, importlib, numpy as np
who, clip, st, parts = sys.argv[1], sys.argv[2], int(sys.argv[3]), sys.argv[4].split(','); f0 = int(sys.argv[5]) if len(sys.argv) > 5 else 0
an = importlib.import_module(who + '_anim'); b = an.bake(clip); S = b['S']; SK = S.SK if hasattr(S, 'SK') else an.SK; N = SK.names
for p in parts:
    I = [i for i, n in enumerate(N) if n.startswith(p)]; print(p, [N[i] for i in I])
    T = S.X[:, I] + np.einsum('fnij,nj->fni', S.D[:, I], (SK.tail - SK.P)[I])
    for f in range(f0, S.F, st): print(f'  {f:4d}', ' '.join(f'{z * 100:5.0f}' for z in T[f, :, 2]), '  speed', ' '.join(f'{v:4.1f}' for v in np.linalg.norm(T[min(f + 1, S.F - 1)] - T[max(f - 1, 0)], axis=1) * an.FPS / 2))
