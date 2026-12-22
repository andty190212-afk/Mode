"""which bones move abruptly: largest change of velocity between frames (metres per frame squared), per clip. usage: jerk.py who [clips] [prefix filter]"""
import sys, importlib, numpy as np
an = importlib.import_module(sys.argv[1] + '_anim'); L = sys.argv[2].split(',') if len(sys.argv) > 2 and sys.argv[2] != 'all' else list(an.CLIPS); pre = tuple(sys.argv[3].split(',')) if len(sys.argv) > 3 else ('',)
from skel import mv
for n in L:
    B = an.bake(n); S = B['S']; sk = S.sk; X = S.X + mv(S.D, np.array(sk.tail) - sk.P); X = np.concatenate([X, X[:2]]) if B['loop'] else X; a = np.linalg.norm(np.diff(X, 2, axis=0), axis=2); m = a.max(0); o = [i for i in np.argsort(-m) if sk.names[i].startswith(pre)][:4]; print(f'{n:14s}', '  '.join(f'{sk.names[i]} {m[i]:.3f} f{a[:, i].argmax() + 1}' for i in o), flush=True)
