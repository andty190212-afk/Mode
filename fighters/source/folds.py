"""triangles that look inwards although their normals look outwards. usage: folds.py who ..."""
import sys, importlib, numpy as np, asm
o = asm.merge
for who in sys.argv[1:]:
    keep = {}
    def spy(L): keep['L'] = [(q['label'], q['V'], q['N'], q['T']) for q in L]; return o(L)
    asm.merge = spy; M = importlib.import_module(who + '_asm').assemble(); n = 0; out = {}
    for l, V, N, T in keep['L']: f = (np.cross(V[T[:, 1]] - V[T[:, 0]], V[T[:, 2]] - V[T[:, 0]]) * N[T].sum(1)).sum(1) < 0; out[l.split('_')[0]] = out.get(l.split('_')[0], 0) + int(f.sum()); n += int(f.sum())
    print(who, 'turned', n, 'of', len(M['T']), {k: v for k, v in out.items() if v})
