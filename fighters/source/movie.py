"""demo video of a character: every clip with its name, seen from three sides at once; clips that belong together run on without a cut.
the file itself moves in place, here the way is added back, so the feet can be judged against the ground. usage: movie.py who out.mp4 [H] [tex] [takes 0,3-5|all] [jobs]"""
import sys, os, importlib, json, hashlib, subprocess, time, multiprocessing as mp, numpy as np
G9 = 8.0                                                                                            # pull of the ground in the jump of the demo
RU = json.load(open('names_ru.json'))


def takes(who): return importlib.import_module(who + '_show').SHOW


def way(an, clip, b):
    """(F, 3) way of the root and (F,) turn about the vertical, world axes of the clip's start"""
    F = b['S'].F; c = b['c']; W = np.zeros((F, 3)); Y = np.zeros(F); w = getattr(c, 'way', None)
    if w is not None: W = np.asarray(w, float); W = W if W.ndim == 2 else W[:, None] * (0, -1, 0)
    if getattr(c, 'turn', None) is not None: Y = np.asarray(c.turn, float)
    v = getattr(an, 'SPEED', {}).get(clip)
    if v: W = np.arange(F)[:, None] / an.FPS * np.array([0, -v, 0.])
    return W, Y


def rz(a): c, s = np.cos(a), np.sin(a); return np.array([[c, -s, 0], [s, c, 0], [0, 0, 1.]])


def plan(who, sel=None):
    """list of pictures: (clip, form, frame, way xyz, turn, views, title)"""
    an = importlib.import_module(who + '_anim'); T = takes(who); out = []; fps = an.FPS; B = {}
    if hasattr(an, 'POSES'): an.POSES.load()
    def bake(n):
        if n not in B: b = an.bake(n); B[n] = (b, *way(an, n, b))
        return B[n]
    for k, tk in enumerate(T):
        if sel is not None and k not in sel: continue
        for rep, (slow, note) in enumerate(tk.get('speeds', [(1, '')])):
            P = np.zeros(3); yaw = 0.; vz = None; z = 0.; form = tk.get('form', '')
            for clip, n in tk['seq']:
                b, W, Y = bake(clip); F = b['S'].F; loop = b['loop']; N = int(round(n * F)) if loop else F; per = (W[-1] + (W[-1] - W[-2]), Y[-1] + (Y[-1] - Y[-2])) if loop else None; R0 = rz(yaw); up = getattr(an, 'LEAVE', {}).get(clip)
                for f in range(N):
                    i = f % F; q = f // F; w = W[i] + (q * per[0] if loop else 0); y = Y[i] + (q * per[1] if loop else 0)
                    if up is not None and vz is None and f / fps >= up: vz = tk['air'] * G9 / 2; t_ = up - f / fps
                    if vz is not None and clip != 'Land': t_ += 1 / fps; z = max(0., vz * t_ - G9 * t_ * t_ / 2)
                    if clip == 'Land': z = 0.; vz = None
                    fm = form
                    sw = getattr(an, 'SWITCH', {}).get(clip)
                    if sw: fm = sw[1] if f / fps >= sw[0] else form
                    x = P + R0 @ w + (0, 0, z); e = (clip, fm, i, tuple(np.round(x, 5)), round(float(yaw + y), 6), tk.get('views', ('q', 's', 'b')), n if loop else 1, note, k)
                    out += [e] * slow
                if loop: P = P + R0 @ ((N // F) * per[0] + (W[N % F] if N % F else 0)); yaw += (N // F) * per[1] + (Y[N % F] if N % F else 0)
                else: P = P + R0 @ W[-1]; yaw += Y[-1]
                if sw: form = sw[1]
            out += [out[-1]] * int(tk.get('hold', .35) * fps)
    return out, fps


_R = {}


def picture(e, who, H, tex):
    from multi import load
    import rast
    clip, form, i, x, yaw, views, *_ = e; an, M, J, W, rn, CM = load(who, tex, form)
    if (clip,) not in _R: _R[clip,] = an.bake(clip)['S'].skin()
    GM = _R[clip,][i].copy(); R = rz(yaw); x = np.array(x); GM[:, :3, 3] = GM[:, :3, 3] @ R.T + x; GM[:, :3, :3] = R @ GM[:, :3, :3]; V, N, T = np.empty_like(M['V']), np.empty_like(M['N']), np.empty((len(M['V']), 4)); rast.skin(M['V'], M['N'], M['TG'], J, W, GM, V, N, T); r, mt = rn; ims = []; S_ = takes(who)[e[8]].get('shadow') or getattr(sys.modules[an.__name__], 'SHADOW', (1.9, (0, 0, .9)))
    cx = x * (1, 1, .55); turn = rz(yaw * takes_turn(e, who))
    for k, v in enumerate(views):
        p, q, fov = CM[v]; h = H if k == 0 else H // 2; w = h * 32 // 27; w -= w % 2; ims.append(r.draw(V, N, T, M['UV'], M['T'].astype(np.int32), mt, turn @ np.array(p, float) + cx, turn @ np.array(q, float) + cx, w, h, fov, 2 if k == 0 else 2, kc=(2.3, 2.2, 2.05), amb=((.14, .14, .15), (.40, .43, .48)), sres=2048, ext=S_[0], center=np.array(S_[1], float) + x, shadow_=r.sh if k else None))
    W_ = H * 16 // 9; im = np.zeros((H, W_, 3), np.uint8); w = ims[0].shape[1]; im[:, :w] = ims[0]; h = H // 2; w2 = W_ - w - 4
    for k in (1, 2): a = ims[k]; o = (a.shape[1] - w2) // 2; a = a[:, max(o, 0):max(o, 0) + w2]; im[(k - 1) * h + (2 if k == 2 else 0):k * h, w + 4:w + 4 + a.shape[1]] = a[:h - (2 if k == 2 else 0)]
    return im


def takes_turn(e, who): return takes(who)[e[8]].get('cam_turn', 0.)


def work(a):
    n, e, who, H, tex, d = a; import numba; numba.set_num_threads(1)
    from PIL import Image
    f = f'{d}/{n:06d}.jpg'
    if not os.path.exists(f): Image.fromarray(picture(e, who, H, tex)).save(f + '.tmp', 'JPEG', quality=96, subsampling=0); os.replace(f + '.tmp', f)
    return n


def label(im, e, who, fps, H):
    from PIL import ImageDraw, ImageFont
    d = ImageDraw.Draw(im, 'RGBA'); an = importlib.import_module(who + '_anim'); F = importlib.import_module(who + '_asm').FILE; clip = e[0]; s = H / 1080; f1 = ImageFont.truetype('/usr/share/fonts/opentype/inter/InterDisplay-Bold.otf', int(46 * s)); f2 = ImageFont.truetype('/usr/share/fonts/opentype/inter/Inter-Medium.otf', int(26 * s)); nm = F.get('rename', {}).get(clip, clip); x, y = int(40 * s), int(34 * s)
    d.text((x, y), nm, font=f1, fill=(255, 255, 255, 255)); d.text((x, y + int(60 * s)), RU[who].get(clip, '') + (' · цикл' if e[6] != 1 or clip in LOOP[who] else '') + (f' · {e[7]}' if e[7] else ''), font=f2, fill=(255, 214, 140, 255)); return im


def content(who, tex):
    """pictures kept from an earlier run are only taken again if neither the movements nor the model have changed"""
    import glob
    h = hashlib.md5()
    for f in sorted({f'{who}_{x}.py' for x in ('anim', 'rig', 'model', 'asm')} | {'fighter.py', 'cloth.py', 'cover.py', 'skel.py', 'rast.py', 'multi.py', 'rv.py', f'cover_{who}.npz', 'grasp.py', *glob.glob('grasp*.npz'), *glob.glob(f'out/{who}/rig*.npz'), *glob.glob(f'out/{who}/*_{tex}*.png'), *glob.glob(f'out/{who}/*{tex}*.npz')}):
        if os.path.exists(f): h.update(f.encode()); h.update(open(f, 'rb').read())
    return h.hexdigest()


LOOP = {}

if __name__ == '__main__':
    a = sys.argv; who, out = a[1:3]; H = int(a[3]) if len(a) > 3 else 1080; tex = int(a[4]) if len(a) > 4 else 2048; sel = None if len(a) < 6 or a[5] == 'all' else [int(y) for x in a[5].split(',') for y in (range(int(x.split('-')[0]), int(x.split('-')[1]) + 1) if '-' in x else [x])]; jobs = int(a[6]) if len(a) > 6 else 4; t0 = time.time(); L, fps = plan(who, sel); an = importlib.import_module(who + '_anim'); LOOP[who] = {n for n in {e[0] for e in L} if an.bake(n)['loop']}
    key = {}; uniq = []; order = []
    for e in L:
        k = e[:6]
        if k not in key: key[k] = len(uniq); uniq.append(e)
        order.append((key[k], e))
    h = hashlib.md5(json.dumps([str(u) for u in uniq] + [H, tex, content(who, tex)]).encode()).hexdigest()[:10]; d = f'frames/{who}_{h}'; os.makedirs(d, exist_ok=True); print(len(L), 'pictures,', len(uniq), 'different,', round(len(L) / fps, 1), 's', d, flush=True)
    from multi import load
    import rast
    [load(who, tex, m) for m in sorted({e[1] for e in uniq})]; todo = [(n, e, who, H, tex, d) for n, e in enumerate(uniq) if not os.path.exists(f'{d}/{n:06d}.jpg')]; done = 0
    with mp.get_context('fork').Pool(jobs) as p:
        for n in p.imap_unordered(work, todo, chunksize=2):
            done += 1
            if done % 200 == 0: print(done, '/', len(todo), round(time.time() - t0), 's', flush=True)
    from PIL import Image
    W_ = H * 16 // 9; pr = subprocess.Popen(['ffmpeg', '-y', '-loglevel', 'error', '-f', 'rawvideo', '-pix_fmt', 'rgb24', '-s', f'{W_}x{H}', '-r', str(fps), '-i', '-', '-c:v', 'libx264', '-preset', 'slow', '-crf', '20', '-pix_fmt', 'yuv420p', '-movflags', '+faststart', out], stdin=subprocess.PIPE); last = (None, None)
    for n, e in order:
        k = (n, e[0], e[7])
        if last[0] != k: last = (k, np.asarray(label(Image.open(f'{d}/{n:06d}.jpg').convert('RGB'), e, who, fps, H)).tobytes())
        pr.stdin.write(last[1])
    pr.stdin.close(); pr.wait(); print(out, round(os.path.getsize(out) / 1e6, 1), 'MB', round(len(L) / fps, 1), 's,', round(time.time() - t0), 's of work')
