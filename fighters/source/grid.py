"""rows of frames from many clips, in parallel. usage: grid.py who out size aspect "Clip:cam:n|t,t,t" ..."""
import sys, os, importlib, multiprocessing as mp, numpy as np


def row(a):
    os.environ['NUMBA_NUM_THREADS'] = '1'
    from PIL import Image, ImageDraw
    from multi import load
    from sheet import draw
    import rv
    who, sp, sz, asp = a; clip, cams, tm = sp.split(':'); an, M, J, W, rn, CM = load(who, 1024, 'R' if clip.startswith('Ritual') and who == 'rovan' else ''); b = an.bake(clip); S = b['S']; T = [float(x) for x in tm.split(',')] if ',' in tm else np.linspace(0, (S.F - 1) / an.FPS, int(tm)); R = []
    for cam in cams:
        ims = []
        for x in T: f = min(int(round(x * an.FPS)), S.F - 1); im = Image.fromarray(draw(rn, M, J, W, S, f, CM[cam] if cam in CM else rv.follow(cam, S, f, an.IX), sz, kc=(2.3, 2.2, 2.05), amb=((.14, .14, .15), (.40, .43, .48)), sres=1536, asp=asp)); ImageDraw.Draw(im).text((4, 2), f'{clip} {x:.2f}', fill=(255, 220, 90)); ims.append(np.asarray(im))
        R.append(np.concatenate(ims, 1))
    return np.concatenate(R, 0)


if __name__ == '__main__':
    who, out, sz, asp = sys.argv[1], sys.argv[2], int(sys.argv[3]), float(sys.argv[4])
    if os.path.exists(out): os.remove(out)
    from PIL import Image
    from multi import load
    load(who, 1024); [load(who, 1024, 'R') for a in sys.argv[5:6] if who == 'rovan' and any(x.startswith('Ritual') for x in sys.argv[5:])]                                                                            # shared by the workers
    getattr(importlib.import_module(who + '_anim'), 'POSES', None) and importlib.import_module(who + '_anim').POSES.load()
    with mp.get_context('fork').Pool(4) as p: R = p.map(row, [(who, a, sz, asp) for a in sys.argv[5:]], chunksize=1)
    w = max(r.shape[1] for r in R); R = [np.pad(r, ((0, 0), (0, w - r.shape[1]), (0, 0))) for r in R]; Image.fromarray(np.concatenate(R, 0)).save(out)
