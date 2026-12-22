"""Sculpting engine: smooth-blended volumes -> dense quad mesh (sparse surface nets)."""
import numpy as np
from collections import namedtuple
from numba import njit, prange

ELL, CONE, SWEEP, PLANE = 0, 1, 2, 3
UNI, SUB, INT = 0, 1, 2

Prog = namedtuple('Prog', 'pt pop pk pg pw pd pbs gs ge gop gk gg gw gbs cp cn cb ca cbb')


@njit(fastmath=True, cache=True)
def smin(a, b, k):
    m = a if a < b else b
    if k <= 0:
        return m
    h = k - abs(a - b)
    if h <= 0:
        return m
    return m - h * h / k * 0.25


@njit(fastmath=True, cache=True)
def combine(cur, d, op, k, g, w):
    if op == UNI:
        r = smin(cur, d, k)
        if g != 0.0:
            t = (cur - d) / w
            t2 = t * t
            if t2 < 12:
                r += g * np.exp(-t2)
        return r
    elif op == SUB:
        return -smin(-cur, d, k)
    else:
        return -smin(-cur, -d, k)


@njit(fastmath=True, cache=True)
def ev_prim(i, x, y, z, P, sa, sb):
    t = P.pt[i]
    D = P.pd[i]
    if t == ELL:
        # D: c(3) R(9, columns = axes) r(3) p
        px = x - D[0]; py = y - D[1]; pz = z - D[2]
        u = px * D[3] + py * D[6] + pz * D[9]
        v = px * D[4] + py * D[7] + pz * D[10]
        w = px * D[5] + py * D[8] + pz * D[11]
        a = D[12]; b = D[13]; c = D[14]; p = D[15]
        if p == 2.0:
            k0 = np.sqrt((u / a) ** 2 + (v / b) ** 2 + (w / c) ** 2)
            k1 = np.sqrt((u / (a * a)) ** 2 + (v / (b * b)) ** 2 + (w / (c * c)) ** 2)
            if k1 < 1e-9:
                return -min(a, min(b, c))
            return k0 * (k0 - 1.0) / k1
        au = abs(u) / a; av = abs(v) / b; aw = abs(w) / c
        s = au ** p + av ** p + aw ** p
        if s < 1e-9:
            return -min(a, min(b, c))
        q = s ** (1.0 / p)
        f = q ** (1.0 - p)
        gu = au ** (p - 1) / a; gv = av ** (p - 1) / b; gw = aw ** (p - 1) / c
        g = f * np.sqrt(gu * gu + gv * gv + gw * gw)
        return (q - 1.0) / max(g, 1e-6)
    elif t == PLANE:
        return x * D[0] + y * D[1] + z * D[2] - D[3]
    elif t == CONE:
        # round cone a(3) b(3) r1 r2
        bax = D[3] - D[0]; bay = D[4] - D[1]; baz = D[5] - D[2]
        l2 = bax * bax + bay * bay + baz * baz
        rr = D[6] - D[7]
        a2 = l2 - rr * rr
        il2 = 1.0 / l2
        pax = x - D[0]; pay = y - D[1]; paz = z - D[2]
        yy = pax * bax + pay * bay + paz * baz
        zz = yy - l2
        qx = pax * l2 - bax * yy; qy = pay * l2 - bay * yy; qz = paz * l2 - baz * yy
        x2 = qx * qx + qy * qy + qz * qz
        y2 = yy * yy * l2
        z2 = zz * zz * l2
        sr = 1.0 if rr > 0 else (-1.0 if rr < 0 else 0.0)
        k = sr * rr * rr * x2
        sz = 1.0 if zz > 0 else -1.0
        sy = 1.0 if yy > 0 else -1.0
        if sz * a2 * z2 > k:
            return np.sqrt(x2 + z2) * il2 - D[7]
        if sy * a2 * y2 < k:
            return np.sqrt(x2 + y2) * il2 - D[6]
        return (np.sqrt(x2 * a2 * il2) + yy * rr) * il2 - D[6]
    else:
        # swept section along a curve
        p = D[2]
        s_first = int(D[0]); s_last = s_first + int(D[1]) - 2
        best = 1e9
        fsu = 0.0; fmn = 0.0
        cex = 1.0 if p <= 2.0 else 2.0 ** (0.5 - 1.0 / p)      # corners of blocky sections reach past the half-width
        for s in range(sa, sb):
            ax = P.cp[s, 0]; ay = P.cp[s, 1]; az = P.cp[s, 2]
            dx = P.cp[s + 1, 0] - ax; dy = P.cp[s + 1, 1] - ay; dz = P.cp[s + 1, 2] - az
            l2 = dx * dx + dy * dy + dz * dz + 1e-12
            px = x - ax; py = y - ay; pz = z - az
            tt = (px * dx + py * dy + pz * dz) / l2
            if tt < 0: tt = 0.0
            elif tt > 1: tt = 1.0
            vx = px - tt * dx; vy = py - tt * dy; vz = pz - tt * dz
            a = P.ca[s] + tt * (P.ca[s + 1] - P.ca[s])
            b = P.cbb[s] + tt * (P.cbb[s + 1] - P.cbb[s])
            ds = np.sqrt(vx * vx + vy * vy + vz * vz)
            mx = a if a > b else b
            if ds - mx * cex > best:
                continue
            nx = P.cn[s, 0] + tt * (P.cn[s + 1, 0] - P.cn[s, 0])
            ny = P.cn[s, 1] + tt * (P.cn[s + 1, 1] - P.cn[s, 1])
            nz = P.cn[s, 2] + tt * (P.cn[s + 1, 2] - P.cn[s, 2])
            bx = P.cb[s, 0] + tt * (P.cb[s + 1, 0] - P.cb[s, 0])
            by = P.cb[s, 1] + tt * (P.cb[s + 1, 1] - P.cb[s, 1])
            bz = P.cb[s, 2] + tt * (P.cb[s + 1, 2] - P.cb[s, 2])
            su = vx * nx + vy * ny + vz * nz
            u = abs(su)
            v = abs(vx * bx + vy * by + vz * bz)
            w2 = ds * ds - u * u - v * v
            w = np.sqrt(w2) if w2 > 0 else 0.0
            mn = a if a < b else b
            if p == 2.0:
                k0 = np.sqrt((u / a) ** 2 + (v / b) ** 2 + (w / mn) ** 2)
                k1 = np.sqrt((u / (a * a)) ** 2 + (v / (b * b)) ** 2 + (w / (mn * mn)) ** 2)
                d = -mn if k1 < 1e-9 else k0 * (k0 - 1.0) / k1
            else:
                au = u / a; av = v / b
                ss = au ** p + av ** p
                if ss < 1e-9:
                    q = 0.0; g = 1.0 / mn
                else:
                    q = ss ** (1.0 / p)
                    f = q ** (1.0 - p)
                    gu = (au ** (p - 1)) / a if au > 1e-7 else 0.0
                    gv = (av ** (p - 1)) / b if av > 1e-7 else 0.0
                    g = f * np.sqrt(gu * gu + gv * gv)
                if w > 0.0:
                    wn = w / mn
                    q2 = np.sqrt(q * q + wn * wn)
                    g = np.sqrt((q * g) ** 2 + (wn / mn) ** 2) / max(q2, 1e-9)
                    q = q2
                d = (q - 1.0) / max(g, 1e-6)
                if d < -mn: d = -mn
            if d < best:
                best = d; fsu = su / a; fmn = a if a < b else b
        if D[3] != 0.0:
            if fsu > 1.0: fsu = 1.0
            if fsu < -1.0: fsu = -1.0
            c = np.cos(np.pi * D[4] * fsu + D[5])
            best += D[3] * fmn * (1.0 - np.sqrt(c * c * .97 + .03)) if D[3] > 0 else -D[3] * fmn * (0.5 - 0.5 * c)
        return best


@njit(fastmath=True, cache=True)
def ev_all(x, y, z, P):
    cur = 1e3
    for gi in range(P.gs.shape[0]):
        s = P.gs[gi]; e = P.ge[gi]
        gd = 1e3
        for i in range(s, e):
            s0 = int(P.pd[i, 0]) if P.pt[i] == SWEEP else 0
            n0 = int(P.pd[i, 1]) - 1 if P.pt[i] == SWEEP else 0
            d = ev_prim(i, x, y, z, P, s0, s0 + n0)
            gd = combine(gd, d, P.pop[i], P.pk[i], P.pg[i], P.pw[i])
        cur = combine(cur, gd, P.gop[gi], P.gk[gi], P.gg[gi], P.gw[gi])
    return cur


@njit(fastmath=True, cache=True)
def cull(cx, cy, cz, R, band, P, gl, pl, ps, qa, qb):
    """active groups gl, active prims pl (sweep segment ranges qa, qb) with offsets ps. returns ng"""
    ng = 0; npn = 0
    for gi in range(P.gs.shape[0]):
        b = P.gbs[gi]
        gm = P.gk[gi]
        if P.gg[gi] != 0.0:
            gm = max(gm, 3.0 * P.gw[gi])
        lb = np.sqrt((cx - b[0]) ** 2 + (cy - b[1]) ** 2 + (cz - b[2]) ** 2) - b[3] - R
        if lb > band + 1.5 * gm + 0.03 + 0.1:
            continue
        st = npn
        for i in range(P.gs[gi], P.ge[gi]):
            q = P.pbs[i]
            pm = P.pk[i]
            if P.pg[i] != 0.0:
                pm = max(pm, 3.0 * P.pw[i])
            lim = band + 1.5 * max(pm, gm) + 0.03
            lb = np.sqrt((cx - q[0]) ** 2 + (cy - q[1]) ** 2 + (cz - q[2]) ** 2) - q[3] - R
            if lb > lim:
                continue
            a0 = 0; b0 = 0
            if P.pt[i] == SWEEP:
                s0 = int(P.pd[i, 0]); n = int(P.pd[i, 1])
                a0 = -1
                ex = 1.0 if P.pd[i, 2] <= 2 else 1.42
                for s in range(s0, s0 + n - 1):
                    dx = P.cp[s + 1, 0] - P.cp[s, 0]; dy = P.cp[s + 1, 1] - P.cp[s, 1]; dz = P.cp[s + 1, 2] - P.cp[s, 2]
                    l2 = dx * dx + dy * dy + dz * dz + 1e-12
                    px = cx - P.cp[s, 0]; py = cy - P.cp[s, 1]; pz = cz - P.cp[s, 2]
                    t = (px * dx + py * dy + pz * dz) / l2
                    if t < 0: t = 0.0
                    elif t > 1: t = 1.0
                    dd = np.sqrt((px - t * dx) ** 2 + (py - t * dy) ** 2 + (pz - t * dz) ** 2)
                    mr = max(max(P.ca[s], P.cbb[s]), max(P.ca[s + 1], P.cbb[s + 1])) * ex
                    if dd - mr - R <= lim:
                        if a0 < 0:
                            a0 = s
                        b0 = s + 1
                if a0 < 0:
                    continue
            pl[npn] = i; qa[npn] = a0; qb[npn] = b0; npn += 1
        if npn > st:
            gl[ng] = gi; ps[ng] = st; ng += 1
    ps[ng] = npn
    return ng


@njit(fastmath=True, cache=True)
def ev_culled(x, y, z, P, gl, pl, ps, ng, qa, qb):
    cur = 1e3
    for a in range(ng):
        gi = gl[a]
        gd = 1e3
        for j in range(ps[a], ps[a + 1]):
            i = pl[j]
            d = ev_prim(i, x, y, z, P, qa[j], qb[j])
            gd = combine(gd, d, P.pop[i], P.pk[i], P.pg[i], P.pw[i])
        cur = combine(cur, gd, P.gop[gi], P.gk[gi], P.gg[gi], P.gw[gi])
    return cur


@njit(parallel=True, fastmath=True, cache=True)
def block_centers(org, h, B, nx, ny, nz, P):
    out = np.empty((nx, ny, nz), np.float32)
    s = B * h
    for i in prange(nx):
        for j in range(ny):
            for k in range(nz):
                out[i, j, k] = ev_all(org[0] + (i + .5) * s, org[1] + (j + .5) * s, org[2] + (k + .5) * s, P)
    return out


@njit(parallel=True, fastmath=True, cache=True)
def fine_centers(org, h, B, C, cb, P):
    """block-centre distances inside active coarse cells (C blocks per side), with culling"""
    n = cb.shape[0]
    out = np.empty((n, C, C, C), np.float32)
    s = B * h
    nG = P.gs.shape[0]; nP = P.pt.shape[0]
    R = 0.8661 * C * s
    for a in prange(n):
        gl = np.empty(nG, np.int64); pl = np.empty(nP, np.int64); ps = np.empty(nG + 1, np.int64); qa = np.empty(nP, np.int64); qb = np.empty(nP, np.int64)
        ox = org[0] + cb[a, 0] * C * s; oy = org[1] + cb[a, 1] * C * s; oz = org[2] + cb[a, 2] * C * s
        c = .5 * C * s
        ng = cull(ox + c, oy + c, oz + c, R, 2.2 * 0.8661 * s + 0.02, P, gl, pl, ps, qa, qb)
        for i in range(C):
            for j in range(C):
                for k in range(C):
                    out[a, i, j, k] = ev_culled(ox + (i + .5) * s, oy + (j + .5) * s, oz + (k + .5) * s, P, gl, pl, ps, ng, qa, qb)
    return out


@njit(parallel=True, fastmath=True, cache=True)
def eval_blocks(org, h, B, blk, P, band):
    n = blk.shape[0]
    N = B + 1
    out = np.empty((n, N, N, N), np.float32)
    nG = P.gs.shape[0]; nP = P.pt.shape[0]
    R = 0.8661 * B * h
    for a in prange(n):
        gl = np.empty(nG, np.int64); pl = np.empty(nP, np.int64); ps = np.empty(nG + 1, np.int64); qa = np.empty(nP, np.int64); qb = np.empty(nP, np.int64)
        ox = org[0] + blk[a, 0] * B * h; oy = org[1] + blk[a, 1] * B * h; oz = org[2] + blk[a, 2] * B * h
        c = .5 * B * h
        ng = cull(ox + c, oy + c, oz + c, R, band, P, gl, pl, ps, qa, qb)
        for i in range(N):
            for j in range(N):
                for k in range(N):
                    out[a, i, j, k] = ev_culled(ox + i * h, oy + j * h, oz + k * h, P, gl, pl, ps, ng, qa, qb)
    return out


@njit(parallel=True, cache=True)
def unify_faces(B, blk, val, lut):
    """every lattice point shared by several blocks takes the value of one owner -> watertight by construction"""
    n = blk.shape[0]; out = val.copy()
    X, Y, Z = lut.shape
    for a in prange(n):
        bi, bj, bk = blk[a, 0], blk[a, 1], blk[a, 2]
        for i in range(B + 1):
            for j in range(B + 1):
                for k in range(B + 1):
                    if not (i == 0 or i == B or j == 0 or j == B or k == 0 or k == B):
                        continue
                    done = False
                    for dx in (1, 0, -1):
                        if (dx == 1 and i != B) or (dx == -1 and i != 0) or done: continue
                        for dy in (1, 0, -1):
                            if (dy == 1 and j != B) or (dy == -1 and j != 0) or done: continue
                            for dz in (1, 0, -1):
                                if (dz == 1 and k != B) or (dz == -1 and k != 0) or done: continue
                                x = bi + dx; y = bj + dy; z = bk + dz
                                if x < 0 or y < 0 or z < 0 or x >= X or y >= Y or z >= Z: continue
                                b = lut[x, y, z]
                                if b >= 0:
                                    out[a, i, j, k] = val[b, i - dx * B, j - dy * B, k - dz * B]; done = True
    return out


@njit(fastmath=True, cache=True)
def nets_vertices(org, h, B, blk, val):
    n = blk.shape[0]
    idx = -np.ones((n, B, B, B), np.int32)
    cnt = 0
    for a in range(n):
        v = val[a]
        for i in range(B):
            for j in range(B):
                for k in range(B):
                    m = 0
                    for c in range(8):
                        if v[i + (c & 1), j + ((c >> 1) & 1), k + ((c >> 2) & 1)] < 0:
                            m += 1
                    if m != 0 and m != 8:
                        idx[a, i, j, k] = cnt; cnt += 1
    V = np.empty((cnt, 3), np.float64)
    vb = np.empty(cnt, np.int32)
    for a in range(n):
        v = val[a]
        ox = org[0] + blk[a, 0] * B * h; oy = org[1] + blk[a, 1] * B * h; oz = org[2] + blk[a, 2] * B * h
        for i in range(B):
            for j in range(B):
                for k in range(B):
                    q = idx[a, i, j, k]
                    if q < 0:
                        continue
                    sx = 0.; sy = 0.; sz = 0.; m = 0
                    for ax in range(3):
                        for u in range(2):
                            for w in range(2):
                                if ax == 0:
                                    i0, j0, k0, i1, j1, k1 = 0, u, w, 1, u, w
                                elif ax == 1:
                                    i0, j0, k0, i1, j1, k1 = u, 0, w, u, 1, w
                                else:
                                    i0, j0, k0, i1, j1, k1 = u, w, 0, u, w, 1
                                d0 = v[i + i0, j + j0, k + k0]; d1 = v[i + i1, j + j1, k + k1]
                                if (d0 < 0) != (d1 < 0):
                                    t = d0 / (d0 - d1)
                                    sx += i0 + t * (i1 - i0); sy += j0 + t * (j1 - j0); sz += k0 + t * (k1 - k0)
                                    m += 1
                    V[q, 0] = ox + (i + sx / m) * h
                    V[q, 1] = oy + (j + sy / m) * h
                    V[q, 2] = oz + (k + sz / m) * h
                    vb[q] = a
    return idx, V, vb


@njit(fastmath=True, cache=True)
def nets_quads(B, blk, val, idx, lut):
    n = blk.shape[0]

    def cell(a, i, j, k):
        bi, bj, bk = blk[a, 0], blk[a, 1], blk[a, 2]
        if i < 0: i += B; bi -= 1
        if j < 0: j += B; bj -= 1
        if k < 0: k += B; bk -= 1
        if bi < 0 or bj < 0 or bk < 0:
            return -1
        b = lut[bi, bj, bk]
        if b < 0:
            return -1
        return idx[b, i, j, k]

    cnt = 0
    miss = 0
    q = 0
    F = np.empty((1, 4), np.int32)
    for ps in range(2):
        q = 0
        if ps == 1:
            F = np.empty((cnt, 4), np.int32)
        miss = 0
        for a in range(n):
            v = val[a]
            for i in range(B):
                for j in range(B):
                    for k in range(B):
                        d0 = v[i, j, k] < 0
                        for ax in range(3):
                            if ax == 0:
                                d1 = v[i + 1, j, k] < 0
                            elif ax == 1:
                                d1 = v[i, j + 1, k] < 0
                            else:
                                d1 = v[i, j, k + 1] < 0
                            if d0 == d1:
                                continue
                            if ps == 0:
                                q += 1
                                continue
                            if ax == 0:
                                c0 = cell(a, i, j - 1, k - 1); c1 = cell(a, i, j, k - 1); c2 = cell(a, i, j, k); c3 = cell(a, i, j - 1, k)
                            elif ax == 1:
                                c0 = cell(a, i - 1, j, k - 1); c1 = cell(a, i - 1, j, k); c2 = cell(a, i, j, k); c3 = cell(a, i, j, k - 1)
                            else:
                                c0 = cell(a, i - 1, j - 1, k); c1 = cell(a, i, j - 1, k); c2 = cell(a, i, j, k); c3 = cell(a, i - 1, j, k)
                            if c0 < 0 or c1 < 0 or c2 < 0 or c3 < 0:
                                miss += 1
                                continue
                            if d0:
                                F[q, 0] = c0; F[q, 1] = c1; F[q, 2] = c2; F[q, 3] = c3
                            else:
                                F[q, 0] = c3; F[q, 1] = c2; F[q, 2] = c1; F[q, 3] = c0
                            q += 1
        cnt = q
    return F[:q], miss


@njit(fastmath=True, cache=True)
def grad(x, y, z, e, P, gl, pl, ps, ng, qa, qb):
    gx = ev_culled(x + e, y, z, P, gl, pl, ps, ng, qa, qb) - ev_culled(x - e, y, z, P, gl, pl, ps, ng, qa, qb)
    gy = ev_culled(x, y + e, z, P, gl, pl, ps, ng, qa, qb) - ev_culled(x, y - e, z, P, gl, pl, ps, ng, qa, qb)
    gz = ev_culled(x, y, z + e, P, gl, pl, ps, ng, qa, qb) - ev_culled(x, y, z - e, P, gl, pl, ps, ng, qa, qb)
    return gx, gy, gz


@njit(fastmath=True, cache=True)
def newton(x, y, z, e, m, iters, P, gl, pl, ps, ng, qa, qb):
    gx, gy, gz = grad(x, y, z, e, P, gl, pl, ps, ng, qa, qb)
    l = np.sqrt(gx * gx + gy * gy + gz * gz) + 1e-12
    for it in range(iters):
        d = ev_culled(x, y, z, P, gl, pl, ps, ng, qa, qb)
        s = d * 2.0 * e / l
        s = min(max(s, -m), m)
        x -= s * gx / l; y -= s * gy / l; z -= s * gz / l
        gx, gy, gz = grad(x, y, z, e, P, gl, pl, ps, ng, qa, qb)
        l = np.sqrt(gx * gx + gy * gy + gz * gz) + 1e-12
    return x, y, z, gx / l, gy / l, gz / l


@njit(parallel=True, fastmath=True, cache=True)
def project(V, vb, org, h, B, blk, P, band, iters):
    """Newton projection on the true surface + analytic normals"""
    n = blk.shape[0]
    N = np.empty_like(V)
    order = np.argsort(vb)
    st = np.zeros(n + 1, np.int64)
    for q in range(vb.shape[0]):
        st[vb[q] + 1] += 1
    for a in range(n):
        st[a + 1] += st[a]
    nG = P.gs.shape[0]; nP = P.pt.shape[0]
    R = 0.8661 * B * h + h
    e = 0.35 * h
    for a in prange(n):
        if st[a] == st[a + 1]:
            continue
        gl = np.empty(nG, np.int64); pl = np.empty(nP, np.int64); ps = np.empty(nG + 1, np.int64); qa = np.empty(nP, np.int64); qb = np.empty(nP, np.int64)
        c = .5 * B * h
        ng = cull(org[0] + blk[a, 0] * B * h + c, org[1] + blk[a, 1] * B * h + c, org[2] + blk[a, 2] * B * h + c, R, band, P, gl, pl, ps, qa, qb)
        for o in range(st[a], st[a + 1]):
            q = order[o]
            x, y, z = V[q, 0], V[q, 1], V[q, 2]
            x, y, z, nx, ny, nz = newton(x, y, z, e, .5 * h, iters, P, gl, pl, ps, ng, qa, qb)
            V[q, 0] = x; V[q, 1] = y; V[q, 2] = z
            N[q, 0] = nx; N[q, 1] = ny; N[q, 2] = nz
    return N


@njit(parallel=True, fastmath=True, cache=True)
def eval_points(X, P):
    out = np.empty(X.shape[0], np.float64)
    for i in prange(X.shape[0]):
        out[i] = ev_all(X[i, 0], X[i, 1], X[i, 2], P)
    return out


@njit(parallel=True, fastmath=True, cache=True)
def eval_group_points(X, P, gi, far):
    """distance to one group; points further than `far` from it get `far`"""
    out = np.empty(X.shape[0], np.float64)
    b = P.gbs[gi]
    for q in prange(X.shape[0]):
        x = X[q, 0]; y = X[q, 1]; z = X[q, 2]
        if np.sqrt((x - b[0]) ** 2 + (y - b[1]) ** 2 + (z - b[2]) ** 2) - b[3] > far:
            out[q] = far; continue
        gd = 1e3
        for i in range(P.gs[gi], P.ge[gi]):
            c = P.pbs[i]
            if np.sqrt((x - c[0]) ** 2 + (y - c[1]) ** 2 + (z - c[2]) ** 2) - c[3] > far + P.pk[i]:
                continue
            s0 = int(P.pd[i, 0]) if P.pt[i] == SWEEP else 0
            n0 = int(P.pd[i, 1]) - 1 if P.pt[i] == SWEEP else 0
            d = ev_prim(i, x, y, z, P, s0, s0 + n0)
            gd = combine(gd, d, P.pop[i], P.pk[i], P.pg[i], P.pw[i])
        out[q] = min(gd, far)
    return out


def rotm(rx=0, ry=0, rz=0):
    """degrees, applied X then Y then Z"""
    rx, ry, rz = np.radians([rx, ry, rz])
    cx, sx, cy, sy, cz, sz = np.cos(rx), np.sin(rx), np.cos(ry), np.sin(ry), np.cos(rz), np.sin(rz)
    X = np.array([[1, 0, 0], [0, cx, -sx], [0, sx, cx]])
    Y = np.array([[cy, 0, sy], [0, 1, 0], [-sy, 0, cy]])
    Z = np.array([[cz, -sz, 0], [sz, cz, 0], [0, 0, 1]])
    return Z @ Y @ X


def unit(v):
    v = np.asarray(v, float)
    return v / (np.linalg.norm(v) + 1e-12)


def frame(x=None, y=None, z=None):
    """orthonormal matrix (columns) from one or two axis hints; first given is exact"""
    if y is not None and z is not None:
        Y = unit(y); Z = unit(np.asarray(z) - np.dot(z, Y) * Y); X = np.cross(Y, Z)
    elif x is not None and z is not None:
        X = unit(x); Z = unit(np.asarray(z) - np.dot(z, X) * X); Y = np.cross(Z, X)
    elif x is not None and y is not None:
        X = unit(x); Y = unit(np.asarray(y) - np.dot(y, X) * X); Z = np.cross(X, Y)
    return np.stack([X, Y, Z], 1)


def catmull(P, n, closed=False):
    """centripetal-ish Catmull-Rom through control points; P may have any number of columns"""
    P = np.asarray(P, float)
    if len(P) == 2:
        t = np.linspace(0, 1, n)[:, None]
        return P[0] * (1 - t) + P[1] * t
    Q = np.vstack([2 * P[0] - P[1], P, 2 * P[-1] - P[-2]])
    m = len(P) - 1
    u = np.linspace(0, m, n)
    i = np.minimum(u.astype(int), m - 1)
    t = (u - i)[:, None]
    p0, p1, p2, p3 = Q[i], Q[i + 1], Q[i + 2], Q[i + 3]
    return 0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t ** 2 + (-p0 + 3 * p1 - 3 * p2 + p3) * t ** 3)


def tangents(C):
    T = np.gradient(C, axis=0)
    return T / (np.linalg.norm(T, axis=1)[:, None] + 1e-12)


class Model:
    def __init__(self):
        self.prims = []; self.groups = []; self.curves = []; self.nc = 0
        self.M = np.eye(4); self.S = 1.0; self.stack = []; self.mir = False
        self.names = []

    # ---- transforms
    def push(self, R=None, t=(0, 0, 0), s=1.0):
        self.stack.append((self.M.copy(), self.S))
        A = np.eye(4); A[:3, :3] = (np.eye(3) if R is None else R) * s; A[:3, 3] = t
        self.M = self.M @ A; self.S *= s
        return self

    def pop(self):
        self.M, self.S = self.stack.pop()

    def __enter__(self):
        return self

    def __exit__(self, *a):
        self.pop()

    only_mirror = False

    def _mm(self):
        return [1] if self.only_mirror else ([0, 1] if self.mir else [0])

    def mirror(self, on=True):
        self.mir = on

    def _pt(self, p, m):
        p = np.asarray(p, float)
        if m:
            p = p * np.array([-1, 1, 1])
        return p @ self.M[:3, :3].T + self.M[:3, 3]

    def _dir(self, p, m):
        p = np.asarray(p, float)
        if m:
            p = p * np.array([-1, 1, 1])
        return p @ (self.M[:3, :3].T / self.S)

    # ---- structure
    def group(self, name, op=UNI, k=0.05, g=0.0, w=0.02):
        self.groups.append(dict(name=name, start=len(self.prims), op=op, k=k * self.S, g=g * self.S, w=w * self.S))
        self.names.append(name)

    def _add(self, t, d, bs, op, k, g, w):
        self.prims.append((t, d, bs, op, k * self.S, g * self.S, max(w * self.S, 1e-6)))

    def ell(self, c, r, R=None, p=2.0, op=UNI, k=0.05, g=0.0, w=0.02):
        R = np.eye(3) if R is None else R
        r = np.broadcast_to(np.asarray(r, float), (3,))
        for m in self._mm():
            C = self._pt(c, m); A = self._dir(R.T, m).T
            rr = r * self.S
            d = np.zeros(20); d[0:3] = C; d[3:12] = A.reshape(-1); d[12:15] = rr; d[15] = p
            ex = 1.0 if p <= 2 else 3 ** (0.5 - 1 / p)
            self._add(ELL, d, (*C, rr.max() * ex), op, k, g, w)

    def cone(self, a, b, ra, rb, op=UNI, k=0.05, g=0.0, w=0.02):
        for m in self._mm():
            A = self._pt(a, m); Bp = self._pt(b, m)
            d = np.zeros(20); d[0:3] = A; d[3:6] = Bp; d[6] = ra * self.S; d[7] = rb * self.S
            L = np.linalg.norm(A - Bp)
            self._add(CONE, d, (*((A + Bp) / 2), L / 2 + max(ra, rb) * self.S), op, k, g, w)

    def plane(self, n, c, bs, op=INT, k=0.02):
        """cut by the half-space through c with outward normal n (bs: bounding sphere of the rock)"""
        n = unit(self._dir(n, 0)); c = self._pt(c, 0)
        d = np.zeros(20); d[:3] = n; d[3] = n @ c
        self._add(PLANE, d, (*self._pt(bs[:3], 0), bs[3] * self.S), op, k, 0, .02)

    def sweep(self, pts, a, b=None, up=(0, 0, 1), p=2.0, twist=0.0, n=None, op=UNI, k=0.05, g=0.0, w=0.02, raw=False, flute=None):
        """pts control points; a half width (along N), b half thickness (along `up`), scalars / per-control lists"""
        pts = np.asarray(pts, float); m0 = len(pts)
        a = np.broadcast_to(np.asarray(a, float), (m0,)); b = a if b is None else np.broadcast_to(np.asarray(b, float), (m0,))
        n = n or max(2, (m0 - 1) * 5 + 1)
        if raw:
            C = pts; A = a; Bh = b
        else:
            X = catmull(np.column_stack([pts, a, b]), n)
            C = X[:, :3]; A = np.maximum(X[:, 3], 1e-4); Bh = np.maximum(X[:, 4], 1e-4)
        up = np.asarray(up, float)
        if up.ndim == 1:
            U = np.repeat(up[None], len(C), 0)
        else:
            U = up if len(up) == len(C) else catmull(up, len(C))
        tw = np.radians(np.interp(np.linspace(0, 1, len(C)), np.linspace(0, 1, np.size(twist)), np.atleast_1d(twist)))
        for mm in self._mm():
            Cw = self._pt(C, mm); Uw = self._dir(U, mm)
            T = tangents(Cw)
            Bv = Uw - (Uw * T).sum(1)[:, None] * T
            Bv /= np.linalg.norm(Bv, axis=1)[:, None] + 1e-12
            Nv = np.cross(T, Bv)
            sg = -1 if mm else 1
            c, s = np.cos(tw * sg)[:, None], np.sin(tw * sg)[:, None]
            N2 = c * Nv + s * Bv; B2 = -s * Nv + c * Bv
            d = np.zeros(20); d[0] = self.nc; d[1] = len(C); d[2] = p
            if flute is not None: d[3:6] = flute
            self.curves.append((Cw, N2, B2, A * self.S, Bh * self.S)); self.nc += len(C)
            ctr = (Cw.min(0) + Cw.max(0)) / 2
            ex = 1.0 if p <= 2 else 2 ** (0.5 - 1 / p)
            rad = (np.linalg.norm(Cw - ctr, axis=1) + np.maximum(A, Bh) * self.S * ex).max()
            self._add(SWEEP, d, (*ctr, rad), op, k, g, w)

    def compile(self):
        P = self.prims
        n = len(P)
        gs = [g['start'] for g in self.groups] + [n]
        cur = self.curves or [(np.zeros((1, 3)),) * 3 + (np.ones(1),) * 2]
        gb = []
        for i in range(len(self.groups)):
            B = np.array([P[j][2] for j in range(gs[i], gs[i + 1]) if P[j][3] == UNI]).reshape(-1, 4)
            if len(B) == 0:
                B = np.array([P[j][2] for j in range(gs[i], gs[i + 1])]).reshape(-1, 4)
            lo = (B[:, :3] - B[:, 3:]).min(0); hi = (B[:, :3] + B[:, 3:]).max(0); c = (lo + hi) / 2
            gb.append((*c, (np.linalg.norm(B[:, :3] - c, axis=1) + B[:, 3]).max()))
        self.bounds = None
        ub = np.array([P[j][2] for j in range(n) if P[j][3] == UNI and P[j][0] != PLANE])
        self.lo = (ub[:, :3] - ub[:, 3:]).min(0); self.hi = (ub[:, :3] + ub[:, 3:]).max(0)
        f = lambda x, t=np.float64: np.array(x, dtype=t)
        return Prog(
            f([p[0] for p in P], np.int64), f([p[3] for p in P], np.int64), f([p[4] for p in P]), f([p[5] for p in P]), f([p[6] for p in P]),
            f([p[1] for p in P]), f([p[2] for p in P]),
            f(gs[:-1], np.int64), f(gs[1:], np.int64), f([g['op'] for g in self.groups], np.int64), f([g['k'] for g in self.groups]),
            f([g['g'] for g in self.groups]), f([max(g['w'], 1e-6) for g in self.groups]), f(gb),
            np.concatenate([c[0] for c in cur]), np.concatenate([c[1] for c in cur]), np.concatenate([c[2] for c in cur]),
            np.concatenate([c[3] for c in cur]), np.concatenate([c[4] for c in cur]))

    def mesh(self, h=0.02, lo=None, hi=None, B=8, iters=1, verbose=True):
        import time
        t0 = time.time()
        P = self.compile()
        lo = np.maximum(self.lo - 3 * h, -1e9 if lo is None else np.asarray(lo, float))
        hi = np.minimum(self.hi + 3 * h, 1e9 if hi is None else np.asarray(hi, float))
        dims = np.ceil((hi - lo) / (B * h)).astype(int) + 1
        R = 0.8661 * B * h
        C = 4
        cd = -(-dims // C); dims = cd * C
        cc = block_centers(lo, h * C, B, *cd, P)
        cb = np.argwhere(np.abs(cc) < 2.2 * R * C + 0.012).astype(np.int32)
        fc = fine_centers(lo, h, B, C, cb, P)
        q = np.argwhere(np.abs(fc) < 2.2 * R + 0.012)
        blk = (cb[q[:, 0]] * C + q[:, 1:]).astype(np.int32)
        lut = -np.ones(dims, np.int32); lut[tuple(blk.T)] = np.arange(len(blk))
        t1 = time.time()
        val = eval_blocks(lo, h, B, blk, P, 4 * h)
        val = unify_faces(B, blk, val, lut)
        t2 = time.time()
        idx, V, vb = nets_vertices(lo, h, B, blk, val)
        F, miss = nets_quads(B, blk, val, idx, lut)
        del val, idx
        t3 = time.time()
        N = project(V, vb, lo, h, B, blk, P, 4 * h, iters)
        if verbose:
            print(f'mesh h={h}: {len(self.prims)} prims, blocks {len(blk)}/{np.prod(dims)}, V {len(V)}, F {len(F)}, miss {miss}, {time.time()-t0:.1f}s (blocks {t1-t0:.1f} eval {t2-t1:.1f} nets {t3-t2:.1f} proj {time.time()-t3:.1f})', flush=True)
        self.P = P
        return V, F, N
