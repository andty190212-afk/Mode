"""contact sheets of a person's clip, baked once. usage: rv.py who clip out cams:times:size[:aspect] [more sheets ...]   times in seconds: 0,.2,.4 or a-b/n. several sheets are written as out0.png, out1.png .."""
import sys, importlib, pickle, os, numpy as np
from PIL import Image, ImageDraw
from multi import load
from sheet import draw
LIM = dict(RightOff=.02, LeftOff=.02, RightWrist=62, LeftWrist=62, fit=.12, LeftLeg=1.0, RightLeg=1.0, LeftArm=1.0, RightArm=1.0)


def report(clip, b):
    t = b['t']; o = []
    for k, v in b['log'].items():
        i = int(np.argmax(v)); s = f'{k} {float(v[i]):.2f}@{t[i]:.2f}'; bad = np.where(v > LIM.get(k, 1.))[0]
        if len(bad): g = np.split(bad, np.where(np.diff(bad) > 1)[0] + 1); s += ' !' + ' '.join(f'{t[q[0]]:.2f}-{t[q[-1]]:.2f}' for q in g)
        o.append(s)
    print(clip, b['S'].F, '|', '; '.join(o), flush=True)


def follow(c, S, f, ix):
    """cameras that ride along: 1 right hand, 2 left hand, 3 head and chest, 4 feet, 5 left side of the chest"""
    P = lambda b: S.X[f, ix[b]]; q = {'1': ('RightHand', (-.75, -.95, .30), 30), '2': ('LeftHand', (.75, -.95, .30), 30), '3': ('UpperChest', (-.9, -1.9, .35), 32), '4': ('Hips', (-1.6, -2.4, .1), 34), '5': ('UpperChest', (1.4, -1.6, .35), 32), '6': ('UpperChest', (1.1, 1.9, .5), 32)}[c]; o = P(q[0]) + (np.array([0, 0, .12]) if c in '356' else np.array([0, 0, -.45]) if c == '4' else 0); return (tuple(o + np.array(q[1])), tuple(o), q[2])


if __name__ == '__main__':
    who, clip, out = sys.argv[1:4]; an, M, J, W, rn, CM = load(who, 1024); b = an.bake(clip); S = b['S']; report(clip, b); FPS = an.FPS
    for n, a in enumerate(sys.argv[4:]):
        q = a.split(':'); cams, tm, sz = q[0], q[1], int(q[2]); asp = float(q[3]) if len(q) > 3 else .82; T = np.linspace(*[float(x) for x in tm.split('/')[0].split('-')], int(tm.split('/')[1])) if '/' in tm else [float(x) for x in tm.split(',')]; rows = []
        for c in cams:
            ims = []
            for x in T: f = min(int(round(x * FPS)), S.F - 1); im = Image.fromarray(draw(rn, M, J, W, S, f, CM[c] if c in CM else follow(c, S, f, an.IX), sz, kc=(2.3, 2.2, 2.05), amb=((.14, .14, .15), (.40, .43, .48)), sres=1536, asp=asp)); ImageDraw.Draw(im).text((4, 2), f'{clip} {x:.2f}', fill=(255, 220, 90)); ims.append(np.asarray(im))
            rows.append(np.concatenate(ims, 1))
        Image.fromarray(np.concatenate(rows, 0)).save(f'{out}{n}.png')
