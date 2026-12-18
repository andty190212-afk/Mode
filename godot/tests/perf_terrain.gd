extends Node
func _ready():
	var m = load("res://scripts/world/Mountain.gd").new()
	add_child(m)
	var t0 = Time.get_ticks_msec()
	m.generate(1, 4242)
	var t1 = Time.get_ticks_msec()
	print("gen ms: ", t1 - t0, " grid ", m.terrain.nx, "x", m.terrain.ny, "x", m.terrain.nz, " chunks ", m.terrain.chunks.size(), " volume ", m.total_voxels)
	var tris = 0
	for c in m.terrain.chunks.values():
		if c.mesh.mesh: tris += c.mesh.mesh.surface_get_array_len(0) / 3
	print("tris ", tris, " nodes ", m.nodes_root.get_child_count())
	var top = m.terrain.surface_y(10, 10)
	print("surface at 10,10: ", top, " height fn ", m.height_at(10,10))
	t0 = Time.get_ticks_msec()
	var r = m.dig(Vector3(10, top, 10), 3.0, 1.0)
	print("dig ms ", Time.get_ticks_msec() - t0, " ", r)
	t0 = Time.get_ticks_msec()
	r = m.dig(Vector3(10, top, 10), 21.0, 2.0)
	print("big dig ms ", Time.get_ticks_msec() - t0, " ", r)
	get_tree().quit()
