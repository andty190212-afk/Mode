"""joints of the chain around a moment, before and after they get their exact length. usage: chaintrace.py clip frame [joints]"""
import sys, numpy as np, rovan_anim as an
np.set_printoptions(precision=0, suppress=True, linewidth=250)
cl, f = sys.argv[1], int(sys.argv[2]); S = an.bake(cl)['S']; N = S.F; loop = an.CLIPS[cl]()[2]; R, X = getattr(S, 'raw_chain', None), S.log_chain; fr = np.arange(f - 5, f + 6); fr = fr % N if loop else np.clip(fr, 0, N - 1); J = range(0, 12)
for n, Q in (('raw', R), ('exact', X)):
    if Q is None: continue
    s = np.linalg.norm(np.diff(Q[fr], axis=0), axis=2) * 1000; a = np.linalg.norm(np.diff(Q[fr], 2, axis=0), axis=2) * 1000; print(cl, n, 'step mm (rows: frames, columns: joints from the scythe)'); print(np.column_stack([fr[:-1], s[:, list(J)]]))
    l = np.linalg.norm(np.diff(Q[fr], axis=1), axis=2) * 1000; print('   link length'); print(np.column_stack([fr, l[:, list(J)]]))
