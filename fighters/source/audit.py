"""looks for the faults an eye would see: feet that slide or sink, arms, shaft or cane inside the body, sudden jumps, loops that do not close, clips that do not meet. usage: audit.py who clips|all [jobs]"""
import sys, importlib, os, multiprocessing as mp, numpy as np
from skel import *


def setup(who):
    import rast
    an = importlib.import_module(who + '_anim'); am = importlib.import_module(who + '_asm'); M = am.assemble(); d = np.load(f'out/{getattr(am, "DIR", who)}/rig.npz'); return an, am, M, d['J'], d['W'], rast


BANDS, HEIGHTS, SKULL = (('Hips', .90, 1.06), ('Spine', 1.04, 1.16), ('Chest', 1.14, 1.30), ('UpperChest', 1.28, 1.50)), None, ((0, -.004, .105), (.078, .100, .118))


def torso(V, lab, parts):
    """half width, front and back of the body at every height of the rest pose"""
    X = V[np.isin(lab, parts)]; X = X[abs(X[:, 0]) < .24]; Z = np.arange(.90, 1.52, .04); o = []
    for z in Z: q = X[abs(X[:, 2] - z) < .03]; w = np.percentile(abs(q[:, 0]), 92) if z < 1.42 else .13; f, b = np.percentile(q[:, 1], [4, 96]); o.append((w, (f + b) / 2, (b - f) / 2))
    return Z, np.array(o)


def inside(P, S, f, SK, prof, shrink=.86):
    """how deep points sit in the trunk or head"""
    Z, o = prof; dep = np.zeros(len(P))
    for b, z0, z1 in BANDS:
        i = SK.ix[b]; R = (P - S.X[f, i]) @ S.D[f, i] + SK.P[i]; m = (R[:, 2] > z0) & (R[:, 2] < z1); w, c, h = (np.interp(R[:, 2], Z, o[:, k]) for k in range(3)); q = np.sqrt((R[:, 0] / w) ** 2 + ((R[:, 1] - c) / h) ** 2); dep = np.maximum(dep, np.where(m & (q < 1), (1 - q) * np.minimum(w, h), 0))
    i = SK.ix['Head']; R = (P - S.X[f, i]) @ S.D[f, i] + SK.P[i]; hc = SK.P[i] + v3(*SKULL[0]); q = np.sqrt((((R - hc) / v3(*SKULL[1])) ** 2).sum(1)); return np.maximum(dep, np.where(q < 1, (1 - q) * SKULL[1][0], 0))


def legs_in(P, S, f, SK, r=(.078, .056, .056, .040)):
    d = np.zeros(len(P))
    for s in ('Left', 'Right'):
        for a, b, r0, r1 in (('UpperLeg', 'LowerLeg', r[0], r[1]), ('LowerLeg', 'Foot', r[2], r[3])): p, q = S.X[f, SK.ix[s + a]], S.X[f, SK.ix[s + b]]; e = q - p; t = np.clip((P - p) @ e / (e @ e), 0, 1); g = np.linalg.norm(P - p - t[:, None] * e, axis=1); d = np.maximum(d, r0 + (r1 - r0) * t - g)
    return d


def span_(b, t, x):
    """'a-b' of the moments where x is true"""
    i = np.where(x)[0]
    if not len(i): return ''
    g = np.split(i, np.where(np.diff(i) > 2)[0] + 1); return ' '.join(f'{t[q[0]]:.2f}-{t[q[-1]]:.2f}' for q in g[:5])


def job(a):
    os.environ['NUMBA_NUM_THREADS'] = '1'; who, n = a; an, am, M, J, W, rast = CTX; SK = an.SK; b = an.bake(n); S, t = b['S'], b['t']; F = S.F; t = np.arange(F) / an.FPS; K = S.skin(); lab = M['label']; V, N, G4 = np.empty_like(M['V']), np.empty_like(M['N']), np.empty((len(M['V']), 4)); A = getattr(an, 'AUDIT', {}); out = []
    sole = {s: np.where((W[:, 0] > 0) & np.isin(J[:, 0], [SK.ix[s + 'Foot'], SK.ix[s + 'Toes']]) & (M['V'][:, 2] < .03))[0] for s in ('Left', 'Right')}; hand = {s: np.where(np.isin(J[:, 0], [i for i, q in enumerate(SK.names) if q.startswith(s) and any(k in q for k in ('Hand', 'Thumb', 'Index', 'Middle', 'Ring', 'Little'))] + [SK.ix[s + 'LowerArm']]) & np.isin(lab, A.get('arm', ('skin', 'coat', 'cuff', 'wrap'))))[0][::7] for s in ('Left', 'Right')}
    tool = np.where(np.isin(lab, A.get('tool', ())))[0]; PT = {s: np.empty((F, len(sole[s]), 3)) for s in sole}; low = np.zeros((F, 3)); arm = np.zeros((F, 2)); sh = np.zeros((F, 2)); body = np.where(~np.isin(lab, A.get('tool', ())) & ~np.char.startswith(lab.astype(str), 'link') & ~np.isin(J[:, 0], [i for i, q in enumerate(SK.names) if 'Foot' in q or 'Toes' in q]))[0][::3]
    for f in range(F):
        rast.skin(M['V'], M['N'], M['TG'], J, W, K[f], V, N, G4); low[f] = min(V[sole['Left'], 2].min(), V[sole['Right'], 2].min()), V[tool, 2].min() if len(tool) else 0, V[body, 2].min()
        for s in sole: PT[s][f] = V[sole[s]]
        if f % 2 == 0 or f == F - 1:
            for j, s in enumerate(('Left', 'Right')): d = inside(V[hand[s]], S, f, SK, PROF); arm[f, j] = d.max()
            if A.get('shaft'): i = SK.ix[A['shaft'][0]]; P = S.X[f, i] + S.D[f, i][:, 2] * np.linspace(*A['shaft'][1:3], 40)[:, None]; sh[f] = inside(P, S, f, SK, PROF).max(), legs_in(P, S, f, SK).max()
    for f in range(1, F - 1, 2): arm[f] = arm[f - 1]; sh[f] = sh[f - 1]
    v = np.zeros((F, 3)); w = b['c'].get('way') if hasattr(b['c'], 'get') else None
    if n in getattr(an, 'GROUND', {}): v[:] = np.asarray(an.GROUND[n], float) / an.FPS
    elif w is not None or hasattr(b['c'], 'way') and b['c'].way is not None: w = b['c'].way if w is None else w; v[:-1] = -np.diff(w, axis=0)
    for s in sole:
        P = PT[s]; P = np.concatenate([P, P[:1]]) if b['loop'] else P; d = np.linalg.norm((np.diff(P, axis=0) - v[:len(P) - 1, None]) * (1, 1, 0), axis=2); on = (P[:-1, :, 2] < .007) & (P[1:, :, 2] < .007); sl = np.array([np.percentile(d[f][on[f]], 2) if on[f].sum() > 6 else 0 for f in range(len(d))])                    # a turn on the ball of the foot leaves one spot in place, a slide moves them all
        if sl.max() > .0022 and sl[sl > .0015].sum() > .006: out.append(f'{s[0]} foot slides {sl.max() * an.FPS:.2f} m/s, {sl[sl > .0015].sum() * 100:.1f} cm @{span_(b, t, sl > .0022)}')
    if low[:, 0].min() < -.014: out.append(f'boot under ground {low[:, 0].min():.3f} @{span_(b, t, low[:, 0] < -.014)}')
    if low[:, 1].min() < -.012: out.append(f'weapon under ground {low[:, 1].min():.3f} @{span_(b, t, low[:, 1] < -.012)}')
    if low[:, 2].min() < -.012: out.append(f'body under ground {low[:, 2].min():.3f} @{span_(b, t, low[:, 2] < -.012)}')
    for j, s in enumerate(('Left', 'Right')):
        if arm[:, j].max() > .022: out.append(f'{s[0]} arm in body {arm[:, j].max():.3f} @{span_(b, t, arm[:, j] > .022)}')
    if sh[:, 0].max() > .012: out.append(f'shaft in body {sh[:, 0].max():.3f} @{span_(b, t, sh[:, 0] > .012)}')
    if sh[:, 1].max() > .012: out.append(f'shaft in leg {sh[:, 1].max():.3f} @{span_(b, t, sh[:, 1] > .012)}')
    X = S.X + mv(S.D, np.array(SK.tail) - SK.P) * S.S[..., None]; X = np.concatenate([X, X[:3]]) if b['loop'] else X; ac = np.linalg.norm(np.diff(X, 2, axis=0), axis=2)                   # single frames that stand out from their neighbours
    if len(ac) > 12:
        from scipy.ndimage import median_filter
        md = median_filter(ac, size=(9, 1), mode='nearest'); r = np.where(ac > .014, ac / (md + .0025), 0); o = np.argsort(-r.max(0))[:3]; o = [i for i in o if r[:, i].max() > 5.5]
        if o: out.append('jumps ' + ', '.join(f'{SK.names[i]} {ac[r[:, i].argmax(), i]:.3f}@{(r[:, i].argmax() + 1) / an.FPS:.2f}' for i in o))
    if b['loop']:
        e = np.linalg.norm(S.X[0] - S.X[-1], axis=1); g = np.maximum(np.linalg.norm(S.X[1] - S.X[0], axis=1), np.linalg.norm(S.X[-1] - S.X[-2], axis=1)); i = (e - 1.5 * g).argmax()
        if e[i] > 1.5 * g[i] + .003: out.append(f'loop opens at {SK.names[i]} {e[i]:.3f} (step {g[i]:.3f})')
    hum = [i for i, q in enumerate(SK.names) if q in A.get('meet', ()) or not any(k in q for k in A.get('soft', ('Hair', 'Bangs', 'Coat', 'Sash', 'Chain')))]; return n, out, S.X[0], S.X[0 if b['loop'] else -1], hum


if __name__ == '__main__':
    who, cl = sys.argv[1:3]; CTX = setup(who); an = CTX[0]; L = list(an.CLIPS) if cl == 'all' else cl.split(','); A = getattr(an, 'AUDIT', {}); PROF = A['profile'] if A.get('profile') else torso(CTX[2]['V'], CTX[2]['label'], A.get('trunk', ('skin', 'shirt', 'coat', 'body'))); BANDS = A.get('bands', BANDS); SKULL = A.get('skull', SKULL); E = {}
    if getattr(an, 'POSES', None): an.POSES.load()
    with mp.get_context('fork').Pool(int(sys.argv[3]) if len(sys.argv) > 3 else 4) as p:
        for n, o, a, b, h in p.imap(job, [(who, n) for n in L], chunksize=1): E[n] = (a, b); H = h; print(f'{n:18s}', ' | '.join(o) if o else 'clean', flush=True)
    bad = []
    for a, b in getattr(an, 'PAIRS', ()):
        if a in E and b in E: d = np.linalg.norm(E[a][1][H] - E[b][0][H], axis=1); (bad.append(f'{a}>{b} {an.SK.names[H[d.argmax()]]} {d.max():.3f}') if d.max() > .012 else None)
    print('clips that do not meet:', '; '.join(bad) if bad else 'none')
