"""contact sheets: a clip from several cameras. usage: sheet.py character clip cams nframes [size] [tex]"""
import sys, importlib, numpy as np, time
from PIL import Image, ImageDraw
import rast, asm
CAMS = dict(f=((0, -15, 3.6), (0, -.2, 1.75), 25), q=((-9.5, -11, 4.6), (0, .2, 1.7), 25), s=((-15, .3, 3.0), (0, .2, 1.75), 26), b=((3, 15.5, 5.5), (0, .4, 1.7), 25), h=((-2.2, -5.2, 3.6), (0, -.9, 2.5), 30), u=((0, -6.5, 3.4), (0, -.8, 2.7), 26), t=((0, -1, 17), (0, .2, 1), 26))


def draw(rn, M, J, W, S, f, cam, sz, scroll=(0, 0, 0), ground=0., **kw):
    V, N, T = np.empty_like(M['V']), np.empty_like(M['N']), np.empty((len(M['V']), 4)); rast.skin(M['V'], M['N'], M['TG'], J, W, S.skin()[f:f + 1][0] if f >= 0 else None, V, N, T); r, mt = rn; return r.draw(V, N, T, M['UV'], M['T'].astype(np.int32), mt, cam[0], cam[1], int(sz * kw.pop('asp', 1.15)), sz, cam[2], kw.pop('ss', 1), scroll=scroll, ground=ground, **kw)


if __name__ == '__main__':
    who, clip, cams, n = sys.argv[1], sys.argv[2], sys.argv[3], int(sys.argv[4]); sz = int(sys.argv[5]) if len(sys.argv) > 5 else 260; tex = sys.argv[6] if len(sys.argv) > 6 else '1024'
    an = importlib.import_module(who + '_anim'); asmm = importlib.import_module(who + '_asm'); M = asmm.assemble(); d = np.load(f'out/{who}/rig.npz'); J, W = d['J'], d['W']; rn = asm.viewer(M, f'out/{who}', tex, getattr(asmm, 'EMIS', {}), metal=getattr(asmm, 'METAL', {})); t0 = time.time(); B = an.bake(clip); S = B['S']; print(clip, S.F, 'frames', round(time.time() - t0, 1), 's, stretch', round(B.get('stretch', 0), 3)); fr = np.linspace(0, S.F - 1, n).round().astype(int) if len(sys.argv) < 8 else [int(x) for x in sys.argv[7].split(',')]; rows = []
    for c in cams:
        ims = []
        for f in fr: im = Image.fromarray(draw(rn, M, J, W, S, f, CAMS[c], sz, kc=(2.1, 2.05, 1.95), amb=((.13, .13, .14), (.36, .38, .43)), sres=1024)); ImageDraw.Draw(im).text((4, 2), f'{f} {f / 30:.2f}s', fill=(255, 220, 90)); ims.append(np.asarray(im))
        rows.append(np.concatenate(ims, 1))
    Image.fromarray(np.concatenate(rows, 0)).save('p.png')
