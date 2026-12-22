"""baked light meshes -> one GLB.  python pack.py out.glb"""
import bpy, sys, numpy as np, os
from export import add_mesh, lowpoly
bpy.ops.wm.read_factory_settings(use_empty=True)
for a in ('io_scene_gltf2',):
    try: bpy.ops.preferences.addon_enable(module=a)
    except Exception as e: print('addon', a, e)
root = bpy.data.objects.new('StoneGiant', None); bpy.context.scene.collection.objects.link(root)
names = {'hi_giant': ('Giant', .68), 'hi_snake': ('Serpent', .60), 'hi_pants': ('Trousers', .86), 'hi_base': ('RockBase', .82)}
for k, (nm, rough) in names.items():
    d = np.load(f'bake/{k}_low.npz'); ob = add_mesh(nm, d['V'], d['F'], repair=False); ob.parent = root
    uv = ob.data.uv_layers.new(name='UVMap'); uv.data.foreach_set('uv', d['UV'].ravel())
    m = bpy.data.materials.new(nm); m.use_nodes = True; nt = m.node_tree; b = nt.nodes['Principled BSDF']; b.inputs['Roughness'].default_value = rough; b.inputs['Specular IOR Level'].default_value = .35
    c = nt.nodes.new('ShaderNodeTexImage'); c.image = bpy.data.images.load(os.path.abspath(f'bake/{k}_color.png')); nt.links.new(c.outputs[0], b.inputs['Base Color'])
    n = nt.nodes.new('ShaderNodeTexImage'); n.image = bpy.data.images.load(os.path.abspath(f'bake/{k}_normal.png')); n.image.colorspace_settings.name = 'Non-Color'
    nm_ = nt.nodes.new('ShaderNodeNormalMap'); nt.links.new(n.outputs[0], nm_.inputs['Color']); nt.links.new(nm_.outputs[0], b.inputs['Normal']); ob.data.materials.append(m)
for k, nm, col, rough, tris in (('teeth', 'Teeth', (.74, .67, .50), .32, 9000), ('mouth_tongue', 'Tongue', (.30, .035, .035), .3, 5000), ('eyes', 'Eyes', (.30, .20, .0), .25, 6000)):
    v, t = lowpoly(k + '.npz', tris); ob = add_mesh(nm, v, t); ob.parent = root
    m = bpy.data.materials.new(nm); m.use_nodes = True; b = m.node_tree.nodes['Principled BSDF']; b.inputs['Base Color'].default_value = (*col, 1); b.inputs['Roughness'].default_value = rough
    if k == 'eyes': b.inputs['Emission Color'].default_value = (1, .78, .0, 1); b.inputs['Emission Strength'].default_value = 1.0
    ob.data.materials.append(m)
tot = sum(len(o.data.polygons) for o in bpy.data.objects if o.type == 'MESH'); print('triangles', tot)
out = os.path.abspath(sys.argv[1])
bpy.ops.export_scene.gltf(filepath=out, export_format='GLB', export_image_format='JPEG', export_image_quality=88, export_yup=True, export_apply=False, export_animations=False)
print('glb', os.path.getsize(out) / 1e6, 'MB')
