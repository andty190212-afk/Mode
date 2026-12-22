"""distance from points to the surface of single groups of a sculpt: for trims that follow a cut edge"""
import numpy as np
from numba import njit, prange
from sdf import cull, ev_prim, combine
from paint import _bins, _cell


@njit(parallel=True, fastmath=True, cache=True)
def _gd(X, st, order, cen, R, band, P, want, out):
    nG = P.gs.shape[0]; nP = P.pt.shape[0]
    for a in prange(cen.shape[0]):
        gl = np.empty(nG, np.int64); pl = np.empty(nP, np.int64); ps = np.empty(nG + 1, np.int64); qa = np.empty(nP, np.int64); qb = np.empty(nP, np.int64); ng = cull(cen[a, 0], cen[a, 1], cen[a, 2], R, band, P, gl, pl, ps, qa, qb)
        for o in range(st[a], st[a + 1]):
            q = order[o]; best = band
            for g in range(ng):
                if not want[gl[g]]: continue
                gd = 1e3
                for j in range(ps[g], ps[g + 1]): i = pl[j]; d = ev_prim(i, X[q, 0], X[q, 1], X[q, 2], P, qa[j], qb[j]); gd = combine(gd, d, P.pop[i], P.pk[i], P.pg[i], P.pw[i])
                if gd < best: best = gd
            out[q] = best


def gdist(S, X, names, band=.06, b=.10):
    """signed distance to the nearest of the named groups (up to band)"""
    P = S['prog']; X = np.ascontiguousarray(X, np.float64); b = _cell(X, b); st, o, c = _bins(X, b); w = np.array([n in names for n in S['names']], np.bool_); out = np.empty(len(X)); _gd(X, st, o, c, .8661 * b, band, P, w, out); return out
