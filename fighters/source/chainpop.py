"""single frames of the chain that stand out from their neighbours. usage: chainpop.py clips|all"""
import sys, numpy as np, rovan_anim as an
from scipy.ndimage import median_filter
from multiprocessing import Pool


def one(cl):
    S = an.bake(cl)['S']; X = S.log_chain; v = np.linalg.norm(X - X[:, -1:], axis=2) > .02; loop = an.CLIPS[cl]()[2] is True if not isinstance(an.CLIPS[cl]()[0], str) else False
    X = np.concatenate([X, X[:3]]) if loop else X; v = np.concatenate([v, v[:3]]) if loop else v; a = np.linalg.norm(np.diff(X, 2, axis=0), axis=2) * v[1:-1]; md = median_filter(a, size=(9, 1), mode='nearest'); e = a - 2.5 * md; k = np.unravel_index(e.argmax(), e.shape)
    j3 = np.linalg.norm(np.diff(X, 3, axis=0), axis=2) * v[1:-2]; return cl, a.max() * 1000, a[k] * 1000, md[k] * 1000, k[1], (k[0] + 1) / an.FPS, np.sqrt((j3 ** 2).mean()) * 1000


if __name__ == '__main__':
    with Pool(2) as p:
        for r in p.imap(one, list(an.CLIPS) if sys.argv[1] == 'all' else sys.argv[1].split(',')): print('%-18s largest change of speed %4.0f   worst pop %4.0f against %3.0f (joint %d @%.2f)   roughness %5.1f' % r, flush=True)
