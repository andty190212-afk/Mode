"""rest orientations of Godot's SkeletonProfileHumanoid (x, y, z axes of every bone, relative to its parent, glTF space)"""
import numpy as np
A = lambda x, y, z: np.array([x, y, z], float).T
I = np.eye(3); q = .5 ** .5; a, b = .57735, .816497
LOC = dict(Root=I, Hips=I, Spine=I, Chest=I, UpperChest=I, Neck=I, Head=I, LeftEye=A((1, 0, 0), (0, 0, 1), (0, -1, 0)), RightEye=A((1, 0, 0), (0, 0, 1), (0, -1, 0)), Jaw=A((-1, 0, 0), (0, 0, 1), (0, 1, 0)),
           LeftShoulder=A((0, 0, 1), (1, 0, 0), (0, 1, 0)), LeftUpperArm=A((-1, 0, 0), (0, 1, 0), (0, 0, -1)), LeftLowerArm=A((0, 0, 1), (0, 1, 0), (-1, 0, 0)), LeftHand=A((0, 0, -1), (0, 1, 0), (1, 0, 0)), LeftThumbMetacarpal=A((0, 0, -1), (-a, b, 0), (b, a, 0)),
           RightShoulder=A((0, 0, -1), (-1, 0, 0), (0, 1, 0)), RightUpperArm=A((-1, 0, 0), (0, 1, 0), (0, 0, -1)), RightLowerArm=A((0, 0, -1), (0, 1, 0), (1, 0, 0)), RightHand=A((0, 0, 1), (0, 1, 0), (-1, 0, 0)), RightThumbMetacarpal=A((0, 0, 1), (a, b, 0), (-b, a, 0)),
           LeftUpperLeg=A((-1, 0, 0), (0, -1, 0), (0, 0, 1)), LeftLowerLeg=A((-1, 0, 0), (0, 1, 0), (0, 0, -1)), LeftFoot=A((-1, 0, 0), (0, 0, -1), (0, -1, 0)), LeftToes=A((-1, 0, 0), (0, 1, 0), (0, 0, -1)))
for k in ('UpperLeg', 'LowerLeg', 'Foot', 'Toes'): LOC['Right' + k] = LOC['Left' + k]
PAR = dict(Root=None, Hips='Root', Spine='Hips', Chest='Spine', UpperChest='Chest', Neck='UpperChest', Head='Neck', LeftEye='Head', RightEye='Head', Jaw='Head')
for s in ('Left', 'Right'):
    PAR.update({s + 'Shoulder': 'UpperChest', s + 'UpperArm': s + 'Shoulder', s + 'LowerArm': s + 'UpperArm', s + 'Hand': s + 'LowerArm', s + 'ThumbMetacarpal': s + 'Hand', s + 'ThumbProximal': s + 'ThumbMetacarpal', s + 'ThumbDistal': s + 'ThumbProximal', s + 'UpperLeg': 'Hips', s + 'LowerLeg': s + 'UpperLeg', s + 'Foot': s + 'LowerLeg', s + 'Toes': s + 'Foot'})
    for f in ('Index', 'Middle', 'Ring', 'Little'): PAR.update({f'{s}{f}Proximal': s + 'Hand', f'{s}{f}Intermediate': f'{s}{f}Proximal', f'{s}{f}Distal': f'{s}{f}Intermediate'})
for k in PAR: LOC.setdefault(k, I)


def glob(k):
    """orientation of the bone in glTF space at rest (orthonormalised)"""
    R = LOC[k]; u, _, v = np.linalg.svd(R); R = u @ v; return R if PAR[k] is None else glob(PAR[k]) @ R


from skel import C2G
def rest(k): return C2G.T @ glob(k)                                                             # in model space
