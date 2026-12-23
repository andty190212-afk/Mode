"""small software renderer: skinned meshes, textures with mips, normal maps, soft shadows, toon ramp, scrolling ground"""
import numpy as np, math
from numba import njit, prange


@njit(parallel=True, fastmath=True, cache=True)
def skin(V, N, T, J, W, M, Vo, No, To):
    """linear blend skinning; M[b] 3x4"""
    for i in prange(V.shape[0]):
        a = np.zeros((3, 4))
        for k in range(J.shape[1]):
            w = W[i, k]
            if w == 0: continue
            b = J[i, k]
            for r in range(3):
                for c in range(4): a[r, c] += w * M[b, r, c]
        for r in range(3):
            Vo[i, r] = a[r, 0] * V[i, 0] + a[r, 1] * V[i, 1] + a[r, 2] * V[i, 2] + a[r, 3]
            No[i, r] = a[r, 0] * N[i, 0] + a[r, 1] * N[i, 1] + a[r, 2] * N[i, 2]
            To[i, r] = a[r, 0] * T[i, 0] + a[r, 1] * T[i, 1] + a[r, 2] * T[i, 2]
        To[i, 3] = T[i, 3]


@njit(parallel=True, fastmath=True, cache=True)
def raster(S, T, cull, W, H, NB, zb, tid, b0, b1):
    """S: x y (pixels) 1/w per vertex (1/w<=0: behind). larger 1/w wins"""
    nt = T.shape[0]
    y0 = np.empty(nt, np.int32); y1 = np.empty(nt, np.int32)
    for t in prange(nt):
        a, b, c = T[t]
        if S[a, 2] <= 0 or S[b, 2] <= 0 or S[c, 2] <= 0:
            y0[t] = 1; y1[t] = 0; continue
        ar = (S[b, 0] - S[a, 0]) * (S[c, 1] - S[a, 1]) - (S[b, 1] - S[a, 1]) * (S[c, 0] - S[a, 0])
        if ar == 0 or (cull[t] and ar > 0):
            y0[t] = 1; y1[t] = 0; continue
        lo = min(S[a, 1], S[b, 1], S[c, 1]); hi = max(S[a, 1], S[b, 1], S[c, 1])
        y0[t] = max(0, int(math.ceil(lo - .5))); y1[t] = min(H - 1, int(math.floor(hi - .5)))
    bh = (H + NB - 1) // NB
    for bd in prange(NB):
        r0 = bd * bh; r1 = min(H, r0 + bh) - 1
        for t in range(nt):
            if y1[t] < y0[t] or y1[t] < r0 or y0[t] > r1: continue
            a, b, c = T[t]
            xa, ya, wa = S[a, 0], S[a, 1], S[a, 2]; xb, yb, wb = S[b, 0], S[b, 1], S[b, 2]; xc, yc, wc = S[c, 0], S[c, 1], S[c, 2]
            ar = (xb - xa) * (yc - ya) - (yb - ya) * (xc - xa); ia = 1.0 / ar
            xl = max(0, int(math.ceil(min(xa, xb, xc) - .5))); xr = min(W - 1, int(math.floor(max(xa, xb, xc) - .5)))
            if xl > xr: continue
            for y in range(max(r0, y0[t]), min(r1, y1[t]) + 1):
                py = y + .5
                for x in range(xl, xr + 1):
                    px = x + .5
                    u = ((xb - px) * (yc - py) - (yb - py) * (xc - px)) * ia
                    if u < 0: continue
                    v = ((xc - px) * (ya - py) - (yc - py) * (xa - px)) * ia
                    if v < 0: continue
                    w = 1.0 - u - v
                    if w < 0: continue
                    iz = u * wa + v * wb + w * wc
                    if iz > zb[y, x]:
                        zb[y, x] = iz; tid[y, x] = t; b0[y, x] = u * wa / iz; b1[y, x] = v * wb / iz


@njit(fastmath=True, cache=True)
def samp(tex, off, tw, th, u, v, o):
    u = u - math.floor(u); v = v - math.floor(v)
    x = u * tw - .5; y = v * th - .5
    xi = int(math.floor(x)); yi = int(math.floor(y)); fx = x - xi; fy = y - yi
    x0 = xi % tw; x1 = (xi + 1) % tw; y0 = yi % th; y1 = (yi + 1) % th
    p00 = off + (y0 * tw + x0) * 4; p01 = off + (y0 * tw + x1) * 4; p10 = off + (y1 * tw + x0) * 4; p11 = off + (y1 * tw + x1) * 4
    for c in range(4):
        o[c] = (tex[p00 + c] * (1 - fx) + tex[p01 + c] * fx) * (1 - fy) + (tex[p10 + c] * (1 - fx) + tex[p11 + c] * fx) * fy


@njit(fastmath=True, cache=True)
def shadow(P, sm, L, sR, res, nl):
    x = (P[0] * sR[0, 0] + P[1] * sR[0, 1] + P[2] * sR[0, 2] + sR[0, 3]) * res; y = (P[0] * sR[1, 0] + P[1] * sR[1, 1] + P[2] * sR[1, 2] + sR[1, 3]) * res
    z = P[0] * sR[2, 0] + P[1] * sR[2, 1] + P[2] * sR[2, 2] + sR[2, 3]
    xi = int(math.floor(x - .5)); yi = int(math.floor(y - .5)); fx = x - .5 - xi; fy = y - .5 - yi; s = 0.0; wt = 0.0; tl = 1.2 / (math.sqrt(sR[0, 0] ** 2 + sR[0, 1] ** 2 + sR[0, 2] ** 2) * res)
    for j in range(-1, 3):
        for i in range(-1, 3):
            wx = (1 - fx if i == -1 else (fx if i == 2 else 1.0)); wy = (1 - fy if j == -1 else (fy if j == 2 else 1.0)); w = wx * wy; wt += w
            a = xi + i; b = yi + j
            if a < 0 or b < 0 or a >= res or b >= res: s += w; continue
            if sm[b, a] < z + tl: s += w
    return s / wt


@njit(parallel=True, fastmath=True, cache=True)
def shade(W, H, zb, tid, b0, b1, T, V, N, TG, UV, mat, mp, tex, toff, tdim, cam, Rc, f, asp, key, kc, sm, sR, res, amb, rim, img, gz, gcol, scroll, grid, bgc, lod):
    """mp per material: r g b rough metal emis toon normalstr | tex index base, normal (-1 none), emissive tex"""
    cx, cy, cz = cam; txl = 1 / (math.sqrt(sR[0, 0] ** 2 + sR[0, 1] ** 2 + sR[0, 2] ** 2) * res)
    for y in prange(H):
        o = np.zeros(4); P = np.zeros(3); E = np.zeros(3)
        for x in range(W):
            nx = (2 * (x + .5) / W - 1) * asp / f; ny = (1 - 2 * (y + .5) / H) / f
            dx = Rc[0, 0] * nx + Rc[0, 1] * ny - Rc[0, 2]; dy = Rc[1, 0] * nx + Rc[1, 1] * ny - Rc[1, 2]; dz = Rc[2, 0] * nx + Rc[2, 1] * ny - Rc[2, 2]
            l = math.sqrt(dx * dx + dy * dy + dz * dz); dx /= l; dy /= l; dz /= l
            t = tid[y, x]
            if t < 0:
                v = (y + .5) / H; r2 = ((x + .5) / W - .5) ** 2 * 1.6 + (v - .45) ** 2
                g = math.exp(-r2 * 3.2); r, gg, b = bgc[0, 0] + (bgc[1, 0] - bgc[0, 0]) * g, bgc[0, 1] + (bgc[1, 1] - bgc[0, 1]) * g, bgc[0, 2] + (bgc[1, 2] - bgc[0, 2]) * g
                if dz < -1e-4 and cz > gz:
                    s = (gz - cz) / dz; gx = cx + dx * s; gy = cy + dy * s; fade = math.exp(-((gx * gx + gy * gy) / (grid[2] * grid[2])))
                    if fade > .004:
                        P[0] = gx; P[1] = gy; P[2] = gz; sh = shadow(P, sm, key, sR, res, 1.0)
                        X = (gx - scroll[0]); Y = (gy - scroll[1]); cs, sn = math.cos(scroll[2]), math.sin(scroll[2]); X, Y = cs * X + sn * Y, -sn * X + cs * Y
                        X /= grid[0]; Y /= grid[0]
                        w = max(.012, s * .0011 / grid[0]) ; a = abs(X - round(X)); b_ = abs(Y - round(Y)); ln = max(0.0, 1 - min(a, b_) / w) * min(1.0, .012 / w + .25)
                        ch = .035 if (int(math.floor(X)) + int(math.floor(Y))) % 2 == 0 else 0.0
                        lum = (.34 + .66 * sh); q = 1 + ch * 2.2 + ln * .75
                        r = r * (1 - fade) + gcol[0] * lum * q * fade; gg = gg * (1 - fade) + gcol[1] * lum * q * fade; b = b * (1 - fade) + gcol[2] * lum * q * fade
                img[y, x, 0] = r; img[y, x, 1] = gg; img[y, x, 2] = b; continue
            a, b_, c = T[t]; u0 = b0[y, x]; u1 = b1[y, x]; u2 = 1 - u0 - u1; m = mat[t]
            n0 = u0 * N[a, 0] + u1 * N[b_, 0] + u2 * N[c, 0]; n1 = u0 * N[a, 1] + u1 * N[b_, 1] + u2 * N[c, 1]; n2 = u0 * N[a, 2] + u1 * N[b_, 2] + u2 * N[c, 2]
            l = 1 / (math.sqrt(n0 * n0 + n1 * n1 + n2 * n2) + 1e-12); n0 *= l; n1 *= l; n2 *= l
            for q in range(3): P[q] = u0 * V[a, q] + u1 * V[b_, q] + u2 * V[c, q]
            uu = u0 * UV[a, 0] + u1 * UV[b_, 0] + u2 * UV[c, 0]; vv = u0 * UV[a, 1] + u1 * UV[b_, 1] + u2 * UV[c, 1]
            r, g, b = mp[m, 0], mp[m, 1], mp[m, 2]; rough = mp[m, 3]; em = mp[m, 5]; toon = mp[m, 6]; mt = mp[m, 4]
            ti = int(mp[m, 8]); ao = 1.0
            if ti >= 0:
                lv = lod[t] if lod[t] < tdim[ti, 0] - 1 else tdim[ti, 0] - 1
                if lv < 0: lv = 0
                w_ = max(1, tdim[ti, 1] >> lv); h_ = max(1, tdim[ti, 2] >> lv); samp(tex, toff[ti, lv], w_, h_, uu, vv, o)
                r *= (o[0] / 255) ** 2.2; g *= (o[1] / 255) ** 2.2; b *= (o[2] / 255) ** 2.2
            E[0] = em * r; E[1] = em * g; E[2] = em * b; oi = int(mp[m, 10]); ei = int(mp[m, 11])
            if oi >= 0:                                                                        # occlusion, roughness, metal of every texel
                lv = lod[t] if lod[t] < tdim[oi, 0] - 1 else tdim[oi, 0] - 1
                if lv < 0: lv = 0
                w_ = max(1, tdim[oi, 1] >> lv); h_ = max(1, tdim[oi, 2] >> lv); samp(tex, toff[oi, lv], w_, h_, uu, vv, o); ao = o[0] / 255; rough = max(.045, o[1] / 255); mt = o[2] / 255
            if ei >= 0:
                lv = lod[t] if lod[t] < tdim[ei, 0] - 1 else tdim[ei, 0] - 1
                if lv < 0: lv = 0
                w_ = max(1, tdim[ei, 1] >> lv); h_ = max(1, tdim[ei, 2] >> lv); samp(tex, toff[ei, lv], w_, h_, uu, vv, o); E[0] = em * (o[0] / 255) ** 2.2; E[1] = em * (o[1] / 255) ** 2.2; E[2] = em * (o[2] / 255) ** 2.2
            g0, g1, g2 = n0, n1, n2
            ni = int(mp[m, 9])
            if ni >= 0:
                lv = lod[t] if lod[t] < tdim[ni, 0] - 1 else tdim[ni, 0] - 1
                if lv < 0: lv = 0
                w_ = max(1, tdim[ni, 1] >> lv); h_ = max(1, tdim[ni, 2] >> lv); samp(tex, toff[ni, lv], w_, h_, uu, vv, o)
                a0 = (o[0] / 127.5 - 1) * mp[m, 7]; a1 = (o[1] / 127.5 - 1) * mp[m, 7]; a2 = o[2] / 127.5 - 1
                t0 = u0 * TG[a, 0] + u1 * TG[b_, 0] + u2 * TG[c, 0]; t1 = u0 * TG[a, 1] + u1 * TG[b_, 1] + u2 * TG[c, 1]; t2 = u0 * TG[a, 2] + u1 * TG[b_, 2] + u2 * TG[c, 2]
                l = 1 / (math.sqrt(t0 * t0 + t1 * t1 + t2 * t2) + 1e-12); t0 *= l; t1 *= l; t2 *= l; sg = TG[a, 3]
                k0 = (n1 * t2 - n2 * t1) * sg; k1 = (n2 * t0 - n0 * t2) * sg; k2 = (n0 * t1 - n1 * t0) * sg
                n0, n1, n2 = a0 * t0 + a1 * k0 + a2 * n0, a0 * t1 + a1 * k1 + a2 * n1, a0 * t2 + a1 * k2 + a2 * n2
                l = 1 / (math.sqrt(n0 * n0 + n1 * n1 + n2 * n2) + 1e-12); n0 *= l; n1 *= l; n2 *= l
            sd = 1.0
            if g0 * dx + g1 * dy + g2 * dz > 0: n0 = -n0; n1 = -n1; n2 = -n2; g0 = -g0; g1 = -g1; g2 = -g2; sd = -1.0
            nl = n0 * key[0] + n1 * key[1] + n2 * key[2]; gl = g0 * key[0] + g1 * key[1] + g2 * key[2]
            sh = 0.0
            if nl > 0 and gl > -.30:                                                          # the shadow is looked up from the rounded surface the normals describe, not from the flat triangle, so no facets show where light turns into shade
                d0_ = 0.0; e0 = 0.0; e1 = 0.0; e2 = 0.0
                for q in range(3):
                    v_ = a if q == 0 else (b_ if q == 1 else c); w_u = u0 if q == 0 else (u1 if q == 1 else u2); d0_ = sd * ((P[0] - V[v_, 0]) * N[v_, 0] + (P[1] - V[v_, 1]) * N[v_, 1] + (P[2] - V[v_, 2]) * N[v_, 2])
                    if d0_ < 0: d0_ *= w_u * sd; e0 -= d0_ * N[v_, 0]; e1 -= d0_ * N[v_, 1]; e2 -= d0_ * N[v_, 2]
                P[0] += e0; P[1] += e1; P[2] += e2
                bias = txl * (2.4 + 7 * (1 - (gl if gl > 0 else 0.0))); P[0] += g0 * bias; P[1] += g1 * bias; P[2] += g2 * bias; sh = shadow(P, sm, key, sR, res, gl)
            if toon > 0:
                x_ = nl * sh if nl > 0 else 0.0
                k = (x_ - .10) / .05; k = 0.0 if k < 0 else (1.0 if k > 1 else k)
                li = toon + (1 - toon) * k; fr = 1 + (n0 * dx + n1 * dy + n2 * dz); rm = 0.0
                img[y, x, 0] = r * li * 1.02 + E[0]; img[y, x, 1] = g * li + E[1]; img[y, x, 2] = b * (li + (1 - k) * .06) + E[2]; continue
            nv = max(.03, -(n0 * dx + n1 * dy + n2 * dz)); al = max(.02, rough * rough); a2_ = al * al; kk = (rough + 1) ** 2 / 8
            s0 = 0.0; s1 = 0.0; d1 = 0.0; f1 = 0.0; f2 = 0.0
            for ls in range(2):
                if ls == 0: lx, ly, lz = key[0], key[1], key[2]; vis = sh
                else: lx, ly, lz = rim[0], rim[1], rim[2]; vis = 1.0 if gl <= 0 else 1.0
                q0 = n0 * lx + n1 * ly + n2 * lz
                if q0 <= 0 or vis <= 0: continue
                hx = lx - dx; hy = ly - dy; hz = lz - dz; l = 1 / math.sqrt(hx * hx + hy * hy + hz * hz); nh = max(0.0, (n0 * hx + n1 * hy + n2 * hz) * l); vh = max(0.0, -(dx * hx + dy * hy + dz * hz) * l)
                dd = nh * nh * (a2_ - 1) + 1; D = a2_ / (3.14159 * dd * dd + 1e-7); Gg = 1 / ((q0 * (1 - kk) + kk) * (nv * (1 - kk) + kk) * 4 + 1e-6); fr = (1 - vh) ** 5
                if ls == 0: d1 = q0 * vis; s0 = min(D * Gg * q0 * vis, 40.0); f1 = fr
                else: s1 = min(D * Gg * q0, 40.0); f2 = fr; up2 = q0
            q0 = max(0.0, n0 * rim[0] + n1 * rim[1] + n2 * rim[2])
            up = .5 + .5 * n2; rz = dz - 2 * (n0 * dx + n1 * dy + n2 * dz) * n2; ur = .5 + .5 * rz; ur = ur * (1 - rough * .5) + .5 * rough * .5 + .25 * rough * up; fe = (1 - nv) ** 5 * (1 - rough * .75)
            for q in range(3):
                al_ = r if q == 0 else (g if q == 1 else b); f0 = .04 * (1 - mt) + al_ * mt; am = (amb[0, q] * (1 - up) + amb[1, q] * up) * ao; ae = (amb[0, q] * (1 - ur) + amb[1, q] * ur * (.6 + .9 * ur)) * ao
                img[y, x, q] = al_ * (1 - mt) * (kc[q] * d1 + am + rim[3 + q] * q0) + 3.14159 * .33 * (kc[q] * s0 * (f0 + (1 - f0) * f1) + rim[3 + q] * s1 * (f0 + (1 - f0) * f2)) + ae * (f0 + (1 - f0) * fe) * 1.1 + E[q]


@njit(parallel=True, fastmath=True, cache=True)
def tri_lod(S, T, UV, mat, mp, tdim, lod):
    for t in prange(T.shape[0]):
        ti = int(mp[mat[t], 8])
        if ti < 0: ti = int(mp[mat[t], 9])
        if ti < 0: lod[t] = 0; continue
        a, b, c = T[t]
        s = abs((S[b, 0] - S[a, 0]) * (S[c, 1] - S[a, 1]) - (S[b, 1] - S[a, 1]) * (S[c, 0] - S[a, 0]))
        u = abs((UV[b, 0] - UV[a, 0]) * (UV[c, 1] - UV[a, 1]) - (UV[b, 1] - UV[a, 1]) * (UV[c, 0] - UV[a, 0])) * tdim[ti, 1] * tdim[ti, 2]
        q = u / max(s, .05); lod[t] = 0 if q <= 1.3 else int(.5 * math.log2(q) + .35)


def srgb(x):
    return np.clip(x, 0, 1) ** (1 / 2.2)


class Renderer:
    """scene is a set of merged arrays; textures are uint8 RGBA"""
    def __init__(self):
        self.tex = []; self.mats = []

    def texture(self, im):
        im = np.asarray(im)
        if im.shape[2] == 3: im = np.dstack([im, np.full(im.shape[:2], 255, np.uint8)])
        self.tex.append(im.astype(np.uint8)); return len(self.tex) - 1

    def material(self, col=(.8, .8, .8), rough=.6, metal=0, emis=0, toon=0, nstr=1.0, tex=-1, ntex=-1, otex=-1, etex=-1):
        self.mats.append([*col, rough, metal, emis, toon, nstr, tex, ntex, otex, etex]); return len(self.mats) - 1

    def freeze(self):
        off, dim, data, o = [], [], [], 0
        for im in self.tex:
            lv = []; h, w = im.shape[:2]; n = 0; a = im.astype(np.float32)
            while True:
                lv.append(o); data.append(np.clip(a + .5, 0, 255).astype(np.uint8).ravel()); o += a.shape[0] * a.shape[1] * 4; n += 1
                if min(a.shape[:2]) <= 4 or n >= 12: break
                a = (a[0::2, 0::2] + a[1::2, 0::2] + a[0::2, 1::2] + a[1::2, 1::2]) / 4
            off.append(lv + [0] * (12 - n)); dim.append([n, w, h])
        self._tex = np.concatenate(data) if data else np.zeros(4, np.uint8)
        self._off = np.array(off or [[0] * 12], np.int64); self._dim = np.array(dim or [[1, 1, 1]], np.int64); self._mp = np.array(self.mats, np.float64)

    def draw(self, V, N, TG, UV, T, mat, cam, tgt, W, H, fov=35., ss=1, key=(-.45, -.62, .75), kc=(2.7, 2.6, 2.45), amb=((.16, .15, .17), (.42, .45, .52)), rim=(.5, .75, .35, .9, .8, .7), ground=0., gcol=(.10, .105, .115),
             scroll=(0, 0, 0), grid=(1., 0, 14.), bg=((.018, .019, .023), (.085, .088, .10)), cull=None, sres=1536, ext=None, center=None, raw=False, up=(0, 0, 1), shadow_=None):
        W2, H2 = W * ss, H * ss
        cam = np.asarray(cam, float); d = cam - np.asarray(tgt, float); z = d / np.linalg.norm(d); x = np.cross(up, z); x /= np.linalg.norm(x); y = np.cross(z, x); R = np.stack([x, y, z], 1)
        f = 1 / math.tan(math.radians(fov) / 2); asp = W / H
        Q = (V - cam) @ R; w = -Q[:, 2]; iw = np.where(w > .05, 1 / np.maximum(w, .05), -1.0)
        S = np.stack([(Q[:, 0] * iw * f / asp * .5 + .5) * W2, (.5 - Q[:, 1] * iw * f * .5) * H2, iw], 1)
        zb = np.zeros((H2, W2), np.float64); tid = np.full((H2, W2), -1, np.int32); b0 = np.zeros((H2, W2), np.float32); b1 = np.zeros((H2, W2), np.float32)
        cu = np.zeros(len(T), np.uint8) if cull is None else cull
        raster(S, T, cu, W2, H2, 24, zb, tid, b0, b1)
        lod = np.zeros(len(T), np.int32); tri_lod(S, T, UV, mat, self._mp, self._dim, lod)
        rim = np.asarray(rim, float).copy(); rim[:3] /= np.linalg.norm(rim[:3])
        k = np.asarray(key, float); k /= np.linalg.norm(k); a = np.cross((0, 0, 1.), k); a /= np.linalg.norm(a); b = np.cross(k, a); L = np.stack([a, b, k])
        if shadow_ is None:
            c = np.asarray(center if center is not None else (V.min(0) + V.max(0)) / 2, float); e = ext if ext else np.linalg.norm(V.max(0) - V.min(0)) * .56
            q = (V - c) @ L.T; s = .5 / e; SS = np.stack([(q[:, 0] * s + .5) * sres, (q[:, 1] * s + .5) * sres, 1000 + q[:, 2]], 1)
            sz = np.zeros((sres, sres)); st = np.full((sres, sres), -1, np.int32); sb = np.zeros((sres, sres), np.float32)
            raster(SS, T, np.zeros(len(T), np.uint8), sres, sres, 24, sz, st, sb, sb.copy()); sm = np.where(st >= 0, sz - 1000, -1e9)
            sR = np.zeros((3, 4)); sR[0, :3] = L[0] * s; sR[0, 3] = .5 - c @ L[0] * s; sR[1, :3] = L[1] * s; sR[1, 3] = .5 - c @ L[1] * s; sR[2, :3] = L[2]; sR[2, 3] = -c @ L[2]
            self.sh = (sm, sR)
        else: sm, sR = shadow_                                                            # the same moment from another side
        img = np.zeros((H2, W2, 3), np.float32)
        shade(W2, H2, zb, tid, b0, b1, T, V, N, TG, UV, mat, self._mp, self._tex, self._off, self._dim, cam, R, f, asp, k, np.asarray(kc, float), sm, sR, sres, np.asarray(amb, float), np.asarray(rim, float), img, ground if ground is not None else -1e9, np.asarray(gcol, float),
              np.asarray(scroll, float), np.asarray(grid, float), np.asarray(bg, float), lod)
        self.last = (tid, zb)
        if raw: return img, tid, zb
        img = img * 1.0; img = img / (1 + np.maximum(img - .75, 0) * .55)
        if ss > 1: img = srgb(img); img = img.reshape(H, ss, W, ss, 3).mean((1, 3)); return (np.clip(img, 0, 1) * 255 + .5).astype(np.uint8)
        return (srgb(img) * 255 + .5).astype(np.uint8)


def quick(V, F, cams, W=500, H=500, col=(.55, .55, .56), N=None, C=None, ss=2, fov=30., rough=.55, **kw):
    """clay preview of a static mesh from several cameras, side by side. cams: (pos, target)"""
    V = np.asarray(V, float); F = np.asarray(F)
    T = np.concatenate([F[:, [0, 1, 2]], F[:, [0, 2, 3]]]) if F.shape[1] == 4 else F
    T = T.astype(np.int32)
    if N is None:
        n = np.cross(V[T[:, 1]] - V[T[:, 0]], V[T[:, 2]] - V[T[:, 0]]); N = np.zeros_like(V)
        for i in range(3): np.add.at(N, T[:, i], n)
        N /= np.linalg.norm(N, axis=1)[:, None] + 1e-20
    r = Renderer()
    UV = np.zeros((len(V), 2)); mat = np.zeros(len(T), np.int32)
    if C is not None:                                                     # vertex colours: a tiny texture palette would alias, so bake to one material per colour cluster
        q = (np.clip(C, 0, 1) * 15 + .5).astype(int); key = q[:, 0] * 256 + q[:, 1] * 16 + q[:, 2]; u, inv = np.unique(key, return_inverse=True)
        for k in u: r.material(((k // 256) / 15, (k // 16 % 16) / 15, (k % 16) / 15), rough)
        mat = inv[T[:, 0]].astype(np.int32)
    else: r.material(col, rough)
    r.freeze(); ims = []
    for p, t in cams: ims.append(r.draw(V, np.asarray(N, float), np.zeros((len(V), 4)), UV, T, mat, p, t, W, H, fov, ss, **kw))
    return np.concatenate(ims, 1)
