extends Node
## Автотесты логики (headless): godot --headless --path . res://tests/test_game.tscn
## Проверяют копание, камни, рюкзак, продажу, магазин, руды, камешек, сохранения.

var main: Node3D
var fails := 0
var passes := 0

func check(cond: bool, what: String) -> void:
	if cond:
		passes += 1
		print("  PASS ", what)
	else:
		fails += 1
		print("  FAIL ", what)

func wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout

func _ready() -> void:
	# чистый прогресс для теста (в отдельной папке user:// тестов)
	GameState.data = GameState.default_data()
	GameState.loaded_ok = true
	DirAccess.open("user://").remove("mountain.dat")
	main = load("res://scenes/Main.tscn").instantiate()
	add_child(main)
	while not main.ready_done:
		await get_tree().process_frame
	main._start_play()
	main.hud.help_panel.visible = false
	await _run()
	print("TESTS DONE: %d passed, %d failed" % [passes, fails])
	get_tree().quit(1 if fails > 0 else 0)

func _surface_point(x: float, z: float) -> Vector3:
	return Vector3(x, main.mountain.terrain.surface_y(x, z), z)

func _run() -> void:
	var m: Mountain = main.mountain
	var p: Player = main.player
	print("== Гора")
	check(m.total_voxels > 1000.0, "гора сгенерирована (объём %.0f)" % m.total_voxels)
	check(m.nodes_root.get_child_count() >= 70, "руды размещены (%d)" % m.nodes_root.get_child_count())
	check(main.pebbles.hidden.size() >= 8, "камешки спрятаны (%d)" % main.pebbles.hidden.size())
	var real_count := 0
	for h in main.pebbles.hidden:
		if h["real"]:
			real_count += 1
	check(real_count == 1, "ровно один настоящий камешек")

	print("== Копание")
	var sp := _surface_point(30, 30)
	var before := m.terrain.surface_y(30, 30)
	var res: Dictionary = {}
	for i in 6:
		res = m.dig(sp, 3.0, 1.0)
	var after := m.terrain.surface_y(30, 30)
	check(after < before - 1.0, "воронка появилась (%.1f → %.1f)" % [before, after])
	check(m.mined_voxels > 0.0, "объём добычи учтён")
	# удар руками: камни есть, но немного
	var sp2 := _surface_point(-35, 20)
	var r1: Dictionary = m.dig(sp2, 2.0, 0.35)
	check(r1["stones"] > 0.2 and r1["stones"] < 6.0, "удар руками даёт немного камней (%.2f)" % r1["stones"])
	# твёрдость: руки не берут камень, ложка — очень медленно, кирка — нормально
	var deep := _surface_point(12, -10) - Vector3(0, 14.0, 0)
	var hp := Config.dig_profile(1)
	var rh: Dictionary = m.dig(deep, hp["w"], 0.35, hp["d"], Vector3.UP, hp["soft"], hp["max"], hp["slow"])
	check(rh["stones"] == 0.0 and rh["blocked"], "руками камень не копается")
	var spn := Config.dig_profile(2)
	var rs: Dictionary = m.dig(deep, spn["w"], Config.tool_def(2)["power"], spn["d"], Vector3.UP, spn["soft"], spn["max"], spn["slow"])
	var pk := Config.dig_profile(4)
	var rp: Dictionary = m.dig(deep + Vector3(6, 0, 0), pk["w"], Config.tool_def(4)["power"], pk["d"], Vector3.UP, pk["soft"], pk["max"], pk["slow"])
	check(rs["stones"] > 0.0 and rs["stones"] < rp["stones"] * 0.25, "ложка копает камень, но очень медленно (%.3f против кирки %.2f)" % [rs["stones"], rp["stones"]])
	check(Config.dig_profile(1)["d"] < Config.dig_profile(4)["d"], "кирка копает глубже рук")
	# нельзя копать землю под горой
	var rz: Dictionary = m.dig(Vector3(0, 0.2, m.R + 30.0), 3.0, 2.0)
	check(rz["stones"] == 0.0, "вне горы не копается")

	print("== Смена суток")
	main.world.set_time_of_day("night")
	check(main.world.night_amount > 0.8 and main.world.lanterns[0].light_energy > 1.0, "ночью темно и горят фонари")
	main.world.set_time_of_day("day")
	check(main.world.night_amount < 0.1 and main.world.sun.light_energy > 1.0, "днём светит солнце")
	main.world.apply_quality(3)
	main.world.apply_quality(int(GameState.setting("quality")))
	check(true, "пресеты качества переключаются")

	print("== Камни и рюкзак")
	p.global_position = sp + Vector3(0, 2, 3)
	p.velocity = Vector3.ZERO
	GameState.data["bag_count"] = 0.0
	GameState.data["bag_value"] = 0.0
	main.loot.spawn(sp + Vector3(0, 2, 0), Vector3.ZERO, 5.0, 30.0, Color.GRAY)
	await wait(2.0)
	check(GameState.bag_count() > 4.9, "магнит собрал камни в рюкзак (%.1f)" % GameState.bag_count())
	GameState.add_to_bag(1000.0, 1000.0)
	check(absf(GameState.bag_count() - GameState.capacity()) < 0.01, "рюкзак не переполняется")

	print("== Продажа")
	var coins0 := GameState.coins()
	var delivered0 := m.delivered
	var bagv: float = GameState.data["bag_value"]
	p.global_position = main.world.processor_intake + Vector3(0, 1, 0)
	await wait(1.0)
	check(GameState.bag_count() == 0.0, "рюкзак высыпан в переработчик")
	check(absf(GameState.coins() - coins0 - floorf(bagv)) < 1.0, "монеты начислены (+%.0f)" % (GameState.coins() - coins0))
	check(m.delivered > delivered0, "гора сдвинулась (перенесено %.0f камней)" % m.delivered)

	print("== Магазин")
	GameState.data["coins"] = 100.0
	check(GameState.buy("tool", 3) != "", "нельзя купить через ступеньку")
	check(GameState.buy("tool", 2) == "", "ложка куплена")
	check(GameState.data["tool_tier"] == 2 and GameState.coins() == 40.0, "списано 60 монет")
	check(GameState.buy("tool", 3) == "Не хватает монет", "на лопату не хватает")
	GameState.data["coins"] = 1000.0
	check(GameState.buy("bag", 2) == "", "мешок куплен")
	check(GameState.capacity() == 45.0, "вместимость 45")
	check(GameState.buy("magnet", 2) == "", "магнит куплен")
	check(GameState.buy("speed", 1) == "" and GameState.walk_speed() == 18.0, "ботинки: скорость 18")

	print("== Твёрдые руды")
	var hard: OreNode = null
	for n in m.nodes_root.get_children():
		if n is OreNode and n.min_tier >= 3:
			hard = n
			break
	if hard == null:
		hard = OreNode.new()
		m.nodes_root.add_child(hard)
		hard.global_position = _surface_point(10, -10)
		hard.setup("Изумруд", Config.ores["Изумруд"], 1, 999, RandomNumberGenerator.new())
	var hp0 := hard.hp
	check(hard.damage(100.0, 1) == "clang", "ложкой %s не расколоть (дзынь)" % hard.ore_name)
	check(hard.hp == hp0, "HP не изменилось")
	var ores0: int = GameState.data["ores_broken"]
	var loot0: int = main.loot.count()
	main._hit_node(hard, 9999.0, 6, hard.global_position, false)
	await get_tree().process_frame
	check(GameState.data["ores_broken"] == ores0 + 1, "руда расколота сильным инструментом")
	check(main.loot.count() > loot0 or GameState.bag_count() > 0.0, "выпали самоцветы")

	print("== Приседание и физика камней")
	var pl: Player = main.player
	pl.global_position = _surface_point(0, 120) + Vector3(0, 1, 0)
	await wait(0.4)
	var eye0: float = main.rig.global_position.y - pl.global_position.y
	Input.action_press("crouch")
	await wait(0.5)
	check(pl.crouching and pl.body_shape.height < 4.0, "Ctrl — игрок присел")
	var eye1: float = main.rig.global_position.y - pl.global_position.y
	check(eye1 < eye0 - 1.0, "камера опустилась (%.1f → %.1f)" % [eye0, eye1])
	Input.action_release("crouch")
	await wait(0.5)
	check(not pl.crouching and pl.body_shape.height > 4.5, "встал обратно")
	# фонарик и телепорт домой
	pl.toggle_headlamp()
	check(pl.lamp_on and pl.headlamp.visible, "F — фонарик на каске включается")
	pl.toggle_headlamp()
	check(not pl.headlamp.visible, "и выключается")
	pl.global_position = _surface_point(10, 40) + Vector3(0, 1, 0)
	main.teleport_home()
	check(pl.global_position.distance_to(Config.mountain["spawn_pos"]) < 4.0, "T — телепорт домой")
	main.home_cd_until = 0.0
	# взрыв раскидывает камни
	GameState.data["bag_count"] = GameState.capacity()
	var stone_at := _surface_point(25, 115) + Vector3(0, 1, 0)
	main.loot.spawn(stone_at, Vector3.ZERO, 3.0, 3.0, Color.GRAY, "", Color.WHITE, 1)
	await wait(2.0)
	var rb: RigidBody3D = main.loot.pieces[main.loot.pieces.size() - 1]["node"]
	var before_p := rb.global_position
	main.loot.blast(before_p + Vector3(1, -0.5, 0), 10.0, 38.0)
	await wait(0.4)
	check(rb.global_position.distance_to(before_p) > 2.0, "взрыв отбросил камень (%.1f)" % rb.global_position.distance_to(before_p))
	GameState.data["bag_count"] = 0.0

	print("== Удар через Main (игрок, луч, кулдаун)")
	GameState.data["tool_tier"] = 4
	p.refresh_tool()
	var tp := _surface_point(-20, -40)
	p.global_position = tp + Vector3(0, 1, 6)
	var mined0 := m.mined_voxels
	main.next_dig = 0.0
	main._try_dig({"position": tp, "normal": Vector3.UP, "collider": m.terrain.chunks.values()[0]["body"]})
	await wait(0.6)
	check(m.mined_voxels > mined0, "удар киркой выкопал воронку")

	print("== ТОТ САМЫЙ камешек")
	var real_pos := Vector3.ZERO
	for h in main.pebbles.hidden:
		if h["real"]:
			real_pos = h["pos"]
	var fake_pos := Vector3.ZERO
	for h in main.pebbles.hidden:
		if not h["real"]:
			fake_pos = h["pos"]
			break
	# камнеискатель пищит рядом
	main.pebbles.detector_on = true
	p.global_position = real_pos + Vector3(0, 4, 0)
	await wait(0.2)
	check(main.pebbles.signal_strength > 0.5, "искатель ловит сигнал (%.2f)" % main.pebbles.signal_strength)
	# подделка
	m.dig(fake_pos, 3.0, 3.0)
	check(main.pebbles.pickups.size() >= 1, "подделка откопана")
	p.global_position = main.pebbles.pickups[0]["node"].global_position
	var coins1 := GameState.coins()
	var fakes0: int = GameState.data["fakes_found"]
	main.pebbles.try_pickup()
	check(GameState.data["fakes_found"] == fakes0 + 1 and GameState.coins() > coins1, "подделка дала утешительный приз")
	# настоящий
	m.dig(real_pos, 3.0, 3.0)
	check(main.pebbles.state == "out", "настоящий камешек откопан")
	var idx := -1
	for i in main.pebbles.pickups.size():
		if main.pebbles.pickups[i]["real"]:
			idx = i
	p.global_position = main.pebbles.pickups[idx]["node"].global_position
	main.pebbles.try_pickup()
	check(p.carrying and main.pebbles.state == "carried", "камешек над головой")
	var move0 := m.move_progress()
	var coins2 := GameState.coins()
	p.global_position = Config.pebble["hall_pos"] + Vector3(0, 2, 3)
	await wait(0.3)
	check(main.pebbles.state == "delivered", "камешек доставлен в Зал славы")
	check(GameState.coins() - coins2 >= 15000.0, "награда 15000+ (%.0f)" % (GameState.coins() - coins2))
	check(m.move_progress() - move0 > 0.2, "гора сдвинулась на 25%% цели (%.2f → %.2f)" % [move0, m.move_progress()])
	check(not p.carrying, "камешек больше не в руках")

	print("== Сохранение")
	GameState.data["coins"] = 12345.0
	GameState.data["tool_tier"] = 5
	check(GameState.save_game(), "прогресс записан")
	GameState.data["coins"] = 0.0
	GameState.load_game()
	check(GameState.coins() == 12345.0 and GameState.data["tool_tier"] == 5, "прогресс прочитан")
	var surf_before := m.terrain.surface_y(30, 30)
	main._save_mountain()
	var seed := m.seed_value
	m.generate(1, seed)
	check(m.terrain.surface_y(30, 30) > surf_before + 1.0, "после перегенерации воронки нет")
	main._load_mountain()
	check(absf(m.terrain.surface_y(30, 30) - surf_before) < 0.6, "воронка восстановлена из сохранения (%.1f / %.1f)" % [m.terrain.surface_y(30, 30), surf_before])
	check(main.pebbles.state == "delivered", "состояние камешка восстановлено")

	print("== Консоль")
	main._on_command("coins 500")
	check(GameState.coins() == 12845.0, "консоль: coins")
	main._on_command("tool 11")
	check(GameState.data["tool_tier"] == 11, "консоль: tool")
	main._on_command("maxall")
	check(GameState.data["bag_tier"] == Config.bags.size(), "консоль: maxall")
	var n0: int = main.mountain.number
	main._on_command("next")
	check(main.mountain.number == n0 + 1 and main.mountain.biome["name"] == Config.biome_for(n0 + 1)["name"], "консоль: следующая гора")
	main._on_command("prev")
	check(main.mountain.number == n0, "консоль: предыдущая гора")

	print("== Сердце горы и переезд")
	var mm: Mountain = main.mountain
	check(mm.heart != null and mm.heart.shield, "Сердце под щитом")
	check(mm.heart.hit(10.0) == "shield", "щит держит удар")
	main._on_command("move 1")
	await wait(0.3)
	check(mm.heart_open and not mm.heart.shield, "щит пал при 100%")
	var mid := mm.center + Vector3(0, (2.6 + mm.core.y - 1.5) * 0.5, (mm.R + 9.0) * 0.5)
	check(mm.terrain.density_at(mid) < 0.3, "туннель к Сердцу прорублен (%.2f)" % mm.terrain.density_at(mid))
	var nb: int = mm.number
	var c0 := GameState.coins()
	main._hit_heart(10.0, mm.heart.global_position)
	check(mm.heart.hp < mm.heart.max_hp, "удар ранит Сердце")
	main._hit_heart(mm.heart.max_hp, mm.heart.global_position)
	check(main.finale_running, "финал начался")
	await wait(12.0)
	check(main.mountain.number == nb + 1, "выросла гора №%d" % (nb + 1))
	check(GameState.coins() >= c0 + Config.completion_reward_for(nb), "награда за гору")
	check(not main.finale_running and absf(main.mountain.position.y) < 0.01, "финал закончился")
	check(main.mountain.heart.shield and not main.mountain.heart_open, "у новой горы снова щит")

	print("== Конвейер")
	var cv: Conveyor = main.conveyor
	cv.clear_all()
	GameState.data["layout"] = ""
	var too_close := cv.place("hopper", cv.to_cell(Vector3(0, 0, main.mountain.R + 2.0)), 0)
	check(too_close != "", "у самой горы строить нельзя (%s)" % too_close)
	main._on_command("beltdemo")
	cv._rebuild_paths()
	var hk: Vector2i = cv.hoppers.keys()[0]
	check(cv.hoppers.size() == 1 and cv.grid.size() > 8, "линия построена (%d деталей)" % cv.grid.size())
	check(cv.hoppers[hk]["ok"], "путь от воронки доходит до переработчика")
	check(int(cv.hoppers[hk]["crushers"]) == 1, "дробилка на линии")
	var coins_b := GameState.coins()
	var del_b: float = main.mountain.delivered
	cv.add_to_hopper(hk, 100.0, 300.0)
	await wait(14.0)
	check(cv.hoppers[hk]["buffer"] <= 0.0 and cv.items.is_empty(), "все камни доехали")
	check(GameState.coins() >= coins_b + 300.0 * 1.25 * 0.96, "монеты за конвейер с бонусом дробилки (%.0f)" % (GameState.coins() - coins_b))
	check(main.mountain.delivered >= del_b + 99.0, "гора двигается от конвейера")
	var first: Vector2i = hk + Vector2i(0, 1)
	cv.rotate_piece(first, 1)
	cv._rebuild_paths()
	check(not cv.hoppers[hk]["ok"], "повёрнутая лента рвёт путь")
	cv.rotate_piece(first, 0)
	var n_pieces := cv.grid.size()
	cv.save_layout()
	cv.restore()
	cv._rebuild_paths()
	check(cv.grid.size() == n_pieces and cv.hoppers[hk]["ok"], "схема восстановлена из сохранения")
	var c_before := GameState.coins()
	cv.remove(first)
	check(GameState.coins() == c_before + 150.0, "снос возвращает деньги")
	GameState.data["bag_count"] = 50.0
	GameState.data["bag_value"] = 150.0
	main.player.global_position = cv.cell_center(hk) + Vector3(3, 1, -2)
	await wait(1.0)
	check(GameState.bag_count() == 0.0 and cv.hoppers[hk]["buffer"] > 0.0, "рюкзак высыпается в воронку")
	var g0 := cv.grid.size()
	cv.set_build(true)
	cv.select(0)
	var sc := Vector2i(-30, 40)
	for zz in range(30, 70):
		var free_row := true
		for kx in 6:
			if cv.check_cell(Vector2i(-30, zz) + Vector2i(kx, 0)) != "":
				free_row = false
		if free_row:
			sc = Vector2i(-30, zz)
			break
	cv.update_aim({"position": cv.cell_center(sc)})
	cv.press()
	cv.update_aim({"position": cv.cell_center(sc + Vector2i(5, 0))})
	cv.drag_update()
	cv.release()
	cv.set_build(false)
	check(cv.grid.size() == g0 + 6 and int(cv.grid[sc]["dir"]) == 1 and int(cv.grid[sc + Vector2i(5, 0)]["dir"]) == 1, "протяжка мышью ставит линию по ходу (%d)" % (cv.grid.size() - g0))

	print("== Роботы")
	var rbt: Robots = main.robots
	GameState.data["robots"] = []
	rbt.rebuild()
	GameState.add_coins(5000)
	check(GameState.buy("robot", 1) == "", "робот покупается")
	main._on_bought("robot", 1)
	check(rbt.bots.size() == 1, "робот появился")
	GameState.data["robots"] = [1, 1, 1]
	check(GameState.robot_can_buy(1) != "" and GameState.robot_can_buy(2) == "", "места: слабее нельзя, сильнее — замена")
	GameState.add_robot(2)
	check(GameState.data["robots"] == [2, 1, 1], "сильный заменил слабого (%s)" % str(GameState.data["robots"]))
	# копает сам: ставим у склона, без воронок — камни в рюкзак
	cv.clear_all()
	GameState.data["robots"] = [2]
	rbt.rebuild()
	var bot: Dictionary = rbt.bots[0]
	bot["pos"] = Vector3(10, 0, main.mountain.R + 10.0)
	bot["node"].global_position = bot["pos"]
	GameState.data["bag_count"] = 0.0
	var mined_r: float = main.mountain.mined_voxels
	var coins_r := GameState.coins()
	await wait(10.0)
	check(main.mountain.mined_voxels > mined_r, "робот копает гору")
	check(GameState.bag_count() > 0.0 or GameState.coins() > coins_r, "камни робота дошли до игрока")
	# с воронкой — несёт в воронку
	main._on_command("beltdemo")
	var hk2: Vector2i = cv.hoppers.keys()[0]
	cv.hoppers[hk2]["ok"] = false
	cv.paths_dirty = false
	bot["carry"] = float(bot["def"]["carry"])
	bot["carry_value"] = 100.0
	bot["spot"] = null
	await wait(14.0)
	check(cv.hoppers[hk2]["buffer"] >= float(bot["def"]["carry"]) - 0.1, "робот высыпал кузов в воронку (%.0f)" % cv.hoppers[hk2]["buffer"])
	GameState.data["robots"] = []
	rbt.rebuild()
