"""closed-surface check: python check.py part [part...]"""
import sys, numpy as np
for p in sys.argv[1:]:
    d = np.load(p + '.npz'); V, F = d['V'], d['F'].astype(np.int64); n = F.shape[1]
    a = F.ravel(); b = np.roll(F, -1, 1).ravel(); k = np.minimum(a, b) * len(V) + np.maximum(a, b)
    u, c = np.unique(k, return_counts=True); bad = int((~np.isfinite(V)).sum() + (~np.isfinite(d['N'])).sum())
    print(f"{p}: verts {len(V):,} faces {len(F):,} tris {len(F) * (n - 2):,} open edges {(c == 1).sum()} nan {bad} box {V.min(0).round(2)} {V.max(0).round(2)}", flush=True)
