"""sculpt -> game mesh -> atlas -> painted textures. usage: orrik_build.py geo | uv | tex SIZE [AB] [parts]"""
import numpy as np, sys, time, pickle, os
from PIL import Image
import topo as tp, orrik_model as G, orrik_paint as gp
from paint import Atlas, occlusion
OUT = 'out/orrik'; os.makedirs(OUT, exist_ok=True)
half = lambda V, T: tp.clean(V, T[(V[T][:, :, 0] > 0).all(1)])
# name: sculpt, detail of the fine mesh, triangles, texel weight, atlas, material, mirrored half
SPEC = dict(femur=(G.femur_model, .0095, 1550, 1.10, 'A', 'shell', 0), tibia=(G.tibia_model, .0085, 1550, 1.10, 'A', 'shell', 0), claw=(G.claw_model, .0080, 520, 1.05, 'A', 'shell', 0), joint=(G.joint_model, .011, 420, .60, 'A', 'shell', 0), thorax=(G.thorax_model, .0125, 7000, .72, 'A', 'shell', 0), sac=(G.sac_model, .018, 4200, .70, 'A', 'venom', 0), cage=(G.cage_model, .0105, 12500, .80, 'A', 'shell', 0),
            chest=(G.chest_model, .0095, 2000, .90, 'B', 'man', 0), coat=(G.coat_model, .0078, 4200, 1.05, 'B', 'man', 0), collar=(G.collar_model, .0060, 1900, 1.25, 'B', 'man', 0), sleeve=(lambda: G.sleeve_cut(G.sleeve_model()), .0080, 3400, 1.10, 'B', 'man', 1), forearm=(G.forearm_model, .0095, 900, .80, 'B', 'man', 1), bracer=(G.bracer_model, .0072, 2600, 1.25, 'B', 'man', 1), pauldron=(G.pauldron_model, .0080, 3800, 1.25, 'B', 'man', 1),
            hand=(lambda: G.hands_model()[0], .0068, 7600, 1.75, 'B', 'man', 1), mask=(G.mask_model, .0058, 6600, 2.60, 'B', 'man', 0), lens=(G.lens_model, .0050, 520, 1.60, 'B', 'glow', 1), rim=(G.rim_model, .0040, 1400, 1.60, 'B', 'brass', 1), belt=(G.belt_model, .0055, 1700, 1.05, 'B', 'man', 0), glass=(G.glass_model, .0045, 1000, 1.30, 'B', 'glow', 1), cap=(G.cap_model, .0036, 2300, 1.40, 'B', 'brass', 1), fang=(G.fang_model, .0058, 1500, 1.60, 'B', 'man', 1), fang2=(G.fang2_model, .0052, 700, 1.50, 'B', 'man', 1))
MODEL = {k: v[0] for k, v in SPEC.items()}
PAINT = {k: getattr(gp, dict(rim='brass', cap='brass').get(k, k)) for k in list(SPEC) + ['strips', 'quills', 'palps']}


def geometry(only=None):
    t0 = time.time()
    try: P = pickle.load(open(OUT + '/raw.pkl', 'rb')) if only else {}
    except Exception: P = {}
    for k, (f, h, tr, uvw, at, mat, mir) in SPEC.items():
        if only and k not in only: continue
        V, T = tp.shell(f(), h, tr); V, T = half(V, T) if mir else (V, T); V, T = tp.weld(V, T); P[k] = dict(V=V, T=T, uvw=uvw, atlas=at, mat=mat, mirror=bool(mir), cost=8. if k in ('cage', 'thorax', 'sac') else 6., attr=None); print(k, len(T), round(time.time() - t0, 1), flush=True)
    def soup(L, name, uvw, at, mat, mir):
        VV, TT, AA, o = [], [], [], 0
        for V, T, A in L: VV.append(V); TT.append(tp.orient(V, T) if name != 'strips' else T); AA.append(A); TT[-1] = TT[-1] + o; o += len(V)
        P[name] = dict(V=np.concatenate(VV), T=np.concatenate(TT), attr=np.concatenate(AA), uvw=uvw, atlas=at, mat=mat, mirror=mir, cost=6.); print(name, len(P[name]['T']))
    def tb(Q, r, ns, n, i): V, T = G.tube(Q, r, ns, n); a = np.append(np.repeat(np.linspace(0, 1, n), ns), 1.); return V, T, np.stack([a, np.full(len(V), i)], 1)
    L = []
    for j in range(len(G.STRIP)): V, T, v, u = G.strip(j, 9, 17); L.append((V, T, np.stack([v, u, np.full(len(V), j)], 1)))
    soup(L, 'strips', .95, 'A', 'shell', True); soup([tb(Q, r, 5, 8, i) for i, (Q, r, b) in enumerate(G.quill_list())], 'quills', .90, 'B', 'man', False); soup([tb(Q, r, 6, 14, i) for i, (Q, r) in enumerate(G.PALP)], 'palps', 1.0, 'B', 'man', True); pickle.dump(P, open(OUT + '/raw.pkl', 'wb'))


def unwrap_all():
    P = pickle.load(open(OUT + '/raw.pkl', 'rb')); t0 = time.time()
    for k, p in P.items():
        N = tp.tnormals(p['V'], p['T']); mp, t, uv, nc = tp.unwrap(p['V'], p['T'], N, p['cost']); p.update(Vw=p['V'], Tw=p['T'], V=p['V'][mp], N=N[mp], T=t, uv=uv * p['uvw'], weld=mp); print(k, 'charts', nc, 'verts', len(p['Vw']), '->', len(mp), round(time.time() - t0, 1), flush=True)
    for A in 'AB':
        ks = [k for k in P if P[k]['atlas'] == A]; s, res = tp.pack([(P[k]['uv'], P[k]['T']) for k in ks]); print('atlas', A, 'texels per metre', round(s), flush=True)
        for k, (mp, t, uv) in zip(ks, res): p = P[k]; p.update(V=p['V'][mp], N=p['N'][mp], T=t, uv=uv, weld=p['weld'][mp]); p['TG'] = tp.tangent_frames(p['V'], p['T'], p['N'], p['uv'])
    print('triangles', sum(len(p['T']) * (8 if k in LEGP else 1 + p['mirror']) for k, p in P.items()), 'vertices', sum(len(p['V']) * (8 if k in LEGP else 1 + p['mirror']) for k, p in P.items())); pickle.dump(P, open(OUT + '/geo.pkl', 'wb'))


LEGP = ('femur', 'tibia', 'claw', 'joint')
OCC = dict(femur=LEGP, tibia=LEGP, claw=LEGP, joint=LEGP, thorax=('thorax', 'coat', 'cage', 'belt'), sac=('sac', 'cage'), cage=('cage', 'sac', 'thorax'), strips=('strips', 'thorax'), chest=('chest', 'coat', 'belt'), coat=('coat', 'chest', 'belt', 'collar', 'pauldron', 'sleeve'), collar=('collar', 'coat', 'mask'), sleeve=('sleeve', 'pauldron', 'forearm', 'coat'), forearm=('forearm', 'bracer', 'sleeve'), bracer=('bracer', 'sleeve', 'hand'), pauldron=('pauldron', 'sleeve', 'coat'),
           hand=('hand', 'bracer'), mask=('mask', 'rim', 'fang', 'fang2', 'collar'), rim=('rim', 'mask', 'lens'), belt=('belt', 'coat', 'cap'), cap=('cap', 'belt', 'coat', 'glass'), fang=('fang', 'mask', 'fang2'), fang2=('fang2', 'mask', 'fang'), quills=('quills', 'mask', 'collar', 'coat'), palps=('palps', 'mask', 'fang'))
FAR = dict(femur=.40, tibia=.40, claw=.35, joint=.35, thorax=.9, sac=.7, cage=.6, strips=.5, chest=.35, coat=.5, collar=.45, sleeve=.35, forearm=.25, bracer=.20, pauldron=.35, hand=.15, mask=.35, rim=.10, belt=.15, cap=.08, fang=.30, fang2=.30, quills=.30, palps=.30)
EPS = dict(femur=.0045, tibia=.0040, claw=.0040, joint=.008, thorax=.007, sac=.012, cage=.0045, chest=.005, coat=.0045, collar=.0040, sleeve=.0045, forearm=.006, bracer=.0030, pauldron=.0035, hand=.0016, mask=.0024, lens=.003, rim=.0015, belt=.0025, glass=.003, cap=.0012, fang=.0025, fang2=.0025)


def textures(size, sets='AB', only=None):
    P = pickle.load(open(OUT + '/geo.pkl', 'rb'))
    def soup(names):
        VV, TT, o = [], [], 0
        for k in names:
            p = P[k]
            for s in ((1, -1) if p['mirror'] else (1,)): VV.append(p['Vw'] * (s, 1, 1)); TT.append(p['Tw'][:, ::s] + o); o += len(p['Vw'])
        return np.concatenate(VV), np.concatenate(TT)
    for A in sets:
        at = Atlas(size); t0 = time.time()
        for k, p in P.items():
            if p['atlas'] != A or (only and k not in only): continue
            fn = None; m = MODEL[k]() if k in MODEL else None
            if k in OCC: Vo, To = soup(OCC[k]); far = FAR.get(k, .4); fn = lambda X, N, Vo=Vo, To=To, far=far: occlusion(Vo, To, X, N, 28, far)
            def pt(X, n, S, k=k, p=p, m=m): S.update(names=m.names if m else None, attr=p.get('attr'), weld=p['weld'], tris=p['T']); return PAINT[k](X, n, S)
            at.part(p['V'], p['T'], p['N'], p['TG'], p['uv'], pt, None if m is None else m.compile(), reach=.022 if A == 'B' else .035, occ=fn, e=EPS.get(k, .003), name=k)
        c, o, n = at.finish(max(4, size // 400)); [Image.fromarray(x).save(f'{OUT}/{A}_{q}_{size}.png', compress_level=1) for x, q in ((c, 'col'), (o, 'orm'), (n, 'nrm'))]; print('set', A, size, round(time.time() - t0, 1), 's', flush=True)


if __name__ == '__main__':
    if sys.argv[1] == 'geo': geometry(sys.argv[2].split(',') if len(sys.argv) > 2 else None); unwrap_all()
    elif sys.argv[1] == 'uv': unwrap_all()
    else: textures(int(sys.argv[2]), *(sys.argv[3:4] or ['AB']), only=sys.argv[4].split(',') if len(sys.argv) > 4 else None)
