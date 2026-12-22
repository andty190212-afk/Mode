"""four sides + four close-ups on one sheet.  python collage.py F out.jpg"""
import numpy as np, post
from PIL import Image
import sys
pre = sys.argv[1]; out = sys.argv[2]
def tile(v, W, H, **k):
    bg = post.studio(W, H, inner=(.40, .27, .165), outer=(.075, .062, .062), **k)
    post.comp(f'{pre}_{v}.png', 'tile.png', bg, halo=0, bloom=.7, sat=1.18, contrast=1.10); return Image.open('tile.png').convert('RGB')
A = [tile(v, 640, 800) for v in ('t_q1', 't_left', 't_back', 't_right')]; B = [tile(v, 640, 640, cy=.5, floor=2) for v in ('c_face', 'c_snake', 'c_hand', 'c_fist')]
g = 10; S = Image.new('RGB', (4 * 640 + 5 * g, 800 + 640 + 3 * g), (18, 15, 15))
for i, t in enumerate(A): S.paste(t, (g + i * (640 + g), g))
for i, t in enumerate(B): S.paste(t, (g + i * (640 + g), 800 + 2 * g))
S.save(out, quality=93); print(S.size)
