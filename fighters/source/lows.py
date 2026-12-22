"""lowest point of every part at chosen frames. usage: lows.py who clip frames parts"""
import sys, numpy as np, rast
from multi import load


def lows(who, clip, fr, parts, S=None):
    an, M, J, W, rn, CM = load(who, 1024); S = S or an.bake(clip)['S']; G = S.skin(); out = []
    for f in fr:
        f = min(f, S.F - 1); Vo, No, To = np.empty_like(M['V']), np.empty_like(M['N']), np.empty((len(M['V']), 4)); rast.skin(M['V'], M['N'], M['TG'], J, W, G[f], Vo, No, To); out.append({k: round(float(Vo[np.char.startswith(M['label'], k), 2].min()), 3) for k in parts}); print(clip, f, out[-1], flush=True)
    return out


if __name__ == '__main__': lows(sys.argv[1], sys.argv[2], [int(x) for x in sys.argv[3].split(',')], sys.argv[4].split(','))
