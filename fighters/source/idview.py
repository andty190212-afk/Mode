"""like near.py, every piece in a colour of its own. usage: idview.py who out H aspect "clip:frame:ex,ey,ez:tx,ty,tz:fov" ..."""
import numpy as np, sys, os, importlib, colorsys
from concurrent.futures import ProcessPoolExecutor
from PIL import Image, ImageDraw


def one(a):
    import asm
    from sheet import draw
    who, H, asp, spec = a; clip, f, e, t, fov = spec.split(':'); am = importlib.import_module(who + '_asm'); an = importlib.import_module(who + '_anim'); M = am.assemble(); d = np.load(f'out/{who}/rig.npz'); lab = np.array([str(x).split('_')[0] if str(x).startswith('link') else str(x) for x in M['label']]); L = sorted(set(lab)); n = 8; pal = np.zeros((n * 8, n * 8, 3), np.uint8); os.makedirs('out/id', exist_ok=True); col = {}
    for i, k in enumerate(L): c = colorsys.hsv_to_rgb((i * .381966) % 1, .75 if i % 2 else .45, .95 if i % 3 else .65); col[k] = c; y, x = divmod(i, n); pal[y * 8:y * 8 + 8, x * 8:x * 8 + 8] = np.array(c) * 255; M['UV'][lab == k] = ((x + .5) / n, (y + .5) / n)
    for A in 'AB': Image.fromarray(pal).save(f'out/id/{A}_col_64.png'); Image.fromarray(np.full((64, 64, 3), (255, 200, 0), np.uint8)).save(f'out/id/{A}_orm_64.png'); Image.fromarray(np.full((64, 64, 3), (128, 128, 255), np.uint8)).save(f'out/id/{A}_nrm_64.png')
    rn = asm.viewer(M, 'out/id', 64); S = an.bake(clip)['S']; im = draw(rn, M, d['J'], d['W'], S, int(f), (tuple(map(float, e.split(','))), tuple(map(float, t.split(','))), float(fov)), H, kc=(2.0, 2.0, 2.0), amb=((.4, .4, .4), (.5, .5, .5)), sres=512, asp=asp); im = Image.fromarray(im); D = ImageDraw.Draw(im)
    for i, k in enumerate(L): D.text((4, 4 + 11 * i), k, fill=tuple(int(255 * q) for q in col[k]))
    return np.asarray(im)


if __name__ == '__main__':
    who, out, H, asp = sys.argv[1:5]; H, asp = int(H), float(asp); L = sys.argv[5:]; n = int(os.environ.get('COLS', 4)); im = [one((who, H, asp, L[0]))]
    with ProcessPoolExecutor(3) as ex: im += list(ex.map(one, [(who, H, asp, a) for a in L[1:]]))
    while len(im) % n: im.append(np.zeros_like(im[0]))
    Image.fromarray(np.concatenate([np.concatenate(im[i:i + n], 1) for i in range(0, len(im), n)], 0)).save(out)
