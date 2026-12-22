"""smaller copies of finished textures, for fast previews. usage: shrink.py who from to"""
import sys, glob, os
from PIL import Image
Image.MAX_IMAGE_PIXELS = None
who, a, b = sys.argv[1], sys.argv[2], int(sys.argv[3])
for f in glob.glob(f'out/{who}/*_{a}.png'): Image.open(f).resize((b, b), Image.BOX).save(f.replace(f'_{a}.png', f'_{b}.png'), compress_level=1)
