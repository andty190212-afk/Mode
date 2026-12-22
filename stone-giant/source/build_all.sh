#!/bin/bash
# Полная сборка: формы -> детализация -> фото -> GLB
set -e
cd "$(dirname "$0")"; export PY=${PY:-python}
mkdir -p cache bake
$PY figure.py 0.010 eyes,teeth
$PY sculpt.py giant 0.0076
$PY sculpt.py snake 0.0072
$PY sculpt.py pants 0.0085
$PY sculpt.py base 0.0105
$PY check.py hi_giant hi_snake hi_pants hi_base eyes teeth mouth_tongue
./render_photos.sh
$PY photos.py F ../photos
$PY export.py hi_giant 100000 4096
$PY export.py hi_snake 80000 4096
$PY export.py hi_pants 14000 2048
$PY export.py hi_base 22000 2048
$PY export.py ao hi_giant 2048
$PY export.py ao hi_snake 2048
$PY export.py ao hi_pants 1024
$PY export.py ao hi_base 1024
$PY pack.py ../stone_giant.glb
