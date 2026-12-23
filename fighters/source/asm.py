"""puts the pieces of a character together: mirrored halves, eight legs; one soup with labels"""
import numpy as np, pickle
from PIL import Image
import rast


def add(L, p, V, N, TG, label, flip=False, atlas=None, mat=None):
    T = p['T'][:, ::-1] if flip else p['T']; L.append(dict(V=V, N=N, TG=TG, UV=p['uv'], T=T, label=label, atlas=p['atlas'] if atlas is None else atlas, mat=p['mat'] if mat is None else mat, src=p['weld']))


def mirrored(p): f = np.array([-1., 1, 1]); return p['V'] * f, p['N'] * f, p['TG'] * np.array([-1, 1, 1, -1.])


def merge(L):
    o = 0; T, lab, sid = [], [], []
    for i, q in enumerate(L): T.append(q['T'] + o); o += len(q['V']); lab += [q['label']] * len(q['V']); sid.append(np.full(len(q['T']), i))
    c = lambda k: np.concatenate([q[k] for q in L]); V, N, T = c('V'), c('N'), np.concatenate(T); f = (np.cross(V[T[:, 1]] - V[T[:, 0]], V[T[:, 2]] - V[T[:, 0]]) * N[T].sum(1)).sum(1) < 0; T[f] = T[f][:, ::-1]                   # tiny folds left over from the reduction of the mesh: they face outwards too, so nobody sees a pinhole
    return dict(V=V, N=N, TG=c('TG'), UV=c('UV'), T=T, label=np.array(lab), piece=np.concatenate(sid), pieces=[(q['label'], q['atlas'], q['mat'], len(q['V'])) for q in L])


def viewer(M, tex, size, emis=None, toon=None, metal=None, mode=''):
    """tex: folder with the painted sets. returns renderer + per triangle material. emis: {material: strength}; sets with a light map of their own use it"""
    import os
    r = rast.Renderer(); ids = {}; mt = np.zeros(len(M['T']), np.int32); cache = {}; f = lambda at, q: f'{tex}/{at}{mode}_{q}_{size}.png'
    for i, (lab, at, mat, n) in enumerate(M['pieces']):
        k = (at, mat)
        if k not in ids:
            if at not in cache: cache[at] = {q: r.texture(np.asarray(Image.open(f(at, q)))) for q in ('col', 'nrm', 'orm', 'emi') if os.path.exists(f(at, q))}
            c = cache[at]; e = (emis or {}).get(mat, 1.6 if 'emi' in c else 0); ids[k] = r.material((1, 1, 1), .6, 0, e, (toon or 0), 1.0, c['col'], c['nrm'], c['orm'], c.get('emi', -1))
        mt[M['piece'] == i] = ids[k]
    r.freeze(); return r, mt
