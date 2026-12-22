"""a few pictures of the coming video. usage: mtest.py who out H "take:clip:frame" ..."""
import sys, numpy as np, movie
from PIL import Image
who, out, H = sys.argv[1], sys.argv[2], int(sys.argv[3]); L, fps = movie.plan(who); ims = []; import importlib; movie.LOOP[who] = ()
for a in sys.argv[4:]:
    k, c, f = a.split(':'); e = [e for e in L if e[8] == int(k) and e[0] == c and e[2] == int(f)][0]; im = movie.picture(e, who, H, 2048); ims.append(np.asarray(movie.label(Image.fromarray(im), e, who, fps, H)))
n = 2; w = max(i.shape[1] for i in ims); rows = [np.concatenate(ims[i:i + n] + [np.zeros_like(ims[0])] * (n - len(ims[i:i + n])), 1) for i in range(0, len(ims), n)]; Image.fromarray(np.concatenate(rows, 0)).save(out)
