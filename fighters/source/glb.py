"""own GLB writer: skinned meshes, embedded textures, one named clip per movement"""
import numpy as np, json, struct, io
from PIL import Image
from skel import C2G, m2q, mv
Image.MAX_IMAGE_PIXELS = None


class Writer:
    def __init__(self): self.j = dict(asset=dict(version='2.0', generator='sculpt pipeline'), scene=0, scenes=[dict(nodes=[])], nodes=[], meshes=[], accessors=[], bufferViews=[], materials=[], textures=[], images=[], samplers=[dict(magFilter=9729, minFilter=9987, wrapS=10497, wrapT=10497)], skins=[], animations=[], buffers=[{}]); self.b = bytearray()

    def view(self, data, target=None):
        while len(self.b) % 4: self.b.append(0)
        v = dict(buffer=0, byteOffset=len(self.b), byteLength=len(data)); self.b += data
        if target: v['target'] = target
        self.j['bufferViews'].append(v); return len(self.j['bufferViews']) - 1

    def acc(self, a, typ, target=None, mm=False, norm=False):
        a = np.ascontiguousarray(a); ct = {'float32': 5126, 'uint16': 5123, 'uint32': 5125, 'uint8': 5121}[a.dtype.name]; q = dict(bufferView=self.view(a.tobytes(), target), componentType=ct, count=len(a), type=typ)
        if norm: q['normalized'] = True
        if mm: x = a.reshape(len(a), -1); q['min'] = x.min(0).tolist(); q['max'] = x.max(0).tolist()
        self.j['accessors'].append(q); return len(self.j['accessors']) - 1

    def image(self, im, name, quality=93):
        f = io.BytesIO(); Image.fromarray(np.asarray(im)[..., :3]).save(f, 'JPEG', quality=quality, subsampling=0, optimize=True); self.j['images'].append(dict(name=name, mimeType='image/jpeg', bufferView=self.view(f.getvalue()))); self.j['textures'].append(dict(source=len(self.j['images']) - 1, sampler=0)); return len(self.j['textures']) - 1

    def material(self, name, col=None, nrm=None, orm=None, emis=None, factor=(1, 1, 1), strength=1., two=False, base=(1, 1, 1, 1), rough=1., metal=1.):
        m = dict(name=name, pbrMetallicRoughness=dict(baseColorFactor=list(base), metallicFactor=metal, roughnessFactor=rough)); p = m['pbrMetallicRoughness']
        if col is not None: p['baseColorTexture'] = dict(index=col)
        if orm is not None: p['metallicRoughnessTexture'] = dict(index=orm); m['occlusionTexture'] = dict(index=orm)
        if nrm is not None: m['normalTexture'] = dict(index=nrm)
        if emis is not None:
            m['emissiveFactor'] = list(factor)
            if emis >= 0: m['emissiveTexture'] = dict(index=emis)
            if strength != 1: m['extensions'] = dict(KHR_materials_emissive_strength=dict(emissiveStrength=strength)); self.use('KHR_materials_emissive_strength')
        if two: m['doubleSided'] = True
        self.j['materials'].append(m); return len(self.j['materials']) - 1

    def unlit(self, i): self.j['materials'][i].setdefault('extensions', {})['KHR_materials_unlit'] = {}; self.use('KHR_materials_unlit')

    def use(self, e):
        u = self.j.setdefault('extensionsUsed', [])
        if e not in u: u.append(e)

    def skeleton(self, sk, scale, name):
        """top node + one node per bone; returns index of the first bone"""
        self.sk, self.k = sk, scale; self.j['nodes'].append(dict(name=name, children=[])); self.top = 0; self.j['scenes'][0]['nodes'].append(0); self.first = 1; G = sk.G.copy(); R = G[:, :3, :3]; P = G[:, :3, 3]; inv = np.zeros((sk.n, 4, 4), np.float32)
        for b, p in enumerate(sk.par):
            if p < 0: r = C2G @ R[b]; t = C2G @ P[b]
            else: r = R[p].T @ R[b]; t = R[p].T @ (P[b] - P[p])
            self.j['nodes'].append(dict(name=sk.names[b], rotation=m2q(r[None])[0].tolist(), translation=(t * scale).tolist())); (self.j['nodes'][0] if p < 0 else self.j['nodes'][1 + p]).setdefault('children', []).append(1 + b); M = np.eye(4); M[:3, :3] = C2G @ R[b]; M[:3, 3] = C2G @ P[b] * scale; inv[b] = np.linalg.inv(M).T
        self.j['skins'].append(dict(name=name + '_Skin', joints=list(range(1, 1 + sk.n)), skeleton=1, inverseBindMatrices=self.acc(inv.reshape(-1, 16), 'MAT4')))

    def mesh(self, name, prims):
        """prims: list of (V, N, TG, UV, T, J, W, material) in model space"""
        P = []
        for V, N, TG, UV, T, J, W, m in prims:
            f = lambda a: (a @ C2G.T).astype(np.float32); at = dict(POSITION=self.acc(f(V) * np.float32(self.k), 'VEC3', 34962, True), NORMAL=self.acc(f(N), 'VEC3', 34962), TEXCOORD_0=self.acc(UV.astype(np.float32), 'VEC2', 34962)); w = (W / W.sum(1, keepdims=True)).astype(np.float32); at['JOINTS_0'] = self.acc(J.astype(np.uint8 if self.sk.n < 256 else np.uint16), 'VEC4', 34962); at['WEIGHTS_0'] = self.acc(w, 'VEC4', 34962)
            if TG is not None: at['TANGENT'] = self.acc(np.column_stack([f(TG[:, :3]), TG[:, 3].astype(np.float32)]), 'VEC4', 34962)
            P.append(dict(attributes=at, indices=self.acc(T.astype(np.uint32).ravel() if len(V) > 65535 else T.astype(np.uint16).ravel(), 'SCALAR', 34963), material=m))
        self.j['meshes'].append(dict(name=name, primitives=P)); self.j['nodes'].append(dict(name=name, mesh=len(self.j['meshes']) - 1, skin=0)); self.j['nodes'][0]['children'].append(len(self.j['nodes']) - 1)

    def clip(self, name, S, fps=30, loop=False):
        """a loop gets its first pose once more as the closing key: the clip is exactly one period long and runs on without a hitch"""
        R, P = S.local(); q = m2q(R).astype(np.float32); F = S.F + bool(loop); Z = S.S
        if loop: q = np.concatenate([q, q[:1] * np.where((q[:1] * q[-1:]).sum(-1, keepdims=True) < 0, -1, 1).astype(np.float32)]); P = np.concatenate([P, P[:1]]); Z = np.concatenate([Z, Z[:1]])
        t = (np.arange(F) / fps).astype(np.float32); at = self.acc(t, 'SCALAR', mm=True); ae = self.acc(t[[0, -1]], 'SCALAR', mm=True); ch, sa = [], []; sk = self.sk; G = sk.G
        for b, p in enumerate(sk.par):
            n = 1 + b; rest_t = np.array(self.j['nodes'][n]['translation'])
            def put(path, v, typ):
                c = np.abs(v - v[:1]).max() < 1e-6; sa.append(dict(input=ae if c else at, output=self.acc(v[[0, -1]] if c else v, typ), interpolation='LINEAR')); ch.append(dict(sampler=len(sa) - 1, target=dict(node=n, path=path)))
            put('rotation', q[:, b], 'VEC4'); x = (P[:, b] * self.k).astype(np.float32)
            if np.abs(x - rest_t).max() > 2e-5 * max(1, self.k) or b in self.keep_t: put('translation', x, 'VEC3')
            if self.scaled[b]: put('scale', np.repeat(Z[:, b:b + 1], 3, 1).astype(np.float32), 'VEC3')
        self.j['animations'].append(dict(name=name, channels=ch, samplers=sa))

    def clips(self, L, fps=30):
        """L: list of (name, Solve, loop). every clip drives the same set of tracks, so clips can be blended freely"""
        self.scaled = np.zeros(self.sk.n, bool); self.keep_t = set(); loc = {}
        for n, S, _ in L:
            self.scaled |= np.abs(S.S - 1).max(0) > 1e-6; R, P = S.local(); rt = np.array([self.j['nodes'][1 + b]['translation'] for b in range(self.sk.n)]); self.keep_t |= set(np.where(np.abs(P * self.k - rt).max((0, 2)) > 2e-5 * max(1, self.k))[0].tolist())
        for n, S, o in L: self.clip(n, S, fps, o)

    def save(self, path, extras=None):
        while len(self.b) % 4: self.b.append(0)
        self.j['buffers'][0]['byteLength'] = len(self.b)
        if extras: self.j['asset']['extras'] = extras
        for k in list(self.j):
            if self.j[k] == []: del self.j[k]
        h = json.dumps(self.j, separators=(',', ':'), ensure_ascii=False).encode(); h += b' ' * (-len(h) % 4); open(path, 'wb').write(struct.pack('<4sII', b'glTF', 2, 28 + len(h) + len(self.b)) + struct.pack('<I4s', len(h), b'JSON') + h + struct.pack('<I4s', len(self.b), b'BIN\0') + bytes(self.b)); return 28 + len(h) + len(self.b)
