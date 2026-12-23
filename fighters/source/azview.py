"""frames seen from a compass direction, legs in the middle. usage: azview.py who out H "clip:frame:azimuth[:height]" ... (COLS=n)"""
import sys, os, subprocess, math, importlib
who, out, H = sys.argv[1:4]; an = importlib.import_module(who + '_anim'); L = []
for a in sys.argv[4:]:
    q = a.split(':'); f, az = int(q[1]), math.radians(float(q[2])); h = float(q[3]) if len(q) > 3 else .6; S = an.bake(q[0])['S']; p = S.X[f, an.IX['Hips']]; L.append(f'{q[0]}:{f}:{p[0] + 3.2 * math.sin(az):.3f},{p[1] - 3.2 * math.cos(az):.3f},{h + .4:.2f}:{p[0]:.3f},{p[1]:.3f},{h:.2f}:24')
sys.exit(subprocess.run([sys.executable, 'near.py', who, out, H, '.8'] + L).returncode)
