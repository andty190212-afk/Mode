"""what the human Orrik is made of: sculpt, detail of the fine mesh, triangles, texel weight, atlas, material, mirrored (1 both sides)"""
import numpy as np, apo_model as G
OUT = 'out/apo'; SETS = 'AB'
SPEC = dict(mask=(G.mask_model, .0018, 7200, 2.5, 'A', 'body', 0), jaw=(G.jaw_model, .0016, 2600, 2.1, 'A', 'body', 0), lens=(G.lens_model, .0014, 800, 1.7, 'A', 'glow', 1), rim=(G.rim_model, .0010, 5200, 1.8, 'A', 'body', 1), hood=(G.hood_model, .0026, 6800, 1.25, 'A', 'body', 0), scarf=(G.scarf_model, .0026, 2600, 1.1, 'A', 'body', 0), hand=(lambda: G.hands_model()[0], .0018, 7800, 1.75, 'A', 'body', 1), arm=(G.arm_model, .0028, 620, .9, 'A', 'body', 1),
            buttons=(G.buttons_model, .0011, 9400, 1.5, 'A', 'body', 0), gem=(G.gem_model, .0014, 240, 1.7, 'A', 'glow', 0), glass=(G.glass_model, .0014, 1100, 1.4, 'A', 'glow', 0), bottles=(G.bottles_model, .0014, 660, 1.4, 'A', 'glow', 0), flask=(G.flask_model, .0022, 520, 1.4, 'A', 'glow', 0), cage=(G.cage_model, .0015, 2700, 1.4, 'A', 'body', 0), trinket=(G.trinket_model, .0009, 2000, 1.4, 'A', 'body', 0), cane=(G.cane_model, .0018, 2800, 1.35, 'A', 'cane', 0), canebrass=(G.canebrass_model, .0010, 2900, 1.6, 'A', 'cane', 0), knob=(G.knob_model, .0016, 360, 1.7, 'A', 'caneglow', 0),
            vest=(G.vest_model, .0036, 3600, 1.05, 'B', 'clothes', 0), coat=(G.coat_model, .0028, 8600, 1.1, 'B', 'clothes', 0), sleeve=(G.sleeve_model, .0028, 3300, 1.0, 'B', 'clothes', 1), mantle=(G.mantle_model, .0028, 8000, 1.15, 'B', 'clothes', 0), trouser=(G.trouser_model, .0036, 5200, .8, 'B', 'clothes', 0), boot=(G.boot_model, .0024, 6800, 1.0, 'B', 'clothes', 1), belt=(G.belt_model, .0020, 4600, 1.15, 'B', 'clothes', 0))
SOUPS = dict(quills=(lambda: [G.quills()], .75, 'A', 'body', 0), panels=(lambda: [G.panel(i) for i in (0, 1)], 1.0, 'B', 'clothes', 0))
TIMES = {}; COST = dict(hood=8., coat=8., mantle=8., vest=8.); AGG = dict(mask=4., rim=4., buttons=4., trinket=4.)
_sd = {}


def _in(f, d, c):
    """is the point inside the body thickened by d?"""
    from sdf import Model, eval_points
    k = (f.__name__, d)
    if k not in _sd: m = Model(); m.group('x', k=.02); f(m, d); _sd[k] = m.compile()
    return eval_points(np.ascontiguousarray(c, np.float64), _sd[k]) < 0


CLIP = dict(mask=lambda c: c[:, 1] < .022, scarf=lambda c: (c[:, 2] > 1.694) & (c[:, 2] < 1.868) & (c[:, 1] < .058), arm=lambda c: c[:, 0] > .655, trouser=lambda c: (c[:, 2] < 1.125) & (c[:, 2] > .455), vest=lambda c: (np.abs(c[:, 0]) < .118) & (c[:, 1] < -.015) & (c[:, 2] > 1.095) & (c[:, 2] < 1.725), hood=lambda c: ~(_in(G.hood_body, -.0050, c) & (c[:, 1] > .045)), coat=lambda c: ~(_in(G.bulk, G.D0 - .0050, c) & ~((c[:, 1] < -.02) & (np.abs(c[:, 0]) < .115))), mantle=lambda c: ~(_in(G.mantle_shape, .0125, c) & (c[:, 2] > 1.535) & (np.abs(c[:, 0]) > .05) & (np.abs(c[:, 0]) < .265)))
OCC = dict(mask=('mask', 'hood', 'rim', 'jaw', 'scarf'), jaw=('jaw', 'mask', 'scarf', 'hood'), rim=('rim', 'mask', 'lens'), hood=('hood', 'mask', 'quills', 'mantle'), scarf=('scarf', 'jaw', 'hood', 'mask', 'vest'), hand=('hand', 'arm', 'sleeve'), arm=('arm', 'sleeve', 'hand'), buttons=('buttons', 'vest', 'coat', 'mantle', 'belt'), cage=('cage', 'flask', 'trinket'), trinket=('trinket', 'cage', 'bottles', 'panels'), cane=('cane', 'canebrass'), canebrass=('canebrass', 'cane', 'knob'), vest=('vest', 'coat', 'mantle', 'belt', 'glass', 'scarf', 'jaw'), coat=('coat', 'mantle', 'belt', 'vest', 'glass', 'buttons', 'sleeve'), sleeve=('sleeve', 'mantle', 'coat', 'arm'),
           mantle=('mantle', 'coat', 'quills', 'buttons', 'hood', 'sleeve'), trouser=('trouser', 'panels', 'boot', 'belt'), boot=('boot', 'trouser', 'panels'), belt=('belt', 'coat', 'panels', 'glass', 'buttons', 'mantle', 'vest'), quills=('quills', 'hood', 'mantle'), panels=('panels', 'belt', 'trouser', 'boot'))
SMOOTH = dict(mask=3.5, jaw=3.5); SPLIT = dict(panels=5); AOMIN = dict(panels=.42, trouser=.35, boot=.20, coat=.12, sleeve=.15)
FAR = dict(mask=.07, jaw=.06, rim=.02, hood=.10, scarf=.08, hand=.04, arm=.08, buttons=.03, cage=.04, trinket=.03, cane=.05, canebrass=.03, vest=.10, coat=.12, sleeve=.10, mantle=.10, trouser=.18, boot=.10, belt=.05, quills=.05, panels=.30)
REACH = dict(rim=.004, buttons=.004, trinket=.003, canebrass=.004, gem=.004, glass=.004, bottles=.004, cage=.005, hand=.006, jaw=.006, cane=.006, lens=.004, belt=.006); EPS = dict(mask=.0009, jaw=.0009, lens=.0008, rim=.0005, hood=.0013, scarf=.0014, hand=.0008, arm=.0014, buttons=.0006, gem=.0008, glass=.0007, bottles=.0007, flask=.0012, cage=.0008, trinket=.0005, cane=.0009, canebrass=.0006, knob=.0008, vest=.0014, coat=.0013, sleeve=.0013, mantle=.0013, trouser=.0016, boot=.0012, belt=.0010)


def painters(mode=''): import apo_paint as p; return {k: getattr(p, k) for k in list(SPEC) + list(SOUPS)}
