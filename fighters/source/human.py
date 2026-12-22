"""shared sculpting blocks for people: hands in T-pose, returns joints for the rig"""
import numpy as np
from sdf import *
v3 = lambda *a: np.array(a, float)
FINGERS = ('Index', 'Middle', 'Ring', 'Little')
MCP = dict(Index=(.468, .108, .002), Middle=(.490, .036, .010), Ring=(.466, -.035, .004), Little=(.424, -.100, -.012))
LEN = dict(Index=(.222, .134, .108), Middle=(.248, .154, .112), Ring=(.230, .144, .108), Little=(.174, .100, .094))
RAD = dict(Index=.0415, Middle=.0425, Ring=.0400, Little=.0350)
SPR = dict(Index=4, Middle=0, Ring=-4, Little=-10)
THUMB = [(.10, .075, -.035), (.285, .190, -.052), (.410, .262, -.056), (.530, .322, -.056)]


def hand_joints(wrist, L, spread=1.0):
    """left hand (+x), fingers along +x, thumb forward (-y), back of the hand up"""
    w = lambda p: v3(wrist[0] + p[0] * L, wrist[1] - p[1] * L, wrist[2] + p[2] * L); J = {}
    for f in FINGERS:
        a = np.radians(SPR[f] * spread); d = v3(np.cos(a), np.sin(a), 0); p = v3(*MCP[f]); q = [p]
        for l in LEN[f]: p = p + d * l; q.append(p)
        J[f] = np.array([w(x) for x in q])
    J['Thumb'] = np.array([w(x) for x in THUMB]); return J


def hand(m, wrist, L, thin=1.0, bony=0.0, nail=None, nail_len=.0, mirror=True, spread=1.0, k=1.0, wristr=.125):
    """sculpt both hands. thin: finger thickness, bony 0..1: knuckles and tendons, nail: name of the nail group"""
    J = hand_joints(wrist, L, spread); w = lambda p: v3(wrist[0] + p[0] * L, wrist[1] - p[1] * L, wrist[2] + p[2] * L)
    if mirror: m.mirror()
    m.group('palm', k=.05 * L * k)
    m.sweep([w((-.10, 0, 0)), w((.02, .0, 0)), w((.13, .008, .004)), w((.28, .010, .006)), w((.42, .004, .004)), w((.475, .002, 0))], np.array([wristr, wristr * .98, .160, .196, .196, .165]) * L, np.array([wristr * .80, wristr * .74, .082, .078, .066, .052]) * L, up=(0, 0, 1), p=2.5, k=.04 * L)
    m.ell(w((.20, .105, -.040)), v3(.150, .072, .062) * L, rotm(rz=-26), k=.07 * L)                          # ball of the thumb
    m.ell(w((.24, -.115, -.030)), v3(.165, .062, .052) * L, rotm(rz=4), k=.07 * L)                           # heel of the palm
    for f in FINGERS: m.ell(w((MCP[f][0] - .045, MCP[f][1], -.028)), v3(.058, .044, .040) * L, k=.05 * L)
    m.ell(w((.28, .0, -.105)), v3(.100, .075, .045) * L, op=SUB, k=.09 * L)
    if bony:
        for f in FINGERS: m.sweep([w((.08, MCP[f][1] * .35, .066)), w((.28, MCP[f][1] * .8, .070)), w((MCP[f][0], MCP[f][1], .036))], np.array([.012, .014, .022]) * L * (.6 + .7 * bony), k=.05 * L)
    for f in FINGERS + ('Thumb',):
        q = J[f]; th = f == 'Thumb'; r = (.050 if th else RAD[f]) * L * thin; m.group('f' + f, k=(.055 if th else .045) * L * k, g=.0)
        d = unit(q[-1] - q[-2]); up = v3(0, .45, 1) if th else v3(0, 0, 1)
        pts = [q[0] - (q[1] - q[0]) * (.10 if th else .22)]; a = [r * 1.08]; b = [r * 1.04]
        for i in range(3):
            l = q[i + 1] - q[i]; kn = 1.0 + .10 * bony
            if i: pts.append(q[i]); a.append(r * (1.0 - .045 * i) * kn); b.append(r * (.98 - .05 * i) * kn)
            for t, s in ((.33, .93 - .05 * bony), (.68, .92 - .05 * bony)): pts.append(q[i] + l * t); a.append(r * (1.02 - .05 * (i + t)) * s); b.append(r * (1.0 - .055 * (i + t)) * s)
        a[-1] = r * .86; b[-1] = r * .80; pts.append(q[3] - d * r * .55); a.append(r * .74); b.append(r * .66); pts.append(q[3] - d * r * .08); a.append(r * .30); b.append(r * .27)
        m.sweep(pts, a, b, up=up, p=2.25, k=.02 * L, n=len(pts) * 4)
        for i in range(3):                                                                                     # finger pads
            c = q[i] + (q[i + 1] - q[i]) * (.52 if i < 2 else .55); m.ell(c - unit(up) * r * .40, (np.linalg.norm(q[i + 1] - q[i]) * .36, r * .74, r * .56), frame(x=q[i + 1] - q[i], z=up), k=.03 * L)
    if nail is not None:
        m.group(nail, k=.010 * L, g=-.010 * L, w=.014 * L)
        for f in FINGERS + ('Thumb',):
            q = J[f]; th = f == 'Thumb'; r = (.050 if th else RAD[f]) * L * thin; d = unit(q[3] - q[2]); u = unit(v3(0, .45, 1) if th else v3(0, 0, 1)); e = q[3]
            m.sweep([e - d * r * 1.75 + u * r * .52, e - d * r * .9 + u * r * .62, e - d * r * .1 + u * r * .46, e + d * (nail_len * L * .6) + u * r * .28, e + d * (nail_len * L + r * .06) + u * r * .02], np.array([.40, .62, .56, .34 if nail_len else .42, .06 if nail_len else .30]) * r, np.array([.16, .24, .24, .18, .05]) * r, up=u, p=2.3, k=.004 * L, n=17)
    if mirror: m.mirror(False)
    return J
