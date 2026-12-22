#!/bin/bash
# engine check of one file after a real editor import: gdi.sh name.glb
cd "$(dirname "$0")"; G=/nix/store/vwx5vz8w9a8h4b3yxpf941r0kz1rzc40-godot-4.8-stable/bin/godot; export HOME=$PWD/../gdhome; P=${2:-../gdi}; N=$(basename $1); cp "$1" $P/$N
timeout 280 $G --headless --path $P --import 2>&1 | grep -iE "error|warn" | grep -vE "ObjectDB Snapshots|attempting to print|p_image.is_null" | head -20
timeout 200 $G --headless --path $P -s after_import.gd -- $N "$(realpath ${1%.glb}_ref.json)" 2>&1 | grep -v '^$'
