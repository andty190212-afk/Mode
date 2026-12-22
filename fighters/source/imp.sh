#!/bin/bash
# companion import settings for Godot: imp.sh name.glb fps > name.glb.import
cat <<X
[remap]

importer="scene"
importer_version=1
type="PackedScene"

[deps]

source_file="res://$1"

[params]

nodes/apply_root_scale=true
nodes/root_scale=1.0
nodes/use_name_suffixes=true
meshes/ensure_tangents=true
meshes/generate_lods=true
meshes/create_shadow_meshes=true
skins/use_named_skins=true
animation/import=true
animation/fps=$2
animation/trimming=false
animation/remove_immutable_tracks=false
_subresources={
"nodes": {
"PATH:AnimationPlayer": {
"optimizer/enabled": false
}
}
}
gltf/naming_version=2
gltf/embedded_image_handling=1
gltf/texture_map_mode=1
X
