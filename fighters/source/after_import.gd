extends SceneTree
# the file as the editor imports it: names, loop flags, lengths, poses at sample moments, how well loops close
func find(n, c):
	if n.is_class(c): return n
	for x in n.get_children():
		var r = find(x, c)
		if r: return r
	return null
func all_of(n, c, out):
	if n.is_class(c): out.append(n)
	for x in n.get_children(): all_of(x, c, out)
	return out
func _init():
	var a = OS.get_cmdline_user_args(); var ps = load("res://" + a[0]); var root = ps.instantiate(); get_root().add_child(root); await process_frame
	var sk = find(root, "Skeleton3D"); var ap = find(root, "AnimationPlayer"); var ref = JSON.parse_string(FileAccess.get_file_as_string(a[1])); ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var ms = all_of(root, "MeshInstance3D", []); var tri = 0
	for m in ms:
		for s in m.mesh.get_surface_count(): tri += m.mesh.surface_get_array_index_len(s) / 3
		var mat = m.mesh.surface_get_material(0); print("  mesh ", m.name, "  albedo ", mat.albedo_texture.get_size() if mat.albedo_texture else null, " ", mat.albedo_texture.get_class() if mat.albedo_texture else "", " normal ", mat.normal_enabled, " emission ", mat.emission_enabled, " x", mat.emission_energy_multiplier, "  aabb ", m.get_aabb().size)
	print("skeleton ", sk.name, "  bones ", sk.get_bone_count(), "  first bone ", sk.get_bone_name(0), "  triangles ", tri)
	var prof = SkeletonProfileHumanoid.new(); var have = 0; var miss = []
	for i in prof.bone_size:
		if sk.find_bone(prof.get_bone_name(i)) >= 0: have += 1
		elif prof.is_required(i): miss.append(prof.get_bone_name(i))
	print("humanoid profile: ", have, " of ", prof.bone_size, " bones found by name, required bones missing: ", miss)
	var bad = 0; var worst = 0.0; var gap_ = 0.0
	for n in ref["clips"]:
		var c = ref["clips"][n]; var nn = n.trim_suffix("-loop")
		if not ap.has_animation(nn): print("MISSING ", nn); bad += 1; continue
		var an = ap.get_animation(nn); var mx = 0.0; var who = ""; var want = (c["frames"] if c["loop"] else c["frames"] - 1) / float(ref["fps"])
		if (an.loop_mode == Animation.LOOP_LINEAR) != c["loop"]: print("LOOP FLAG ", nn); bad += 1
		if abs(an.length - want) > 0.002: print("LENGTH ", nn, " ", an.length, " ", want); bad += 1
		for i in range(c["sample"].size()):
			ap.stop(); ap.play(nn); ap.seek(c["sample"][i] / float(ref["fps"]), true)
			for b in range(ref["bones"].size()):
				var bi = sk.find_bone(ref["bones"][b]); var q = c["pos"][i][b]; var d = sk.get_bone_global_pose(bi).origin.distance_to(Vector3(q[0], q[1], q[2]))
				if d > mx: mx = d; who = ref["bones"][b] + " f" + str(c["sample"][i])
		var gap = 0.0
		if c["loop"]:
			ap.stop(); ap.play(nn); ap.seek(0.0, true); var p0 = []
			for b in sk.get_bone_count(): p0.append(sk.get_bone_global_pose(b).origin)
			ap.seek(an.length - 0.00001, true)
			for b in sk.get_bone_count(): gap = max(gap, p0[b].distance_to(sk.get_bone_global_pose(b).origin))
		worst = max(worst, mx); gap_ = max(gap_, gap); print("  %-18s %.3f s %s tracks %d  largest error %.5f m  %s%s" % [nn, an.length, "loop" if c["loop"] else "    ", an.get_track_count(), mx, who, ("  loop closes within %.5f" % gap) if c["loop"] else ""])
	print("WORST ", worst, "  loops close within ", gap_, "  problems ", bad); quit(0 if bad == 0 else 1)
