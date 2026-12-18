extends Node
## Симуляция баланса: сколько минут соло на первую гору (игрок покупает лучшее доступное).
func _ready():
	var m := Mountain.new()
	add_child(m)
	m.generate(1, 777)
	var goal := m.move_goal_stones()
	var t := 0.0
	var coins := 0.0
	var tier := 1
	var bag := 1
	var bag_n := 0.0
	var bag_v := 0.0
	var combo := 0
	var log_t := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var hits := 0
	while m.delivered < goal and t < 3600.0:
		var tool := Config.tool_def(tier)
		var cap: float = Config.bag_def(bag)["capacity"]
		# точка удара: склон со стороны переработчика
		var x := 0.0
		var z := 0.0
		var y := -1.0
		for c in 4:
			var a := rng.randf_range(0.0, TAU)
			var rr := m.R * rng.randf_range(0.15, 0.95)
			var cy := m.terrain.surface_y(cos(a) * rr, sin(a) * rr)
			if cy > y:
				x = cos(a) * rr
				z = sin(a) * rr
				y = cy
		if y < 1.0:
			continue
		combo = mini(combo + 1, 40)
		var mult := 1.0 + combo * 0.025
		var r := m.dig(Vector3(x, y, z), tool["dig_radius"], tool["power"] * mult)
		hits += 1
		if t - log_t > 120.0:
			log_t = t
			print("  t=%.1f мин: перенесено %.0f%%, камней за удар %.2f" % [t / 60.0, m.delivered / goal * 100.0, r["stones"]])
		t += tool["cooldown"]
		var st: float = r["stones"] * 0.92
		var take := minf(st, cap - bag_n)
		if st > 0:
			bag_n += take
			bag_v += r["value"] * take / st
		if bag_n >= cap - 0.01:
			# идём сдавать
			t += 2.0 * (135.0 - m.R + 15.0) / (16.0 + 2.0 * 0) + 1.0
			coins += bag_v
			m.delivered += bag_n
			bag_n = 0.0
			bag_v = 0.0
			combo = 0
			var bought := true
			while bought:
				bought = false
				if tier < Config.tools.size() and coins >= Config.tools[tier]["price"] and Config.tools[tier]["price"] <= 300000:
					coins -= Config.tools[tier]["price"]; tier += 1; bought = true
					print("  %5.1f мин: инструмент %s" % [t / 60.0, Config.tool_def(tier)["name"]])
				elif bag < Config.bags.size() and coins >= Config.bags[bag]["price"]:
					coins -= Config.bags[bag]["price"]; bag += 1; bought = true
					print("  %5.1f мин: рюкзак %s" % [t / 60.0, Config.bag_def(bag)["name"]])
	print("ИТОГ: цель %.0f камней, время %.1f мин, ударов %d, монет %.0f, инструмент %d, рюкзак %d" % [goal, t / 60.0, hits, coins, tier, bag])
	get_tree().quit()
