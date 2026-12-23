"""trace of the joint that changes its speed most. usage: chainworst.py clip ..."""
import sys, numpy as np, rovan_anim as an
np.set_printoptions(precision=0, suppress=True, linewidth=250)
for cl in sys.argv[1:]:
    B = an.bake(cl); S = B['S']; R, X = getattr(S, 'raw_chain', S.log_chain), S.log_chain; R = R if len(R) == len(X) else X; v = np.linalg.norm(X - X[:, -1:], axis=2) > .02; a = np.linalg.norm(np.diff(X, 2, axis=0), axis=2) * v[1:-1]; f, j = np.unravel_index(a.argmax(), a.shape); f += 1; fr = np.arange(max(0, f - 5), min(S.F, f + 6)); L = np.linalg.norm(np.diff(X, axis=1), axis=2).sum(1); D = np.linalg.norm(X[:, 0] - X[:, -1], axis=1)
    print(cl, 'joint', j, '@%.2f' % (f / an.FPS), ' frame, smoothed, its step, raw, raw step | ring step, cuff step, length out, distance ring-cuff'); st = lambda Q: np.r_[[[0, 0, 0]], np.diff(Q[fr], axis=0) * 1000]; print(np.column_stack([fr, X[fr, j] * 1000, st(X[:, j]), R[fr, j] * 1000, st(R[:, j]), np.linalg.norm(st(X[:, 0]), axis=1), np.linalg.norm(st(X[:, -1]), axis=1), L[fr] * 1000, D[fr] * 1000]))
