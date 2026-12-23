"""sculpt -> game mesh -> atlas -> painted textures, for any character module.
usage: gbuild.py who geo [parts] | mesh parts | uv | tex SIZE [sets] [parts] [mode]"""
import numpy as np, sys, time, pickle, os, importlib, rast
from PIL import Image
import topo as tp


def mesh_part(B, k):
    f, h, tr, uvw, at, mat, mir = B.SPEC[k]; V, T = tp.shell(f(), h, tr, agg=B.AGG.get(k, 5.))
    if mir: V, T = tp.clean(V, T[(V[T][:, :, 0] > 0).all(1)])
    if k in B.CLIP: V, T = tp.clean(V, T[B.CLIP[k](V[T].mean(1))])
    V, T = tp.weld(V, T); return dict(V=V, T=T, uvw=uvw, atlas=at, mat=mat, mirror=mir, cost=B.COST.get(k, 6.), attr=None)


def meshes(B, only=None):
    os.makedirs(B.OUT + '/parts', exist_ok=True)
    for k in B.SPEC:
        if only and k not in only: continue
        t0 = time.time(); p = mesh_part(B, k); pickle.dump(p, open(f'{B.OUT}/parts/{k}.pkl', 'wb')); print(k, len(p['T']), round(time.time() - t0, 1), flush=True)


def gather(B):
    P = {k: pickle.load(open(f'{B.OUT}/parts/{k}.pkl', 'rb')) for k in B.SPEC}
    for name, (gen, uvw, at, mat, mir) in B.SOUPS.items():
        VV, TT, AA, o = [], [], [], 0
        for V, T, A in gen(): VV.append(V); TT.append(T + o); AA.append(A); o += len(V)
        P[name] = dict(V=np.concatenate(VV), T=np.concatenate(TT), attr=np.concatenate(AA), uvw=uvw, atlas=at, mat=mat, mirror=mir, cost=B.COST.get(name, 6.))
    return P


def copies(p): m = p['mirror']; return (1, -1) if m is True or m == 1 else (-1,) if m == 'R' else (1,)


def unwrap(B):
    P = gather(B); t0 = time.time(); n = v = 0
    for k, p in P.items(): N = tp.tnormals(p['V'], p['T']); mp, t, uv, nc = tp.unwrap(p['V'], p['T'], N, p['cost']); p.update(Vw=p['V'], Tw=p['T'], V=p['V'][mp], N=N[mp], T=t, uv=uv * p['uvw'], weld=mp); print(f'{k}: {len(t)} tris {nc} charts', end='; ', flush=True)
    for A in B.SETS:
        ks = [k for k in P if P[k]['atlas'] == A]; s, res = tp.pack([(P[k]['uv'], P[k]['T']) for k in ks]); print('\natlas', A, 'texels per metre', round(s), flush=True)
        for k, (mp, t, uv) in zip(ks, res): p = P[k]; p.update(V=p['V'][mp], N=p['N'][mp], T=t, uv=uv, weld=p['weld'][mp]); p['TG'] = tp.tangent_frames(p['V'], p['T'], p['N'], p['uv'])
    for k, p in P.items(): c = B.TIMES.get(k, len(copies(p))); n += len(p['T']) * c; v += len(p['V']) * c
    print('triangles', n, 'vertices', v, round(time.time() - t0, 1), 's'); pickle.dump(P, open(B.OUT + '/geo.pkl', 'wb'))


def textures(B, size, sets=None, only=None, mode=''):
    from paint import Atlas, occlusion
    P = pickle.load(open(B.OUT + '/geo.pkl', 'rb')); gp = B.painters(mode)
    def soup(names, flip):
        VV, TT, o = [], [], 0
        for k in names:
            p = P[k]
            for s in copies(p): VV.append(p['Vw'] * (s * flip, 1, 1)); TT.append(p['Tw'][:, ::s * flip] + o); o += len(p['Vw'])
        return np.concatenate(VV), np.concatenate(TT)
    for A in sets or B.SETS:
        at = Atlas(size); t0 = time.time(); done = 0
        for k, p in P.items():
            if p['atlas'] != A or (only and k not in only): continue
            fn = None; m = B.SPEC[k][0]() if k in B.SPEC else None
            if k in B.OCC: Vo, To = soup(B.OCC[k], -1 if p['mirror'] == 'R' else 1); far = B.FAR.get(k, .2); fn = lambda X, N, Vo=Vo, To=To, far=far: occlusion(Vo, To, X, N, 28, far)
            if k in getattr(B, 'SPLIT', {}):                                                      # halves of a coat move apart: each is shaded only by itself
                h_ = p['attr'][p['Tw'][:, 0], B.SPLIT[k]]; ho = p['attr'][p['weld']][p['T'][:, 0], B.SPLIT[k]]; Vr, Tr = soup([x for x in B.OCC[k] if x != k], 1)

                def fn(X, N, tri, p=p, h_=h_, ho=ho, Vr=Vr, Tr=Tr, far=far):
                    o = np.zeros(len(X))
                    for v in np.unique(h_): m_ = ho[tri] == v; o[m_] = occlusion(np.concatenate([Vr, p['Vw']]), np.concatenate([Tr, p['Tw'][h_ == v] + len(Vr)]), X[m_], N[m_], 28, far)
                    return o
                fn.tri = True
            def pt(X, n, S, k=k, p=p, m=m): S.update(names=m.names if m else None, attr=p.get('attr'), weld=p['weld'], tris=p['T'], part=k); return gp[k](X, n, S)
            at.part(p['V'], p['T'], p['N'], p['TG'], p['uv'], pt, None if m is None else m.compile(), reach=B.REACH.get(k, .010), occ=fn, e=B.EPS.get(k, .0012), name=k, aomin=getattr(B, 'AOMIN', {}).get(k, 0.), smooth=getattr(B, 'SMOOTH', {}).get(k, 0))
        R = at.finish(max(4, size // 400))
        if only:                                                                                  # only some parts painted anew: the rest stays as it was
            oth = np.zeros((size, size), bool)                                                    # the margin of a new piece must not run over its neighbours
            for k, p in P.items():
                if p['atlas'] == A and k not in only: tid = np.full((size, size), -1, np.int32); U = np.stack([p['uv'][:, 0] * size, p['uv'][:, 1] * size, np.ones(len(p['uv']))], 1); rast.raster(U, p['T'].astype(np.int32), np.zeros(len(p['T']), np.uint8), size, size, 24, np.zeros((size, size)), tid, np.zeros((size, size), np.float32), np.zeros((size, size), np.float32)); oth |= tid >= 0
            for i, q in enumerate(('col', 'orm', 'nrm', 'emi')[:len(R)]): R[i] = np.where(((at.done > 0) & ~oth)[..., None], R[i], np.asarray(Image.open(f'{B.OUT}/{A}{mode}_{q}_{size}.png').convert('RGB')))
        [Image.fromarray(x).save(f'{B.OUT}/{A}{mode}_{q}_{size}.png', compress_level=1) for x, q in zip(R, ('col', 'orm', 'nrm', 'emi'))]; print('set', A + mode, size, round(time.time() - t0, 1), 's', flush=True)


if __name__ == '__main__':
    B = importlib.import_module(sys.argv[1] + '_build'); a = sys.argv[3:]; c = sys.argv[2]; L = lambda i: a[i].split(',') if len(a) > i and a[i] not in ('', '-') else None
    if c == 'mesh': meshes(B, L(0))
    elif c == 'geo': meshes(B, L(0)); unwrap(B)
    elif c == 'uv': unwrap(B)
    else: textures(B, int(a[0]), a[1] if len(a) > 1 and a[1] != '-' else None, L(2), a[3] if len(a) > 3 else '')
