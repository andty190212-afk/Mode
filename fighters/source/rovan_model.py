"""Rovan Skol, an original fighter: ivory asymmetric coat, long tail of dark hair, a scythe with one crescent blade on a chain.
metres; x = his left, -y = forward, z = up; T-pose"""
import numpy as np, time, pickle, sys
from sdf import *
import human, topo as tp
v3 = lambda *a: np.array(a, float); rad = np.radians
nz = lambda x: x / (np.linalg.norm(x, axis=-1, keepdims=True) + 1e-12)
# ------------------------------------------------------------------ joints
JT = dict(Hips=v3(0, .010, .985), Spine=v3(0, .012, 1.085), Chest=v3(0, .016, 1.205), UpperChest=v3(0, .022, 1.325), Neck=v3(0, .028, 1.540), Head=v3(0, .012, 1.640), Shoulder=v3(.030, .000, 1.492), UpperArm=v3(.186, .018, 1.480), LowerArm=v3(.462, .022, 1.480), Hand=v3(.718, .016, 1.480), UpperLeg=v3(.092, .010, .950), LowerLeg=v3(.104, -.002, .520), Foot=v3(.110, .030, .098), Toes=v3(.118, -.100, .026))
TOE = v3(.124, -.185, .022); HAND_L = .196; WRI = JT['Hand']; EYE = v3(.0325, -.0635, 1.7400); EYER = .0195


def head_model():
    """face, ears, neck. drawn after an adult face simplified the way anime fighters are: long planes, narrow chin, large clear eyes"""
    m = Model(); m.group('skull', k=.030); m.ell((0, .013, 1.784), (.0750, .0965, .0870)); m.ell((0, -.016, 1.744), (.0665, .0700, .0700), k=.03)
    m.sweep([(0, -.012, 1.750), (0, -.022, 1.708), (0, -.040, 1.672), (0, -.0600, 1.6500)], [.0640, .0540, .0350, .0150], [.0670, .0600, .0400, .0200], up=(0, -1, 0), p=2.3, k=.025, n=64); m.ell((0, -.0720, 1.6470), (.0150, .0140, .0135), k=.018); m.ell((0, -.0530, 1.7000), (.0370, .0345, .0400), k=.022); m.ell((0, -.0560, 1.7460), (.0260, .0285, .0300), k=.02)
    m.mirror(); m.group('cheek', k=.020); m.ell((.0415, -.0480, 1.7180), (.0200, .0190, .0130), rotm(rz=-28), k=.02); m.ell((.0455, -.0040, 1.6880), (.0110, .0210, .0150), k=.02); m.ell((.0610, -.0260, 1.7580), (.0085, .0170, .0200), k=.02)
    m.group('brow', k=.014); m.sweep([(.0640, -.0440, 1.7660), (.0450, -.0690, 1.7705), (.0240, -.0820, 1.7660), (.0090, -.0855, 1.7600), (0, -.0850, 1.7560)], [.0060, .0072, .0072, .0056, .0046], [.0060, .0070, .0076, .0066, .0056], up=(0, -1, 0), k=.012)
    m.group('socket', op=SUB, k=.013); m.ell(EYE + v3(.0010, -.0335, .0010), (.0225, .0180, .0125), rotm(rz=-13), op=UNI, k=.01)
    e = nz(v3(.12, -1, .02)); m.group('lid', k=.0045); m.ell(EYE, EYER + .0012, k=.0); m.group('open', op=SUB, k=.0011); m.ell(EYE + e * EYER * .86, (.0168, .0110, .0083), rotm(rz=7) @ rotm(ry=-9), p=1.75, k=.0)
    def arc(r, A): return [EYE + v3(np.sin(rad(a)) * np.cos(rad(t)), -np.cos(rad(a)) * np.cos(rad(t)), np.sin(rad(t))) * r for a, t in A]
    r = EYER + .0012; m.group('lash', k=.0012); m.sweep(arc(r, [(-46, -4), (-30, 13), (-8, 23.5), (16, 25.5), (38, 21), (56, 11), (72, 2)]), [.0011, .0014, .0017, .0019, .0021, .0022, .0006], [.0010, .0013, .0016, .0018, .0021, .0023, .0006], up=v3(*[(0, -1, .2)] * 7), n=44, k=.001)
    m.group('crease', op=SUB, k=.002); m.sweep(arc(r + .0006, [(-36, 24), (-12, 35), (16, 37), (42, 31), (62, 20)]), [.0006, .0008, .0008, .0008, .0004], [.0010, .0013, .0013, .0012, .0006], up=v3(*[(0, -1, .5)] * 5), n=34, k=.001)
    m.group('browhair', k=.0015); m.sweep([(.0110, -.0915, 1.7600), (.0230, -.0905, 1.7690), (.0380, -.0830, 1.7755), (.0520, -.0690, 1.7775), (.0625, -.0520, 1.7715)], [.0022, .0034, .0032, .0024, .0006], [.0020, .0021, .0021, .0018, .0008], up=(0, -1, 0), p=2.4, n=34, k=.001)
    m.mirror(False); m.group('nose', k=.0110); m.sweep([(0, -.0780, 1.7600), (0, -.0860, 1.7440), (0, -.0940, 1.7280), (0, -.0990, 1.7185), (0, -.0965, 1.7110), (0, -.0890, 1.7050), (0, -.0830, 1.6990)], [.0056, .0054, .0062, .0074, .0066, .0050, .0040], [.0090, .0100, .0098, .0078, .0066, .0056, .0040], up=(0, -1, .0), p=2.1, k=.008, n=130); m.mirror(); m.ell((.0080, -.0885, 1.7118), (.0050, .0076, .0052), rotm(rz=-18), k=.007); m.mirror(False)
    m.group('nostril', op=SUB, k=.0018); m.mirror(); m.ell((.0052, -.0925, 1.7058), (.0022, .0036, .0016), rotm(rz=-24), k=.0005); m.mirror(False)
    m.group('lips', k=.0050); m.mirror(); m.sweep([(.0225, -.0790, 1.6862), (.0145, -.0850, 1.6882), (.0062, -.0885, 1.6907), (.0018, -.0885, 1.6896)], [.0014, .0026, .0030, .0027], [.0020, .0032, .0036, .0034], up=(0, -1, 0), k=.004, n=22); m.sweep([(.0200, -.0800, 1.6847), (.0120, -.0850, 1.6812), (.0045, -.0875, 1.6798), (0, -.0880, 1.6796)], [.0014, .0030, .0038, .0039], [.0020, .0034, .0040, .0040], up=(0, -1, 0), k=.004, n=22); m.mirror(False)
    m.group('mouth', op=SUB, k=.0016); m.sweep([(-.0235, -.0810, 1.6862), (-.0140, -.0890, 1.6856), (0, -.0945, 1.6851), (.0140, -.0890, 1.6856), (.0235, -.0810, 1.6862)], [.0005, .0007, .0007, .0007, .0005], [.0040, .0046, .0050, .0046, .0040], up=(0, -1, 0), n=30)
    m.mirror(); m.group('ear', k=.006); m.sweep([(.0690, .0080, 1.7060), (.0745, .0120, 1.7165), (.0785, .0200, 1.7360), (.0800, .0250, 1.7550), (.0765, .0160, 1.7665), (.0715, .0040, 1.7610)], [.0050, .0046, .0050, .0052, .0046, .0036], [.0050, .0042, .0036, .0036, .0036, .0030], up=(1, .3, 0), k=.004, n=30); m.ell((.0730, .0130, 1.7370), (.0045, .0125, .0245), rotm(rz=14), k=.006); m.group('earhole', op=SUB, k=.004); m.ell((.0790, .0100, 1.7380), (.0048, .0070, .0135), rotm(rz=14)); m.mirror(False)
    m.group('neck', k=.016); m.sweep([(0, .034, 1.500), (0, .030, 1.550), (0, .022, 1.600), (0, .014, 1.650), (0, .012, 1.690)], [.0640, .0505, .0455, .0445, .0420], [.0610, .0520, .0490, .0500, .0460], up=(0, -1, 0), k=.02, n=56); m.mirror(); m.sweep([(.0500, .0300, 1.6900), (.0430, .0080, 1.6300), (.0290, -.0170, 1.5600), (.0140, -.0320, 1.5080)], [.0070, .0095, .0095, .0070], k=.016, n=40); m.mirror(False); m.ell((0, -.0255, 1.5880), (.0070, .0080, .0110), k=.012)
    return m


def eye_model():
    m = Model(); m.mirror(); m.group('eye', k=.0); m.ell(EYE, EYER, k=.0); m.mirror(False); return m


# ------------------------------------------------------------------ hair: every lock is its own tapered, grooved band
def lock(m, P, w, t, up=(0, -1, 0), n=None, k=.004, p=1.6, flute=(.05, 2.0, 0.), root=.45):
    P = np.array(P, float); q = np.linspace(0, 1, len(P)); W = w * np.interp(q, [0, .20, .50, .82, 1], [root, .95, 1., .58, .03]); m.sweep(P, W, t * np.interp(q, [0, .2, .6, 1], [.8, 1., .85, .10]), up=up, p=p, k=k, n=n or 8 * len(P), flute=flute)


HC, HR = v3(0, .0150, 1.7850), v3(.0835, .1035, .0945); TIE = v3(0, .1080, 1.8280)
HL = ([0, 26, 46, 60, 72, 86, 100, 118, 142, 180], [31, 31, 27, 14, -8, -5, -12, -30, -44, -50])                       # hairline: azimuth from the front, elevation


def sph(a, e, r=1.): return HC + HR * v3(np.sin(rad(a)) * np.cos(rad(e)), -np.cos(rad(a)) * np.cos(rad(e)), np.sin(rad(e))) * r


def hair_model():
    """combed back tightly: locks run from the hairline over the skull to the tie"""
    m = Model(); m.group('cap', k=.010); m.ell(HC + v3(0, .001, 0), HR * .950); m.ell((0, .0480, 1.7300), (.0560, .0460, .0560), k=.03); m.group('face', op=SUB, k=.006); m.ell((0, -.0980, 1.7440), (.0740, .0800, .0880), p=2.6); m.mirror(); m.ell((.0800, -.0150, 1.7270), (.0200, .0400, .0400), k=.01); m.mirror(False); g = np.random.default_rng(5); td = nz((TIE - HC) / HR); N = 43
    for i in range(N):
        a = -180 + 360 * (i + .5) / N + g.uniform(-1.5, 1.5); e = np.interp(abs(a), *HL); d0 = nz((sph(a, e) - HC) / HR); om = np.arccos(np.clip(d0 @ td, -1, 1)); P = []; lift = g.uniform(.0, .022)
        for t in np.linspace(0, .97, 8): d = (np.sin((1 - t) * om) * d0 + np.sin(t * om) * td) / np.sin(om); P.append(HC + HR * d * (.962 + (.068 + lift) * np.sin(np.pi * min(1, .10 + t * .9)) ** .8))
        P[-1] = TIE + (P[-1] - TIE) * .55 + v3(0, -.004, 0); q = np.linspace(0, 1, 8); w = .0104 * (1 + .45 * (om > 1.6)) * np.interp(q, [0, .16, .55, 1], [.10, .88, 1., .46]); m.group(f'back{i}', k=.0022); m.sweep(P, w, .0088 * np.interp(q, [0, .16, .7, 1], [.30, .9, 1, .8]), up=np.array([nz((x - HC) / HR ** 2) for x in P]), p=1.6, n=46, k=.003, flute=(.10, 2.2, 0.))
    return m


BANG = [(12, 1.17, 1.13, -40, .0098, 24, .8), (30, 1.15, 1.13, -78, .0112, 17, 1.), (50, 1.12, 1.10, -112, .0098, 11, 1.), (-12, 1.17, 1.15, -30, .0085, -24, .7), (-33, 1.14, 1.12, -66, .0100, -20, .9), (-53, 1.11, 1.09, -104, .0088, -11, 1.), (3, 1.21, 1.21, -14, .0050, 34, .5), (40, 1.20, 1.20, -48, .0046, 20, .8), (-22, 1.20, 1.20, -44, .0046, -22, .8)]


def bangs_model():
    """loose locks that fell out of the knot: rise from the hairline, arch forward and hang along the face"""
    m = Model()
    for i, (a, r1, r2, drop, w, da, ln) in enumerate(BANG):
        e = np.interp(abs(a), *HL) + 5; P = [sph(a, e + 4, .99)]
        for t in np.linspace(.14, 1, 7): el = e + 10 * np.sin(np.pi * min(1, t * 2.4)) + (drop - e) * max(0, t - .12) ** 1.15; z = sph(a + da * t ** .8, max(el, -20), r1 + (r2 - r1) * t); z[2] -= max(0, -20 - el) * .00165; z[:2] *= 1 - .10 * max(0, (-20 - el) / 90) ; P.append(z)
        P = np.array(P); m.group(f'bang{i}', k=.0025); lock(m, P, w, w * .36, up=np.array([nz((x - HC) / HR ** 2 * (1, 1, .35)) for x in P]), n=52, flute=(.07, 2.2, 0.))
    return m


TAIL = np.array([(0, .1000, 1.8260), (0, .1480, 1.8460), (0, .1980, 1.8050), (0, .2220, 1.7100), (0, .2160, 1.5800), (0, .2060, 1.4400), (0, .2080, 1.3000), (0, .2220, 1.1700), (0, .2400, 1.0600), (0, .2500, .9800)])


def tail_model():
    """long tail of hair: broad flat locks twisted around each other, loose tips at different heights"""
    m = Model(); n = 80; X = catmull(TAIL, n); T = tangents(X); U = nz(np.cross(T, (1., 0, 0))); g = np.random.default_rng(8); q = np.linspace(0, 1, n); R = np.interp(q, [0, .06, .22, .50, .80, 1], [.008, .018, .034, .036, .030, .022])
    for i in range(13):
        out = i > 8; a = 2 * np.pi * (i * .3819) + 1.6 * q * (1 if i % 2 else -.7); r = R * (.0 if i == 0 else (1.25 if out else .72)) * g.uniform(.9, 1.15) * (1 + (.9 * q ** 3 if out else 0)); e = 1. if i == 0 else g.uniform(.55, .82) if out else g.uniform(.80, 1.0); s = np.linspace(0, e, 14); k = s * (n - 1); I = lambda A: np.stack([np.interp(k, np.arange(n), A[:, c]) for c in range(3)], 1); O = np.cos(a)[:, None] * v3(1, 0, 0) + np.sin(a)[:, None] * U; P = I(X + O * r[:, None]); w = np.interp(s / e, [0, .08, .30, .70, 1], [.32, .70, 1., .74, .03]) * (.032 if i == 0 else .014 if out else g.uniform(.022, .029))
        m.group(f'tail{i}', k=.0035); m.sweep(P, w, w * (.60 if i == 0 else .36), up=I(O) if i else (0, 1, 0), p=1.7, n=76, k=.003, flute=(.07, 2.6, 0.))
    return m


def tie_model():
    m = Model(); m.group('tie', k=.003); d = nz(TAIL[1] - TAIL[0]); u = v3(1, 0, 0); w = np.cross(d, u); c = v3(0, .1210, 1.8380); t = np.linspace(0, 2 * np.pi, 49)
    for s, r in ((-.012, .0200), (-.004, .0220), (.004, .0220), (.012, .0205)): m.sweep(c + d * s + np.cos(t)[:, None] * u * r + np.sin(t)[:, None] * w * r, .0046, .0046, up=d, raw=True, k=.002)
    return m


# ------------------------------------------------------------------ body
S0, EL, WR = JT['UpperArm'], JT['LowerArm'], JT['Hand']


def torso_model(d=0., m=None):
    """chest, back, belly and shoulders of a lean fighter; the sleeveless undershirt is a thin layer of its own"""
    m = m or Model(); C = np.array([(0, .012, .955), (0, .010, 1.030), (0, .012, 1.110), (0, .012, 1.200), (0, .010, 1.300), (0, .012, 1.390), (0, .018, 1.450), (0, .024, 1.500), (0, .028, 1.535)]); m.group('trunk', k=.03); m.sweep(C, np.array([.158, .146, .134, .143, .164, .172, .158, .108, .064]) + d, np.array([.108, .100, .092, .098, .114, .118, .100, .078, .062]) + d, up=(0, -1, 0), p=2.35, n=60)
    m.mirror(); m.group('pec', k=.022); m.ell((.076, -.082, 1.385), v3(.086, .030, .058) + d, rotm(ry=14, rz=10), k=.02); m.group('lat', k=.03); m.ell((.128, .050, 1.330), v3(.046, .058, .110) + d, rotm(ry=-10), k=.03); m.ell((.090, .095, 1.420), v3(.075, .030, .075) + d, k=.03); m.group('trap', k=.03); m.sweep([(.035, .050, 1.600), (.070, .045, 1.545), (.135, .030, 1.515), (.180, .022, 1.500)], [.030, .038, .036, .030], [.030, .034, .032, .030], k=.03)
    m.group('clav', k=.010); m.sweep([(.016, -.0500, 1.478), (.060, -.0480, 1.490), (.115, -.0320, 1.505), (.165, -.004, 1.513)], [.0070, .0066, .0070, .0070], k=.01); m.group('delt', k=.022); m.ell((.205, .014, 1.482), (.058, .060, .058), k=.02); m.group('abs', k=.014)
    for z, w, dd in ((1.270, .036, .100), (1.215, .035, .094), (1.158, .034, .090)): m.ell((.032, -dd + .016, z), v3(.029, .017, .025) + d, p=2.4, k=.012)
    m.group('serr', k=.012)
    for z in (1.300, 1.262, 1.226): m.ell((.124, -.048, z), v3(.020, .020, .013) + d, rotm(ry=24, rz=-40), k=.01)
    m.mirror(False); m.group('sternum', op=SUB, k=.020); m.sweep([(0, -.128, 1.440), (0, -.131, 1.380), (0, -.118, 1.300), (0, -.106, 1.180)], .0045, .011, up=(0, -1, 0)); m.group('throat', op=SUB, k=.016); m.ell((0, -.0780, 1.4960), (.0120, .0120, .0140)); return m


def arm_curve(): y, z = S0[1:]; return y, z


def arm_model():
    """right arm, bare: made on the left side, mirrored by the builder"""
    m = Model(); y, z = S0[1:]; m.group('upper', k=.02); m.sweep([(.150, y, z), (.215, y, z), (.300, y, z - .002), (.390, y, z), (.445, y + .002, z), (.480, y + .003, z)], [.056, .056, .0475, .0425, .0395, .0400], [.058, .057, .0500, .0440, .0400, .0400], up=(0, 0, 1), p=2.1); m.ell((.300, y - .020, z + .016), (.075, .026, .026), k=.02); m.ell((.300, y + .024, z - .010), (.082, .024, .030), k=.02); m.ell((.235, y, z + .010), (.050, .058, .050), k=.02)
    m.group('lower', k=.02); m.sweep([(.440, y + .003, z), (.500, y + .002, z), (.560, y, z), (.640, y - .001, z), (.700, y - .002, z), (.735, y - .002, z)], [.0390, .0435, .0430, .0350, .0290, .0275], [.0390, .0420, .0400, .0310, .0235, .0215], up=(0, 0, 1), p=2.15); m.ell((.525, y - .018, z + .010), (.062, .024, .024), rotm(rz=6), k=.018); m.ell((.530, y + .016, z - .010), (.066, .022, .024), k=.018); m.ell((.470, y + .036, z), (.016, .012, .015), k=.014)
    m.group('wrap', k=.002, g=.0025, w=.004); m.sweep([(.556, y, z), (.600, y, z), (.660, y - .001, z), (.726, y - .002, z)], [.0445, .0415, .0350, .0305], [.0415, .0375, .0305, .0245], up=(0, 0, 1), p=2.15, k=.002); m.plane((-1, 0, 0), (.560, y, z), (.64, y, z, .16), k=.003); return m


def hands_model(): m = Model(); J = human.hand(m, WRI, HAND_L, thin=1.06, bony=.75, nail='nails', nail_len=.004, wristr=.140); return m, J


# ------------------------------------------------------------------ legs
def trouser_model():
    m = Model(); H, K, A = JT['UpperLeg'], JT['LowerLeg'], JT['Foot']; m.group('seat', k=.03); m.sweep([(0, .014, 1.050), (0, .014, .990), (0, .016, .920), (0, .014, .870)], [.150, .164, .160, .120], [.106, .118, .120, .096], up=(0, -1, 0), p=2.5); m.mirror(); m.group('leg', k=.035)
    m.sweep([H + v3(.004, .006, .010), H + v3(.004, .004, -.090), H + v3(.008, .002, -.210), K + v3(.002, .004, .070), K + v3(.002, .006, -.010), K + v3(.002, .014, -.085), K + v3(.000, .016, -.170)], [.094, .096, .086, .072, .067, .0655, .052], [.104, .106, .094, .076, .070, .0690, .054], up=(0, -1, 0), p=2.2, n=50); g = np.random.default_rng(2); m.group('fold', k=.022)
    for z, a0, a1, r in ((.900, -60, 30, .010), (.850, -150, -40, .008), (.800, 20, 120, .009), (.735, -80, 20, .007), (.660, -30, 80, .007), (.600, -120, 0, .009), (.560, -50, 70, .011), (.520, 90, 210, .010), (.490, -90, 40, .009), (.468, 60, 190, .008)):
        P = []; q = np.interp(z, [.35, .43, .51, .59, .74, .86, .96], [.060, .070, .068, .073, .086, .096, .094]); c = H + (K - H) * np.clip((.95 - z) / .43, 0, 1.25)
        for t in np.linspace(0, 1, 6): a = rad(a0 + (a1 - a0) * t); P.append(v3(c[0] + np.sin(a) * q * .98, c[1] - np.cos(a) * q * 1.04 + .004, z + .030 * np.sin(t * 3.1) - .034 * t))
        m.sweep(P, r * np.array([.3, .8, 1, 1, .7, .2]), k=.02)
    m.mirror(False); return m


def boot_model():
    """tall boots: soft shaft with straps, hard toe, thick sole"""
    m = Model(); K, A, T = JT['LowerLeg'], JT['Foot'], JT['Toes']; m.mirror(); m.group('shaft', k=.022); x = A[0]; m.sweep([(x - .004, .014, .425), (x - .002, .018, .370), (x, .026, .290), (x, .030, .200), (x, .030, .130), (x, .022, .085)], [.0680, .0665, .0590, .0470, .0430, .0440], [.0720, .0720, .0660, .0530, .0500, .0540], up=(0, -1, 0), p=2.2, n=44)
    m.group('foot', k=.022); m.sweep([(x, .070, .052), (x, .030, .062), (x + .002, -.030, .060), (x + .005, -.090, .046), (x + .008, -.140, .038), (x + .009, -.180, .032)], [.0330, .0390, .0420, .0465, .0430, .0240], [.0440, .0560, .0480, .0340, .0270, .0170], up=(0, 0, 1), p=2.4, n=40); m.group('toecap', k=.004, g=.0035, w=.005); m.sweep([(x + .006, -.112, .044), (x + .008, -.140, .038), (x + .009, -.182, .032)], [.0490, .0455, .0260], [.0350, .0300, .0190], up=(0, 0, 1), p=2.4, k=.003); m.plane((0, 1, -.35), (x, -.118, .05), (x, -.15, .04, .10), k=.004)
    m.group('sole', k=.003); m.sweep([(x, .098, .0135), (x, .060, .0135), (x + .001, .010, .0135), (x + .003, -.040, .0135), (x + .006, -.095, .0135), (x + .009, -.150, .0135), (x + .010, -.200, .0155)], [.0230, .0380, .0375, .0405, .0500, .0465, .0180], [.0135] * 6 + [.0115], up=(0, 0, 1), p=4.5, n=44); m.group('heel', k=.003); m.sweep([(x, .096, .020), (x, .030, .020)], [.036, .038], [.0200, .0200], up=(0, 0, 1), p=5); m.group('strap', k=.003)
    for z, tilt, r in ((.335, .012, 1.065), (.262, -.010, 1.07), (.186, .010, 1.075)): t = np.linspace(0, 2 * np.pi, 41); a = np.interp(z, [.085, .13, .2, .29, .37, .425], [.044, .043, .047, .059, .0665, .068]) * r; b = np.interp(z, [.085, .13, .2, .29, .37, .425], [.054, .050, .053, .066, .072, .072]) * r; y = np.interp(z, [.085, .13, .2, .29, .37, .425], [.022, .030, .030, .026, .018, .014]); m.sweep(np.stack([x + a * np.sin(t), y - b * np.cos(t), z + tilt * np.cos(t)], 1), .0030, .0115, up=(0, 0, 1), raw=True, p=4., k=.002)
    m.group('cuffb', k=.004); t = np.linspace(0, 2 * np.pi, 49); m.sweep(np.stack([x - .004 + .0735 * np.sin(t), .014 - .0775 * np.cos(t), .418 + .014 * np.cos(t)], 1), .0065, .0170, up=(0, 0, 1), raw=True, p=3.); m.mirror(False); return m


# ------------------------------------------------------------------ clothes
def tank_model():
    """sleeveless undershirt: the body itself, a little thicker, cut at the neck and the arms"""
    m = Model(); torso_model(.0042, m); m.group('neckline', op=SUB, k=.004); m.ell((0, -.105, 1.530), (.064, .110, .125), k=.0); m.ell((0, .060, 1.590), (.085, .080, .095), k=.02); m.mirror(); m.sweep([(.150, .015, 1.640), (.158, .015, 1.500), (.176, .015, 1.400), (.230, .015, 1.330)], [.060, .058, .060, .060], .16, up=(0, 1, 0), k=.02, p=3.); m.mirror(False); m.plane((0, 0, -1), (0, 0, .985), (0, 0, 1.2, .6), k=.004); return m


CC = np.array([(0, .012, .985), (0, .010, 1.050), (0, .012, 1.120), (0, .012, 1.210), (0, .010, 1.305), (0, .012, 1.395), (0, .018, 1.455), (0, .024, 1.505), (0, .028, 1.550)]); CA = np.array([.172, .160, .153, .162, .182, .190, .180, .138, .092]); CB = np.array([.126, .116, .110, .117, .132, .137, .120, .100, .084])


def coat_model():
    """fitted upper part of the coat: the left front is wide and crosses over to the right hip; the right side has no sleeve"""
    m = Model(); m.group('coat', k=.018); m.sweep(CC, CA, CB, up=(0, -1, 0), p=2.45, n=64); m.mirror(); m.ell((.090, .096, 1.420), (.092, .046, .092), k=.03); m.ell((.128, .050, 1.330), (.063, .075, .127), rotm(ry=-10), k=.03); m.ell((.076, -.082, 1.385), (.102, .0435, .074), rotm(ry=14, rz=10), k=.03); m.ell((.205, .014, 1.484), (.064, .067, .064), k=.03); m.sweep([(.060, .046, 1.552), (.120, .034, 1.530), (.185, .020, 1.512)], [.040, .040, .036], k=.03); m.mirror(False)
    m.group('folds', k=.022); g = np.random.default_rng(4)
    for z, a0, a1, r in ((1.100, 20, 130, .008), (1.140, -150, -50, .008), (1.165, 60, 175, .009), (1.215, 30, 110, .007), (1.080, 150, 250, .007), (1.310, 95, 150, .008), (1.345, 60, 105, .007)):
        P = []
        for t in np.linspace(0, 1, 6): a = rad(a0 + (a1 - a0) * t); zz = z + .040 * (t - .5) * (1 if a0 > 0 else -1); P.append(v3(np.sin(a) * np.interp(zz, CC[:, 2], CA) * .99, .012 - np.cos(a) * np.interp(zz, CC[:, 2], CB) * .99, zz))
        m.sweep(P, r * np.array([.3, .8, 1, 1, .7, .2]), k=.02)
    m.group('in', op=SUB, k=.004); m.sweep(np.vstack([[0, .012, .94], CC, [0, .03, 1.62]]), np.concatenate([[.160], CA, [.09]]) - .0085, np.concatenate([[.118], CB, [.085]]) - .0085, up=(0, -1, 0), p=2.45, n=64); m.mirror(); m.ell((.090, .096, 1.420), (.0835, .0375, .0835), k=.03); m.ell((.128, .050, 1.330), (.0545, .0665, .1185), rotm(ry=-10), k=.03); m.ell((.076, -.082, 1.385), (.0935, .0350, .0655), rotm(ry=14, rz=10), k=.03); m.ell((.200, .014, 1.484), (.058, .060, .058), k=.03); m.mirror(False)
    m.group('open', op=SUB, k=.004); P = [(-.012, -.10, 1.600), (-.022, -.12, 1.500), (-.040, -.13, 1.400), (-.062, -.13, 1.280), (-.082, -.12, 1.150), (-.092, -.12, 1.020), (-.094, -.12, .960)]; m.sweep(P, [.090, .078, .060, .044, .032, .024, .022], .090, up=(0, -1, 0), p=6, n=50, k=.0)
    m.group('armR', op=SUB, k=.004); m.sweep([(-.176, .014, 1.560), (-.182, .014, 1.480), (-.176, .014, 1.400)], .030, .080, up=(0, 1, 0), k=.0, p=2.6); m.cone((-.178, .014, 1.482), (-.36, .014, 1.482), .070, .085, k=.0); m.group('armL', op=SUB, k=.004); m.cone((.196, .014, 1.482), (.36, .014, 1.482), .058, .070, k=.0)
    m.group('hem', op=SUB, k=.003); m.ell((0, 0, .86), (.6, .6, .125), p=8., k=0); m.group('lapel', k=.006, g=.0030, w=.006)
    m.sweep([(.080, -.0650, 1.545), (.064, -.1100, 1.480), (.044, -.1330, 1.400), (.016, -.1290, 1.290), (-.020, -.1110, 1.170), (-.046, -.1130, 1.040)], [.022, .034, .038, .034, .027, .022], [.0055, .0062, .0066, .0066, .0062, .0058], up=v3((.5, -1, .3), (.4, -1, .1), (.25, -1, 0), (.1, -1, 0), (-.1, -1, 0), (-.2, -1, 0)), p=3., n=50, k=.004); return m


def collar_model():
    """standing collar, higher on his left, open at the throat"""
    m = Model(); P, U, h = [], [], []; m.group('collar', k=.004)
    for ph in np.linspace(-62, 238, 21): q = v3(np.sin(rad(ph)), -np.cos(rad(ph)), 0); b = .5 + .5 * np.cos(rad(ph - 95)); hh = .034 + .022 * b; P.append(v3(0, .024, 1.522 + .010 * b + .016 * (1 - np.cos(rad(ph))) / 2) + q * v3(.083, .077, 0) + (v3(0, 0, 1) + q * .14) * hh * .8); U.append(nz(v3(0, 0, 1) + q * (.16 + .12 * b))); h.append(hh)
    m.sweep(P, .0052, h, up=np.array(U), p=3.2, n=110); return m


def sleeve_model():
    """left sleeve, wide, with a deep turned-back cuff"""
    m = Model(); y, z = S0[1:]; m.group('sleeve', k=.014); m.sweep([(.150, y, z + .002), (.215, y, z + .002), (.300, y, z - .002), (.390, y, z - .006), (.462, y + .002, z - .008), (.530, y, z - .014), (.600, y, z - .020)], [.066, .066, .062, .060, .061, .070, .082], [.070, .069, .066, .066, .070, .082, .098], up=(0, 0, 1), p=2.15, n=60)
    for x, a, r in ((.250, .3, .008), (.300, 2.4, .008), (.355, 4.2, .009), (.405, 1.1, .008), (.435, 3.1, .010), (.462, 5.0, .010), (.490, .4, .010), (.515, 2.2, .009), (.225, 3.7, .008), (.330, 5.6, .007)): q = [(x + .055 * t - .02, y - np.cos(a + 1.7 * t) * np.interp(x, [.2, .4, .5], [.064, .059, .064]), z - .006 + np.sin(a + 1.7 * t) * np.interp(x, [.2, .4, .5], [.067, .065, .076])) for t in np.linspace(0, 1, 5)]; m.sweep(q, r * np.array([.2, .8, 1, .8, .2]), k=.018)
    m.group('cuff', k=.004); m.sweep([(.532, y, z - .014), (.560, y, z - .017), (.606, y, z - .021)], [.0755, .0800, .0880], [.0875, .0935, .1050], up=(0, 0, 1), p=2.15, k=.0); m.plane((-1, 0, 0), (.538, y, z), (.57, y, z, .16), k=.004); m.plane((1, 0, 0), (.602, y, z), (.57, y, z, .16), k=.004)
    m.group('in', op=SUB, k=.004); m.sweep([(.480, y, z - .010), (.530, y, z - .014), (.640, y, z - .024)], [.046, .062, .082], [.050, .073, .099], up=(0, 0, 1), p=2.15, k=.0); m.group('cut', op=SUB, k=.004); m.ell((.085, y, z), (.085, .2, .2), p=8., k=0); return m


def guard_model():
    """three overlapping plates on the bare right shoulder (made on the left side, mirrored by the builder)"""
    m = Model(); y, z = S0[1:]
    for i, (x0, x1, r0, r1, lift) in enumerate(((.262, .345, .062, .070, .000), (.218, .300, .068, .076, .003), (.150, .250, .070, .083, .006))):
        m.group(f'plate{i}', k=.003); m.sweep([(x0, y, z + lift), ((x0 + x1) / 2, y, z + lift + .003), (x1, y, z + lift)], [r0, (r0 + r1) / 2 + .003, r1], np.array([r0, (r0 + r1) / 2 + .004, r1]) * 1.02, up=(0, 0, 1), p=2.1, k=.0); m.sweep([(x0 - .03, y, z + lift), ((x0 + x1) / 2, y, z + lift + .003), (x1 + .01, y, z + lift)], np.array([r0, (r0 + r1) / 2 + .003, r1]) - .006, (np.array([r0, (r0 + r1) / 2 + .004, r1]) - .006) * 1.02, up=(0, 0, 1), p=2.1, op=SUB, k=.002); m.plane((-1, 0, 0), (x0, y, z), (.24, y, z, .2), k=.003); m.plane(nz(v3(.94, 0, .22)), (x1 - .004, y, z), (.24, y, z, .2), k=.003); m.plane(nz(v3(-.16, 0, -1)), (x1, y, z - .012 + .006 * i), (.24, y, z, .2), k=.004)
    m.group('crest', k=.003); m.sweep([(.170, y - .010, z + .078), (.205, y, z + .112), (.262, y + .006, z + .130), (.318, y + .010, z + .126)], [.0110, .0085, .0055, .0010], [.030, .022, .012, .002], up=(0, 0, 1), p=1.7, n=26, k=.004); return m


def ringp(z, a, b, n=97, c=(0, .013), tilt=(0, 0)): t = np.linspace(0, 2 * np.pi, n); return np.stack([c[0] + a * np.sin(t), c[1] - b * np.cos(t), z + tilt[0] * np.sin(t) + tilt[1] * np.cos(t)], 1)


KNOT = v3(-.150, -.060, 1.030)


def sash_model():
    """wide saffron sash in three turns with a knot on the right hip"""
    m = Model()
    for i, (z, a, b, h, t) in enumerate(((.9985, .1860, .1405, .022, (.004, .001)), (1.031, .1770, .1325, .022, (-.005, .002)), (1.062, .1740, .1300, .020, (.004, -.003)))): m.group(f'turn{i}', k=.006); m.sweep(ringp(z, a, b, tilt=t), .0085, h, up=(0, 0, 1), raw=True, p=2.6, k=.0)
    m.group('knot', k=.007); K = KNOT; m.ell(K + v3(-.004, -.012, .002), (.026, .024, .029), rotm(ry=18), k=.0); m.sweep([K + v3(.004, -.010, .022), K + v3(-.026, -.022, .050), K + v3(-.052, -.020, .030), K + v3(-.044, -.018, -.004), K + v3(-.012, -.016, -.010)], [.007, .016, .020, .016, .007], [.004, .007, .008, .007, .004], up=(-.5, -1, 0), p=2.2, n=30, k=.004); m.sweep([K + v3(.010, -.012, .010), K + v3(.034, -.030, .036), K + v3(.052, -.034, .012), K + v3(.036, -.030, -.014), K + v3(.006, -.016, -.010)], [.006, .013, .017, .013, .006], [.004, .006, .007, .006, .004], up=(0, -1, 0), p=2.2, n=30, k=.004); return m


def emblem_model():
    """gold crescent clasp on the sash and the ring that carries it"""
    m = Model(); c = v3(.030, -.136, 1.034); m.group('ring', k=.002); t = np.linspace(0, 2 * np.pi, 49); m.sweep(c + np.stack([.036 * np.sin(t), -.004 + .010 * np.sin(t) ** 2, .036 * np.cos(t)], 1), .0052, .0052, up=(0, -1, 0), raw=True, k=.0); m.group('moon', k=.002); a = np.linspace(rad(-150), rad(120), 9); m.sweep(c + np.stack([.021 * np.sin(a), np.full(9, -.010), .021 * np.cos(a)], 1), np.array([.001, .0045, .0075, .0095, .0100, .0095, .0075, .0045, .001]), .0040, up=(0, -1, 0), p=1.8, n=40, k=.0); m.group('spokes', k=.002); [m.sweep([c + v3(np.sin(q) * .018, -.006, np.cos(q) * .018), c + v3(np.sin(q) * .036, -.004, np.cos(q) * .036)], .0024, .0030, up=(0, -1, 0), k=.0) for q in (rad(-15), rad(-165), rad(105))]; return m


def cuff_model():
    """iron cuff on the left wrist, the chain hangs from its ring"""
    m = Model(); y, z = S0[1:]; m.group('cuffm', k=.003); m.sweep([(.622, y, z), (.660, y - .001, z), (.706, y - .002, z)], [.0425, .0395, .0370], [.0385, .0350, .0315], up=(0, 0, 1), p=2.3, k=.0); m.sweep([(.60, y, z), (.660, y - .001, z), (.73, y - .002, z)], [.0365, .0335, .0310], [.0325, .0290, .0255], up=(0, 0, 1), p=2.3, op=SUB, k=.002); m.plane((-1, 0, 0), (.626, y, z), (.66, y, z, .1), k=.003); m.plane((1, 0, 0), (.703, y, z), (.66, y, z, .1), k=.003)
    for x, r in ((.633, .0425), (.696, .0385)): t = np.linspace(0, 2 * np.pi, 41); m.group(f'rim{x}', k=.002); m.sweep(np.stack([np.full(41, x), y - r * np.cos(t), z + r * .90 * np.sin(t)], 1), .0042, .0040, up=(1, 0, 0), raw=True, k=.0)
    m.group('lug', k=.003); m.ell((.664, y, z - .040), (.012, .010, .010), k=.0); m.group('ring', k=.001); t = np.linspace(0, 2 * np.pi, 33); m.sweep(np.stack([np.full(33, .664), y + .016 * np.sin(t), z - .058 + .016 * np.cos(t)], 1), .0036, .0036, up=(1, 0, 0), raw=True, k=.0); return m


# ------------------------------------------------------------------ hanging cloth: closed two-sided sheets with folds
def sheet(P, N, th):
    """grid of points (nv, nu, 3) -> thin closed solid. returns V, T, per vertex (v, u, inner side)"""
    nv, nu = P.shape[:2]; n = nz(np.cross(np.gradient(P, axis=1), np.gradient(P, axis=0))); n *= np.sign((n * N).sum(-1).mean()); A = (P + n * th / 2).reshape(-1, 3); B = (P - n * th / 2).reshape(-1, 3); ix = lambda i, k: i * nu + k; i, k = np.meshgrid(np.arange(nv - 1), np.arange(nu - 1), indexing='ij'); i, k = i.ravel(), k.ravel(); T = np.concatenate([np.stack([ix(i, k), ix(i, k + 1), ix(i + 1, k + 1)], 1), np.stack([ix(i, k), ix(i + 1, k + 1), ix(i + 1, k)], 1)])
    a, b, c = A[T[:, 0]], A[T[:, 1]], A[T[:, 2]]; T = T if (np.cross(b - a, c - a) * n.reshape(-1, 3)[T[:, 0]]).sum() > 0 else T[:, ::-1]; o = len(A); ed = np.concatenate([T[:, [0, 1]], T[:, [1, 2]], T[:, [2, 0]]]); key = {tuple(x) for x in ed.tolist()}; bd = np.array([x for x in ed.tolist() if (x[1], x[0]) not in key]); E = np.concatenate([T, T[:, ::-1] + o, np.stack([bd[:, 1], bd[:, 0], bd[:, 0] + o], 1), np.stack([bd[:, 1], bd[:, 0] + o, bd[:, 1] + o], 1)])
    v, u = np.repeat(np.linspace(0, 1, nv), nu), np.tile(np.linspace(0, 1, nu), nv); return np.vstack([A, B]), E, np.stack([np.tile(v, 2), np.tile(u, 2), np.repeat([0., 1.], o)], 1)


# two panels of the coat: angle from the front towards his left, length of the hem below the waist
PANEL = [dict(a=(-24, 183), nu=46, nv=23, L=([-24, 10, 50, 95, 140, 183], [.40, .60, .76, .83, .82, .78]), ch=[-19, 12, 46, 82, 118, 152, 179], K=4, seed=1), dict(a=(176, 320), nu=33, nv=16, L=([176, 215, 255, 295, 320], [.60, .50, .41, .35, .30]), ch=[181, 212, 246, 280, 313], K=3, seed=2)]
WZ = 1.040; HANG = .052                                                                         # the cloth is held by the sash down to here and swings freely below


def panel_point(i, ph, s, fold=True):
    """point of panel i: angle (degrees), distance below the waist (m)"""
    ph, s = np.broadcast_arrays(np.asarray(ph, float), np.asarray(s, float)); q = rad(ph); a = .1735 + .185 * s ** .82; b = .1295 + .182 * s ** .84; e = PANEL[i]['a']; w = np.clip(np.minimum(ph - e[0], e[1] - ph) / 14, 0, 1); f = (.0015 + .034 * s ** .9) * (.45 + .55 * w) * (np.sin(q * 6.7 + 1.1 * i + .8 * np.sin(q * 2.1)) + .35 * np.sin(q * 14.3 + 2.2 * s * 3)) if fold else 0.; o = .0035 if i == 0 else 0.
    return np.stack([np.sin(q) * (a + f + o), .013 - np.cos(q) * (b + f + o), WZ - s + .02 * s * np.cos(q * 3 + i)], -1)


def panel(i):
    p = PANEL[i]; u = np.linspace(0, 1, p['nu']); v = np.linspace(0, 1, p['nv']) ** .95; ph = p['a'][0] + (p['a'][1] - p['a'][0]) * u; L = np.interp(ph, *p['L']) - .018 * np.abs(np.sin(rad(ph) * 6.7 + 1.1 * i)); P = panel_point(i, np.repeat(ph[None], len(v), 0), v[:, None] * L[None]); q = rad(ph); N = np.repeat(np.stack([np.sin(q), -np.cos(q), 0 * q], 1)[None], len(v), 0); V, T, A = sheet(P, N, .0050); return V, T, np.column_stack([A, np.tile(np.repeat(v, p['nu']) * np.tile(L, len(v)), 2), np.tile(np.tile(ph, len(v)), 2), np.full(len(V), i)])


def panel_chain(i, c):
    """bone chain in the middle of the cloth at angle PANEL[i]['ch'][c]"""
    p = PANEL[i]; ph = p['ch'][c]; L = float(np.interp(ph, *p['L'])); return np.array([panel_point(i, ph, s, False) for s in np.linspace(HANG, L, p['K'] + 1)])


SASH = [(KNOT + v3(-.012, -.024, -.012), .44, .030, .10, 11), (KNOT + v3(.016, -.030, -.012), .33, .028, -.16, 12)]


def sash_curve(j, n=60):
    o, L, w, sw, _ = SASH[j]; t = np.linspace(0, 1, n); return o + np.stack([-(.035 + .02 * j) * np.sin(t * 1.5) + .012 * np.sin(t * 5 + j), -.030 * np.sin(t * 1.7) - .008 * np.sin(t * 4 + j), -L * t], 1)


def sash_end(j, nu=9, nv=20):
    o, L, w, sw, seed = SASH[j]; g = np.random.default_rng(seed); C = sash_curve(j, nv); u = np.linspace(-1, 1, nu); v = np.linspace(0, 1, nv)[:, None]; wd = w * (.42 + .75 * np.minimum(v * 2.2, 1) + .25 * v); a = .35 + sw * 3 * v; side = np.concatenate([-np.cos(a), -np.sin(a), 0 * a], 1); nn = np.concatenate([-np.sin(a), np.cos(a) * -1, 0 * a], 1); P = C[:, None] + side[:, None] * (u * wd)[..., None] + nn[:, None] * ((.004 + .009 * v) * np.sin(u * 4.2 + 2.2 * v + j))[..., None]; P[..., 2] -= (.035 * v ** 6 * (1 - np.abs(u)) * 1.0); V, T, A = sheet(P, np.repeat(nn[:, None], nu, 1), .0040); return V, T, np.column_stack([A, np.full(len(V), j)])


# ------------------------------------------------------------------ the scythe (own space: z along the pole, -y towards the blade, origin at the right-hand grip) and the chain
SCY = v3(-1.15, .05, 1.000); BUTT, TOP = -.900, .800
BLADE = np.array([(0, .055, .765), (0, -.060, .848), (0, -.240, .905), (0, -.450, .892), (0, -.660, .802), (0, -.830, .652), (0, -.930, .480), (0, -.968, .325)])


def blade_model():
    m = Model(); m.push(t=SCY); m.group('blade', k=.004); m.sweep(BLADE, [.030, .072, .096, .102, .092, .070, .038, .0015], [.0100, .0120, .0118, .0110, .0098, .0082, .0056, .0014], up=(1, 0, 0), p=1.62, n=110, k=.0); m.sweep([(0, .010, .800), (0, .115, .842), (0, .205, .826), (0, .275, .765)], [.046, .036, .022, .0012], [.0105, .0092, .0066, .0010], up=(1, 0, 0), p=1.45, n=50, k=.004)
    for a, l in ((.30, .060), (.47, .052), (.63, .044)): X = catmull(BLADE, 100); T = tangents(X); i = int(a * 99); n = nz(np.cross((1, 0, 0), T[i])); n = n if n[2] > 0 else -n; w = np.interp(a, np.linspace(0, 1, 8), [.030, .072, .096, .102, .092, .070, .038, .0015]); c = X[i] + n * w * .78; m.sweep([c, c + n * l * .55 - T[i] * .010, c + n * l * 1.0 - T[i] * l * .75], [.026, .015, .001], [.0070, .0050, .0008], up=(1, 0, 0), p=1.6, n=22, k=.010)
    m.group('hole', op=SUB, k=.0015); m.ell((0, -.212, .896), (.05, .044, .044), k=.0); m.group('moon', k=.0015); m.ell((0, -.199, .907), (.0085, .0375, .0375), k=.0); m.pop(); return m


def pole_model():
    m = Model(); m.push(t=SCY); m.group('pole', k=.003); m.sweep([(0, 0, BUTT), (0, 0, -.4), (0, 0, .2), (0, 0, TOP - .02)], [.0165, .0175, .0175, .0170], up=(0, -1, 0), n=8, k=.0); m.group('grip', k=.0015)
    for a, b in ((-.150, .120), (-.640, -.430)): m.sweep([(0, 0, a), (0, 0, a + .004), (0, 0, (a + b) / 2), (0, 0, b - .004), (0, 0, b)], [.0190, .0208, .0212, .0208, .0190], up=(0, -1, 0), p=2., k=.0)
    m.pop(); return m


def fitting_model():
    """metal on the pole: socket of the blade, bands, butt cap with the ring for the chain"""
    m = Model(); m.push(t=SCY); m.group('socket', k=.004); m.sweep([(0, 0, .640), (0, 0, .700), (0, 0, .800), (0, 0, .880), (0, 0, .930)], [.0225, .0265, .0300, .0290, .0190], up=(0, -1, 0), n=30, k=.0); m.sweep([(0, 0, .915), (0, 0, .965), (0, 0, 1.035)], [.0180, .0125, .0010], up=(0, -1, 0), p=1.6, n=16, k=.004); m.sweep([(0, .018, .735), (0, .050, .790), (0, .040, .860)], [.012, .016, .009], [.010, .012, .008], up=(1, 0, 0), n=20, k=.008); m.sweep([(0, -.012, .725), (0, -.062, .772), (0, -.105, .800)], [.020, .017, .003], [.013, .013, .010], up=(1, 0, 0), n=20, k=.008)
    for i, z in enumerate((.648, .716, .872, .150, -.180, -.400, -.665)): t = np.linspace(0, 2 * np.pi, 37); r = np.interp(z, [-.9, .6, .65, .72, .80, .88], [.0195, .0195, .0245, .0290, .0315, .0305]); m.group(f'band{i}', k=.0015); m.sweep(np.stack([r * np.cos(t), r * np.sin(t), np.full(37, z)], 1), .0050, .0042, up=(0, 0, 1), raw=True, p=3., k=.0)
    m.group('butt', k=.003); m.sweep([(0, 0, BUTT + .085), (0, 0, BUTT + .030), (0, 0, BUTT - .010), (0, 0, BUTT - .040)], [.0205, .0230, .0225, .0120], up=(0, -1, 0), n=20, k=.0); m.group('eye', k=.002); t = np.linspace(0, 2 * np.pi, 41); m.sweep(np.stack([0 * t, .0235 * np.sin(t), BUTT - .062 + .0235 * np.cos(t)], 1), .0056, .0056, up=(1, 0, 0), raw=True, k=.0); m.pop(); return m


LINK, LW, LR, NCH = .080, .044, .0064, 28; PITCH = LINK - 2 * LR; SEG = 2 * PITCH


def link_mesh(ns=12, nr=6):
    """one oval link around the origin, long side along z, flat side facing x"""
    h = (LINK - LW) / 2; w = LW / 2 - LR; t = np.linspace(0, 2 * np.pi, ns, endpoint=False) + np.pi / ns; c = np.stack([0 * t, w * np.cos(t), w * np.sin(t) + np.sign(np.sin(t)) * h], 1); o = np.stack([0 * t, np.cos(t), np.sin(t)], 1); V, T, A = [], [], []
    for i in range(ns):
        for k in range(nr): a = 2 * np.pi * k / nr; V.append(c[i] + LR * (np.cos(a) * o[i] + np.sin(a) * v3(1, 0, 0))); A.append((i / ns, k / nr))
    ix = lambda i, k: (i % ns) * nr + k % nr
    for i in range(ns):
        for k in range(nr): T += [(ix(i, k), ix(i + 1, k), ix(i + 1, k + 1)), (ix(i, k), ix(i + 1, k + 1), ix(i, k + 1))]
    V, T = np.array(V), np.array(T); a, b, cc = V[T[:, 0]], V[T[:, 1]], V[T[:, 2]]; cen = np.repeat(c, nr, 0); T = T if (np.cross(b - a, cc - a) * (a - cen[T[:, 0]])).sum() > 0 else T[:, ::-1]; return V, T, np.array(A)


CUFFRING = v3(.664, .022, 1.4060)


def _march(f):
    E = SCY + v3(0, 0, BUTT - .0855); z0 = .0230; K = np.array([CUFFRING, CUFFRING + v3(.004, .010, -.45), CUFFRING + v3(.010, .030, -.95), (.690, .080, .150), (.690, .160, .040), (.640, .330 * f, z0), (.300, .560 * f, z0), (-.250, .640 * f, z0), (-.750, .560 * f, z0), (-1.080, .420 * f, z0), (-1.205, .235, z0), (E[0] - .010, .110, .036), E, E + v3(0, -.3, 0)]); C = catmull(K, 5000); P = [C[0]]; i = 0
    while len(P) <= NCH:
        while np.linalg.norm(C[i] - P[-1]) < SEG: i += 1
        P.append(P[-1] + nz(C[i] - P[-1]) * SEG)
    return np.array(P), E


def chain_path():
    """joints of the chain at rest: from the ring of the cuff to the floor, behind the feet, to the butt of the scythe. every bone is SEG long"""
    f = min(np.linspace(.85, 1.25, 161), key=lambda f: np.linalg.norm(np.subtract(*[(p[-1], e) for p, e in [_march(f)]][0]))); P, E = _march(f); P = P + np.linspace(0, 1, NCH + 1)[:, None] ** 4 * (E - P[-1])
    for i in range(NCH): P[i + 1] = P[i] + nz(P[i + 1] - P[i]) * SEG
    return P


def chain_frames():
    """rotation (z along the bone) and position of every bone of the chain at rest"""
    P = chain_path(); out = []; x = v3(0, 1., 0)
    for i in range(len(P) - 1): z = nz(P[i + 1] - P[i]); x = nz(x - z * (x @ z)); out.append((np.stack([x, np.cross(z, x), z], 1), P[i])); 
    return out


QT = np.array([[0., -1, 0], [1, 0, 0], [0, 0, 1]])                                               # every second link is turned by a right angle


def chain_rest(): return [(R if k == 0 else R @ QT, x + R[:, 2] * PITCH * (k + .5)) for R, x in chain_frames() for k in (0, 1)]


PARTS = dict(head=(head_model, .0024, (.80, .62, .52)), eyes=(eye_model, .0022, (.9, .9, .88)), hair=(hair_model, .0026, (.13, .14, .19)), bangs=(bangs_model, .0018, (.13, .14, .19)), tail=(tail_model, .0036, (.13, .14, .19)), tie=(tie_model, .0020, (.80, .58, .22)), torso=(torso_model, .0040, (.80, .62, .52)), arm=(arm_model, .0034, (.80, .62, .52)), hand=(lambda: hands_model()[0], .0024, (.80, .62, .52)), trouser=(trouser_model, .0050, (.20, .22, .27)), boot=(boot_model, .0036, (.24, .20, .18)), tank=(tank_model, .0040, (.16, .17, .21)), coat=(coat_model, .0036, (.74, .70, .62)), collar=(collar_model, .0028, (.74, .70, .62)), sleeve=(sleeve_model, .0036, (.74, .70, .62)), guard=(guard_model, .0030, (.70, .66, .58)), sash=(sash_model, .0030, (.66, .40, .12)), emblem=(emblem_model, .0018, (.80, .58, .22)), cuff=(cuff_model, .0020, (.42, .43, .46)), blade=(blade_model, .0036, (.36, .37, .41)), pole=(pole_model, .0030, (.16, .12, .11)), metal=(fitting_model, .0026, (.62, .46, .20)))


def clay(only=None):
    try: D = pickle.load(open('out/rovan/clay.pkl', 'rb'))
    except Exception: D = {}
    for k, (f, h, c) in PARTS.items():
        if only and k not in only: continue
        t = time.time(); V, F, N = f().mesh(h, verbose=False); T = np.concatenate([F[:, [0, 1, 2]], F[:, [0, 2, 3]]]); D[k] = (V, T, N, c); print(f'{k:9s} {len(T):7d} tris  z {V[:, 2].min():.2f}..{V[:, 2].max():.2f}  {time.time() - t:.1f}s', flush=True)
    for k, L, c in (('panels', [panel(i)[:2] for i in (0, 1)], (.74, .70, .62)), ('sashends', [sash_end(j)[:2] for j in (0, 1)], (.66, .40, .12))):
        VV, TT, o = [], [], 0
        for V, T in L: VV.append(V); TT.append(T + o); o += len(V)
        V, T = np.concatenate(VV), np.concatenate(TT); D[k] = (V, T, tp.tnormals(V, T), c); print(k, len(T))
    pickle.dump(D, open('out/rovan/clay.pkl', 'wb'))


if __name__ == '__main__': clay(sys.argv[1].split(',') if len(sys.argv) > 1 else None)
