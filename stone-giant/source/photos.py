"""rendered frames -> finished photos.  python photos.py F outdir"""
import sys, os, subprocess, post
pre, out = sys.argv[1], sys.argv[2]; os.makedirs(out, exist_ok=True)
if os.path.exists(f'{pre}_hero.png'):
    post.comp(f'{pre}_hero.png', f'{out}/hero.jpg', post.burst(1600, 1600, .5, .52), sat=1.18, contrast=1.12)
if os.path.exists(f'{pre}_figure.png'):
    bg = post.ground_shadow(post.studio(1280, 1600, inner=(.50, .31, .16), outer=(.050, .042, .046)), .5, .93, .42, .06)
    post.comp(f'{pre}_figure.png', f'{out}/figure.jpg', bg, halo=0, bloom=.9, sat=1.18, contrast=1.10)
if os.path.exists(f'{pre}_c_fist.png'):
    subprocess.run([sys.executable, 'collage.py', pre, f'{out}/all_sides.jpg'], check=True)
