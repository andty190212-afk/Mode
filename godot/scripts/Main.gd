extends Node3D
## Точка входа: собирает мир, гору, игрока, интерфейс; копание, продажа, сохранения, консоль.

const MOUNTAIN_SAVE := "user://mountain.dat"

var world: World
var mountain: Mountain
var player: Player
var rig: CameraRig
var fx: Fx
var loot: Loot
var pebbles: Pebbles
var scanner: Scanner
var hud: Hud
var shop: Shop
var pause_menu: PauseMenu
var console: DevConsole
var finale_running := false
var conveyor: Conveyor
var robots: Robots
var belt_acc := 0.0
var belt_acc_t := 0.0
var heart_pulse_t := 9.0
var main_menu: MainMenu
var icons: IconFactory
var viewmodel: Viewmodel
var menu_cam: Camera3D
var in_menu := true
var menu_t := 0.0
var target_ring: MeshInstance3D
var target_mat: StandardMaterial3D

var ready_done := false
var lmb_held := false
var next_dig := 0.0
var combo := 0
var combo_t := 0.0
var clang_t := 0.0
var sell_t := 0.0
var save_t := 0.0
var shield_notified := false
var far_notified := 0.0
var laser: MeshInstance3D
var laser_t := 0.0

func _ready() -> void:
	get_tree().auto_accept_quit = false
	_setup_input()
	hud = Hud.new()
	hud.name = "Hud"
	add_child(hud)
	# генерация после первого кадра, чтобы показать экран загрузки
	await get_tree().process_frame
	await get_tree().process_frame
	_build()

func _setup_input() -> void:
	var map := {
		"move_forward": [KEY_W, KEY_UP], "move_back": [KEY_S, KEY_DOWN],
		"move_left": [KEY_A], "move_right": [KEY_D],
		"cam_left": [KEY_LEFT], "cam_right": [KEY_RIGHT],
		"jump": [KEY_SPACE], "pickup": [KEY_F], "shop": [KEY_B], "detector": [KEY_Q], "scan": [KEY_E],
		"help": [KEY_H], "menu": [KEY_ESCAPE], "console": [KEY_F1, KEY_QUOTELEFT], "fullscreen": [KEY_F11],
		"view": [KEY_V], "crouch": [KEY_CTRL], "home": [KEY_T],
		"build": [KEY_C], "rotate": [KEY_R], "demolish": [KEY_X],
		"slot1": [KEY_1], "slot2": [KEY_2], "slot3": [KEY_3], "slot4": [KEY_4],
	}
	for action in map.keys():
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		for k in map[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = k   # физические клавиши: работает и на русской раскладке
			InputMap.action_add_event(action, ev)

func _build() -> void:
	var t0 := Time.get_ticks_msec()
	fx = Fx.new()
	add_child(fx)
	world = World.new()
	add_child(world)
	mountain = Mountain.new()
	add_child(mountain)
	pebbles = Pebbles.new()
	add_child(pebbles)
	mountain.pebbles = pebbles
	pebbles.mountain = mountain
	pebbles.world = world
	pebbles.fx = fx
	world.build(Config.biome_for(1))
	var loaded := _load_mountain()
	if not loaded:
		mountain.generate(1, randi() % 100000 + 1)
		pebbles.setup()
	world.apply_biome(mountain.biome)
	world.set_mountain(mountain)
	world.apply_quality(int(GameState.setting("quality")))
	mountain.dug.connect(func(c: Vector3, r: float, _s: float, _m: int): world.grass.clear_radius(c, r))
	loot = Loot.new()
	add_child(loot)
	loot.mountain = mountain
	pebbles.loot = loot
	player = Player.new()
	add_child(player)
	player.global_position = Config.mountain["spawn_pos"] + Vector3(0, 1, 0)
	player.target_yaw = 0.35
	player.face_yaw = player.target_yaw
	loot.player = player
	pebbles.player = player
	rig = CameraRig.new()
	add_child(rig)
	rig.target = player
	rig.yaw = 0.35
	rig.pitch = 0.05
	rig.global_position = player.global_position + Vector3(0, 4, 0)
	player.camera_rig = rig
	fx.camera_rig = rig
	viewmodel = Viewmodel.new()
	rig.cam.add_child(viewmodel)
	player.viewmodel = viewmodel
	viewmodel.set_detector(false)
	player.on_view_changed(rig.first_person)
	pebbles.camera_rig = rig
	scanner = Scanner.new()
	add_child(scanner)
	scanner.mountain = mountain
	scanner.player = player
	scanner.fx = fx
	conveyor = Conveyor.new()
	conveyor.name = "Conveyor"
	conveyor.world = world
	conveyor.mountain = mountain
	conveyor.player = player
	conveyor.loot = loot
	conveyor.fx = fx
	add_child(conveyor)
	conveyor.restore()
	conveyor.delivered.connect(_on_belt_delivered)
	robots = Robots.new()
	robots.name = "Robots"
	robots.mountain = mountain
	robots.conveyor = conveyor
	robots.player = player
	robots.loot = loot
	robots.fx = fx
	robots.main = self
	add_child(robots)
	robots.rebuild()
	_build_target_ring()
	icons = IconFactory.new()
	icons.name = "IconFactory"
	add_child(icons)
	icons.request_all()
	shop = Shop.new()
	shop.icon_factory = icons
	add_child(shop)
	shop.bought.connect(_on_bought)
	pause_menu = PauseMenu.new()
	add_child(pause_menu)
	pause_menu.quit_requested.connect(_save_and_quit)
	pause_menu.quality_changed.connect(func(q): world.apply_quality(q))
	pause_menu.view_changed.connect(func(fp: bool): rig.set_first_person(fp))
	pause_menu.help_requested.connect(func(): hud.toggle_help())
	pause_menu.apply_fullscreen()
	console = DevConsole.new()
	add_child(console)
	console.command.connect(_on_command)
	hud.button.connect(_on_hud_button)
	loot.collected.connect(_on_collected)
	loot.bag_full.connect(_on_bag_full)
	GameState.bag_changed.connect(func(c, cap): player.update_bag_fill(c / maxf(cap, 1.0)))
	player.update_bag_fill(GameState.bag_count() / maxf(GameState.capacity(), 1.0))
	_update_hall_board()
	Sfx.start_ambience()
	# главное меню: камера облетает гору
	menu_cam = Camera3D.new()
	menu_cam.fov = 62.0
	menu_cam.far = 1800.0
	add_child(menu_cam)
	_update_menu_cam(0.0)
	menu_cam.make_current()
	main_menu = MainMenu.new()
	add_child(main_menu)
	main_menu.play.connect(_start_play)
	main_menu.settings.connect(func(): pause_menu.open_settings())
	main_menu.quit.connect(_save_and_quit)
	hud.set_game_visible(false)
	ready_done = true
	hud.hide_loading()
	print("Мир готов за %d мс" % (Time.get_ticks_msec() - t0))
	_auto_run()

func _update_menu_cam(delta: float) -> void:
	menu_t += delta
	var a := 0.9 + menu_t * 0.035
	var r := mountain.R * 2.3 + 40.0
	var h := mountain.H * 0.55 + 14.0
	menu_cam.global_position = mountain.center + Vector3(sin(a) * r, h, cos(a) * r)
	menu_cam.look_at(mountain.center + Vector3(0, mountain.H * 0.38, 0) + Vector3(cos(a), 0, -sin(a)) * mountain.R * 0.55, Vector3.UP)

func _start_play() -> void:
	if not in_menu or pause_menu.is_open():
		return
	in_menu = false
	main_menu.fade_out()
	rig.cam.make_current()
	hud.set_game_visible(true)
	Sfx.play("whoosh", null, -8.0, 0.8)
	if GameState.data["play_time"] < 5.0:
		hud.help_panel.visible = true

## Автозапуск для проверки: godot -- --shot=путь.png --scenario=dig
func _auto_run() -> void:
	var cam_pos := Vector3.INF
	var cam_yaw := NAN
	var cam_pitch := NAN
	var shot := ""
	var scenario := ""
	var tool_set := false
	var time_arg := ""
	var cmds: PackedStringArray = []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot="):
			shot = a.substr(7)
		elif a.begins_with("--scenario="):
			scenario = a.substr(11)
		elif a.begins_with("--tool="):
			GameState.data["tool_tier"] = int(a.substr(7))
			tool_set = true
		elif a.begins_with("--pos="):
			var v := a.substr(6).split(",")
			cam_pos = Vector3(float(v[0]), 0, float(v[1]))
		elif a.begins_with("--yaw="):
			cam_yaw = float(a.substr(6))
		elif a.begins_with("--pitch="):
			cam_pitch = float(a.substr(8))
		elif a.begins_with("--time="):
			time_arg = a.substr(7)
		elif a.begins_with("--cmd="):
			cmds = a.substr(6).split(";", false)
	if shot == "" and scenario == "":
		return
	hud.help_panel.visible = false
	await get_tree().create_timer(1.0).timeout
	if scenario != "menu":
		_start_play()
		hud.help_panel.visible = scenario == "help"
	for c in cmds:
		_on_command(c)
		await get_tree().create_timer(0.3).timeout
	if scenario == "console":
		console.toggle()
	match scenario:
		"dig", "pebble":
			player.global_position = Vector3(16, 0, mountain.R - 2.0)
			player.global_position.y = maxf(mountain.terrain.surface_y(16, mountain.R - 2.0), 0.0) + 1.0
			rig.yaw = 0.2
			rig.pitch = -0.22
			if GameState.data["tool_tier"] <= 1 and not tool_set:
				GameState.data["tool_tier"] = 4 if scenario == "dig" else 6
			player.refresh_tool()
			await get_tree().create_timer(0.8).timeout
			for i in 14:
				var hit := _ray_from_screen(get_viewport().get_visible_rect().size * 0.5)
				if not hit.is_empty():
					next_dig = 0.0
					_try_dig(hit)
				await get_tree().create_timer(0.3).timeout
			if scenario == "pebble":
				pebbles.toggle_detector()
		"shop":
			shop.toggle()
		"top":
			player.global_position = Vector3(0, mountain.terrain.surface_y(0, 0) + 1.0, 0)
			rig.pitch = -0.25
		"vm":
			player.refresh_tool()
			rig.pitch = 0.35
			await get_tree().create_timer(0.5).timeout
		"swing":
			player.refresh_tool()
			rig.pitch = 0.35
			await get_tree().create_timer(0.5).timeout
			player.swing(GameState.tool()["style"], player.global_position + rig.forward() * 10.0, 3.0)
			await get_tree().create_timer(0.62 * 2.85).timeout
			var img2 := get_viewport().get_texture().get_image()
			img2.save_png(shot)
			print("SHOT ", shot)
			get_tree().quit()
			return
		"heart", "heartgate":
			_on_command("move 1")
			await get_tree().process_frame
			await get_tree().process_frame
			mountain.terrain.rebuild_dirty()
			var z := mountain.R * 0.42 if scenario == "heart" else mountain.R + 34.0
			var tt := clampf((mountain.R + 4.0 - z) / (mountain.R - 1.0), 0.0, 1.0)
			var y := lerpf(2.6, mountain.core.y - 1.5, tt) - 4.0 if scenario == "heart" else 0.0
			player.global_position = Vector3(0, maxf(y, 0.0) + 1.0, z)
			rig.yaw = 0.0
			rig.pitch = -0.08 if scenario == "heart" else 0.05
		"belt", "beltbuild":
			_on_command("beltdemo")
			GameState.data["bag_count"] = 400.0
			GameState.data["bag_value"] = 1200.0
			var hp := conveyor.cell_center(conveyor.hoppers.keys()[0])
			player.global_position = hp + Vector3(4, 1, -3)
			await get_tree().create_timer(2.5).timeout
			player.global_position = Vector3(40, 1, 104)
			rig.yaw = 1.0
			rig.pitch = -0.32
			if scenario == "beltbuild":
				conveyor.set_build(true)
				conveyor.select(1)
		"robotshow":
			GameState.data["robots"] = [1, 2, 3, 4]
			robots.rebuild()
			var xs := [-11.0, -5.5, 2.0, 12.0]
			for i in robots.bots.size():
				var b: Dictionary = robots.bots[i]
				b["pos"] = Vector3(xs[i], 0.0, 196.0)
				b["node"].global_position = b["pos"]
				b["node"].rotation.y = 0.5
				b["face"] = Vector3(sin(0.5), 0, cos(0.5))
				b["busy_until"] = 1e9
				b["carry"] = float(b["def"]["carry"]) * 0.6
			player.global_position = Vector3(0, 1, 207)
			await get_tree().create_timer(0.5).timeout
			for b in robots.bots:
				b["swing_t"] = float(b["def"]["windup"]) * 0.9
				b["impact_done"] = true
			await get_tree().create_timer(0.02).timeout
			rig.yaw = 0.0
			rig.pitch = 0.08
		"robots", "walker":
			GameState.data["robots"] = [4] if scenario == "walker" else [3, 2, 1]
			player.global_position = Vector3(14, 1, mountain.R + 22.0)
			robots.rebuild()
			for b in robots.bots:
				b["pos"] = Vector3(b["pos"].x, 0.0, mountain.R + 12.0 + randf() * 4.0)
				b["node"].global_position = b["pos"]
			await get_tree().create_timer(9.0).timeout
			rig.yaw = 0.1
			rig.pitch = -0.08
		"meadow":
			player.global_position = Vector3(30, 1, 170)
			rig.yaw = 0.15
			rig.pitch = 0.02
		"tp":
			rig.set_first_person(false)
			rig.pitch = -0.2
		"tpwalk", "tpcrouch":
			rig.set_first_person(false)
			rig.pitch = -0.15
			rig.yaw = 0.0
			player.global_position = Vector3(0, 1, 200)
			if scenario == "tpcrouch":
				Input.action_press("crouch")
				await get_tree().create_timer(0.6).timeout
			else:
				Input.action_press("move_forward")
				await get_tree().create_timer(0.85).timeout
			rig.yaw = PI * 0.75
	if OS.get_cmdline_user_args().has("--lamp"):
		player.toggle_headlamp()
	if time_arg != "":
		GameState.set_setting("day_cycle", 1 if time_arg == "day" else 0)
		world.set_time_of_day(time_arg)
		world.set_process(false)
		world._update_daylight()
	if cam_pos != Vector3.INF:
		var gy := maxf(mountain.terrain.surface_y(cam_pos.x, cam_pos.z), 0.0)
		player.global_position = Vector3(cam_pos.x, gy + 1.0, cam_pos.z)
	if not is_nan(cam_yaw):
		rig.yaw = cam_yaw
	if not is_nan(cam_pitch):
		rig.pitch = cam_pitch
	await get_tree().create_timer(1.5).timeout
	if shot != "":
		var img := get_viewport().get_texture().get_image()
		img.save_png(shot)
		print("SHOT ", shot, " bag=", GameState.bag_count(), " loot=", loot.count(), " mined=", mountain.mined_voxels)
	get_tree().quit()

var home_cd_until := 0.0
## Телепорт домой (T): к началу тропы у горы. С камешком в руках нельзя — его надо донести.
func teleport_home() -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if player.carrying:
		GameState.notify.emit("С камешком телепорт не работает — неси его в Зал славы", Color8(255, 170, 140))
		return
	if now < home_cd_until:
		GameState.notify.emit("Телепорт перезаряжается: %d с" % int(ceil(home_cd_until - now)), Color8(255, 200, 150))
		return
	home_cd_until = now + 15.0
	var p: Vector3 = Config.mountain["spawn_pos"]
	fx.flash(player.global_position + Vector3(0, 2, 0), Color8(140, 200, 255), 6.0, 10.0, 0.4)
	fx.ring(player.global_position + Vector3(0, 0.3, 0), 4.0, Color8(140, 200, 255), 0.5)
	player.global_position = p + Vector3(0, 2, 0)
	player.velocity = Vector3.ZERO
	player.cart_pos = player.global_position
	rig.eye_y = player.global_position.y + CameraRig.EYE_HEIGHT
	fx.ring(p + Vector3(0, 0.3, 0), 4.0, Color8(140, 200, 255), 0.6)
	Sfx.play("whoosh", null, -2.0, 0.7)
	GameState.notify.emit("Ты дома", Color8(150, 210, 255))

func _build_target_ring() -> void:
	target_ring = MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.85
	tm.outer_radius = 1.0
	tm.rings = 32
	tm.ring_segments = 4
	target_ring.mesh = tm
	target_mat = Models.glow_mat(Color(1, 1, 1), 1.5, 0.75)
	target_mat.no_depth_test = true
	target_ring.material_override = target_mat
	target_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(target_ring)
	target_ring.visible = false

# ----------------------------------------------------------------------
# Ввод
# ----------------------------------------------------------------------
func _unhandled_input(event: InputEvent) -> void:
	if not ready_done:
		return
	if in_menu:
		if event.is_action_pressed("console"):
			console.toggle()
		elif event.is_action_pressed("menu") and pause_menu.is_open():
			pause_menu.toggle()
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		lmb_held = event.pressed and not _ui_blocking()
	if event.is_action_pressed("console"):
		console.toggle()
		get_viewport().set_input_as_handled()
		return
	if console.is_open():
		return
	if conveyor.build_on and not _ui_blocking():
		if event.is_action_pressed("menu") or event.is_action_pressed("build"):
			conveyor.set_build(false)
			Sfx.play("click")
			get_viewport().set_input_as_handled()
			return
		for i in 4:
			if event.is_action_pressed("slot%d" % (i + 1)):
				conveyor.select(i)
				return
		if event.is_action_pressed("rotate"):
			conveyor.rotate_action()
			return
		if event.is_action_pressed("demolish"):
			conveyor.toggle_demolish()
			return
		if event is InputEventMouseButton and event.pressed:
			if event.button_index == MOUSE_BUTTON_LEFT:
				conveyor.press()
				return
			if event.button_index == MOUSE_BUTTON_RIGHT:
				conveyor.remove_at_aim()
				return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		conveyor.release()
	if event.is_action_pressed("menu"):
		if shop.is_open():
			shop.toggle()
		elif hud.help_panel.visible:
			hud.toggle_help()
		else:
			pause_menu.toggle()
	elif event.is_action_pressed("fullscreen"):
		GameState.set_setting("fullscreen", not GameState.setting("fullscreen"))
		pause_menu.apply_fullscreen()
	if pause_menu.is_open():
		return
	if event.is_action_pressed("shop"):
		Sfx.play("click")
		shop.toggle()
	elif event.is_action_pressed("help"):
		hud.toggle_help()
	elif event.is_action_pressed("detector"):
		pebbles.toggle_detector()
	elif event.is_action_pressed("scan"):
		scanner.scan()
	elif event.is_action_pressed("pickup"):
		if not pebbles.try_pickup():
			player.toggle_headlamp()
	elif event.is_action_pressed("home"):
		teleport_home()
	elif event.is_action_pressed("build"):
		if player.carrying:
			GameState.notify.emit("Сначала донеси камешек", UiTheme.BAD)
		else:
			conveyor.set_build(true)
			Sfx.play("click")
			GameState.notify.emit("Стройка: поставь воронку (2) у горы и тяни ленту (1) к переработчику", Color8(200, 220, 255))
	elif event.is_action_pressed("view"):
		rig.set_first_person(not rig.first_person)
		GameState.set_setting("view", "fp" if rig.first_person else "tp")
		pause_menu.sync_view(rig.first_person)
		Sfx.play("click")

func _input(event: InputEvent) -> void:
	# отпускание ЛКМ ловим всегда (даже над интерфейсом)
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		lmb_held = false
		if conveyor:
			conveyor.release()

func _ui_blocking() -> bool:
	return shop.is_open() or pause_menu.is_open() or console.is_open() or hud.any_window_open()

func _on_hud_button(action: String) -> void:
	match action:
		"shop": shop.toggle()
		"detector": pebbles.toggle_detector()
		"scan": scanner.scan()
		"help": hud.toggle_help()
		"menu": pause_menu.toggle()

# ----------------------------------------------------------------------
# Кадр
# ----------------------------------------------------------------------
func _process(delta: float) -> void:
	if not ready_done:
		return
	world.follow_camera(rig.cam.global_position)
	if in_menu:
		_update_menu_cam(delta)
		player.input_enabled = false
		if DisplayServer.get_name() != "headless":
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		return
	player.input_enabled = not console.is_open() and not _ui_blocking()
	rig.set_mouse_enabled(not _ui_blocking())
	if _ui_blocking():
		lmb_held = false
	var aim := _mouse_ray()
	if conveyor.build_on:
		target_ring.visible = false
		var sp := get_viewport().get_visible_rect().size * 0.5
		var from := rig.cam.project_ray_origin(sp)
		var q := PhysicsRayQueryParameters3D.create(from, from + rig.cam.project_ray_normal(sp) * 140.0, 1)
		conveyor.update_aim(get_world_3d().direct_space_state.intersect_ray(q) if not _ui_blocking() else {})
		if lmb_held and not _ui_blocking():
			conveyor.drag_update()
	else:
		_update_target(aim)
		if lmb_held and not _ui_blocking() and not finale_running:
			_try_dig(aim)
	if belt_acc > 0.0:
		belt_acc_t -= delta
		if belt_acc_t <= 0.0:
			belt_acc_t = 1.4
			var drop := Vector3(0, 10.5, 137)
			fx.float_text(drop, "+%s" % Config.fmt(belt_acc), Color8(255, 215, 80), 80)
			if player.global_position.distance_to(drop) < 60.0:
				Sfx.play("sell", drop, -12.0)
			belt_acc = 0.0
	if Time.get_ticks_msec() / 1000.0 - combo_t > Config.combo["window"]:
		combo = 0
	# продажа у переработчика
	sell_t -= delta
	if sell_t <= 0.0 and world.near_processor(player.global_position) and GameState.bag_count() > 0.0:
		sell_t = 0.4
		_sell()
	# сохранение мира раз в минуту
	save_t += delta
	if save_t > 60.0:
		save_t = 0.0
		_save_mountain()
	world.set_site_progress(mountain.move_progress())
	if mountain.move_progress() >= 1.0 and not mountain.heart_open and not finale_running:
		mountain.open_heart()
		shield_notified = true
		Sfx.play("fanfare")
		fx.shake(0.4)
		GameState.notify.emit("ЩИТ СЕРДЦА ПАЛ! У подножия открылся светящийся туннель — иди к Сердцу и разбей его!", Color8(255, 150, 170))
	heart_pulse_t -= delta
	if heart_pulse_t <= 0.0:
		heart_pulse_t = float(Config.heart["pulse_every"])
		_heart_pulse()
	if laser_t > 0.0:
		laser_t -= delta
		if laser_t <= 0.0 and laser:
			laser.visible = false
	var prompt := ["", ""]
	if not player.carrying and pebbles.nearest_pickup(player.global_position + Vector3(0, 1.5, 0)) >= 0:
		prompt = ["F", "Подобрать камешек"]
	elif world.near_processor(player.global_position) and GameState.bag_count() <= 0.0:
		prompt = ["", "Переработчик: принеси камни — они продадутся сами"]
	elif player.global_position.distance_to(Vector3(62, 0, 128)) < 12.0:
		prompt = ["B", "Открыть лавку"]
	var aim_kind := _aim_kind(aim)
	var markers := [
		{"pos": world.processor_intake, "label": "Переработчик", "color": Color8(255, 200, 70)},
		{"pos": Vector3(62, 0, 128), "label": "Лавка", "color": Color8(240, 110, 90)},
		{"pos": Config.pebble["hall_pos"], "label": "Зал славы", "color": Color8(255, 230, 150) if player.carrying else Color8(200, 190, 255)},
		{"pos": mountain.center, "label": "Гора", "color": Color8(150, 220, 140)},
	]
	if mountain.heart_open and mountain.heart and not finale_running:
		markers.append({"pos": mountain.heart_entrance(), "label": "Сердце", "color": mountain.heart.color.lightened(0.3)})
	if pebbles.arrow_target != null:
		markers.append({"pos": pebbles.arrow_target, "label": "Сигнал", "color": Color8(255, 90, 90) if pebbles.signal_real else Color8(120, 200, 255)})
	hud.update_hud(delta, {
		"number": mountain.number, "biome": mountain.biome["name"], "move": mountain.move_progress(),
		"heart_open": mountain.heart_open, "heart_frac": mountain.heart.frac() if mountain.heart else 1.0, "finale": finale_running,
		"goal": Config.move_goal_for(mountain.number), "pebble": pebbles.state, "combo": combo, "prompt": prompt,
		"detector_on": pebbles.detector_on, "signal": pebbles.signal_strength, "signal_real": pebbles.signal_real,
		"detector_name": pebbles.detector_def()["name"], "detector_hint": pebbles.detector_hint(), "scan_cd": scanner.cooldown_left,
		"aim_active": aim_kind != "" and not _ui_blocking(), "aim_color": target_mat.emission,
		"yaw": rig.yaw, "player_pos": player.global_position, "markers": markers,
	})

## Луч из камеры через курсор: {position, normal, collider} или пусто
func _mouse_ray() -> Dictionary:
	# прицел всегда в центре экрана
	return _ray_from_screen(get_viewport().get_visible_rect().size * 0.5)

func _ray_from_screen(sp: Vector2) -> Dictionary:
	var cam := rig.cam
	var from := cam.project_ray_origin(sp)
	var dir := cam.project_ray_normal(sp)
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * 400.0, 1 | 2 | 8)
	q.exclude = [player.get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(q)

func _aim_kind(hit: Dictionary) -> String:
	if hit.is_empty():
		return ""
	var col: Object = hit["collider"]
	if col is OreNode:
		return "node"
	if col is Heart:
		return "heart"
	if col is StaticBody3D and col.has_meta("weak"):
		return "weak"
	if col is StaticBody3D and col.get_parent() is VoxelTerrain and mountain.in_dig_zone(hit["position"]):
		return "terrain"
	return ""

func _update_target(hit: Dictionary) -> void:
	var kind := _aim_kind(hit)
	if kind == "" or _ui_blocking():
		target_ring.visible = false
		return
	var pos: Vector3 = hit["position"]
	var n: Vector3 = hit["normal"]
	var tool := GameState.tool()
	var in_range := _dist_to_player(pos) <= float(tool["range"]) + 2.0
	var col := Color(1, 1, 1)
	if not in_range:
		col = Color(1, 0.35, 0.3)
	elif kind == "node" and GameState.data["tool_tier"] < (hit["collider"] as OreNode).min_tier:
		col = Color(1, 0.6, 0.2)
	elif kind == "weak":
		col = Color(1, 0.85, 0.3)
	elif kind == "heart":
		col = Color(1, 0.4, 0.55)
	target_mat.albedo_color = Color(col, 0.75)
	target_mat.emission = col
	target_ring.visible = true
	target_ring.global_position = pos + n * 0.15
	var r: float = minf(float(Config.dig_profile(GameState.data["tool_tier"])["w"]), 6.0) * 0.8 if not kind in ["node", "heart"] else 1.2
	target_ring.scale = Vector3.ONE * maxf(r, 1.0)
	var up := n
	var side := Vector3.RIGHT if absf(up.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD
	var fwd := up.cross(side).normalized()
	target_ring.global_basis = Basis(up.cross(fwd).normalized(), up, fwd).scaled(Vector3.ONE * maxf(r, 1.0))

func _dist_to_player(p: Vector3) -> float:
	return p.distance_to(player.global_position + Vector3(0, 2.5, 0))

# ----------------------------------------------------------------------
# Копание
# ----------------------------------------------------------------------
func _try_dig(hit: Dictionary) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if now < next_dig:
		return
	var kind := _aim_kind(hit)
	if kind == "":
		return
	var tool := GameState.tool()
	var pos: Vector3 = hit["position"]
	if _dist_to_player(pos) > float(tool["range"]) + 2.0:
		if now - far_notified > 2.0:
			far_notified = now
			GameState.notify.emit("Далеко! Подойди ближе (дальность инструмента %d)" % int(tool["range"]), Color8(255, 170, 150))
		return
	next_dig = now + float(tool["cooldown"])
	if now - combo_t <= Config.combo["window"]:
		combo += 1
	else:
		combo = 1
	combo_t = now
	if combo > GameState.data["best_combo"]:
		GameState.data["best_combo"] = combo
	var mult: float = 1.0 + minf(combo, Config.combo["max"]) * Config.combo["bonus_per_hit"]
	var style: String = tool["style"]
	player.swing(style, pos, float(tool["cooldown"]))
	hud.pulse_hit()
	var target: Object = hit["collider"]
	var normal: Vector3 = hit["normal"]
	var delay: float = tool.get("delay", player.swing_len * player.impact_fraction(style))
	if style == "throw":
		_throw_dynamite(pos, delay)
	elif style == "blackhole":
		_black_hole_fx(pos, delay)
	elif style == "beam":
		_laser_fx(pos)
	elif style == "gravity":
		fx.ring(pos, Config.dig_profile(GameState.data["tool_tier"])["w"], Color8(255, 170, 60), 0.6)
	if style in ["chop", "slam", "punch"]:
		Sfx.play("whoosh", player.global_position, -14.0, randf_range(1.2, 1.5))
	if delay <= 0.02:
		_apply_hit(kind, target, pos, normal, mult)
	else:
		get_tree().create_timer(delay).timeout.connect(func(): _apply_hit(kind, target, pos, normal, mult))

func _apply_hit(kind: String, target: Object, pos: Vector3, normal: Vector3, mult: float) -> void:
	var tool := GameState.tool()
	var tier: int = GameState.data["tool_tier"]
	if kind == "node":
		if is_instance_valid(target) and not (target as Node).is_queued_for_deletion():
			_hit_node(target as OreNode, float(tool["node_damage"]) * mult, tier, pos, false)
		return
	if kind == "heart":
		_hit_heart(float(tool["node_damage"]) * mult, pos)
		return
	var dp := Config.dig_profile(tier)
	# взрывы и мощные инструменты рядом с Сердцем тоже его ранят
	if mountain.heart_open and mountain.heart and pos.distance_to(mountain.heart.global_position) < float(dp["w"]) + 5.0:
		_hit_heart(float(tool["node_damage"]) * mult, pos)
	var radius: float = dp["w"]
	var depth: float = dp["d"]
	var power: float = tool["power"] * mult
	var slow: float = dp["slow"]
	var crit := false
	if kind == "weak" and is_instance_valid(target):
		radius += 4.0
		depth += 2.5
		power = power * 2.5 + 1.0
		slow = minf(slow * 2.0, 1.0)
		(target as Node).queue_free()
		crit = true
	var res := mountain.dig(pos, radius, power, depth, normal, dp["soft"], dp["max"], slow)
	if res.get("blocked", false):
		_too_hard(pos, normal, int(res["blocked_mat"]), tool)
		return
	var stones: float = res["stones"]
	var mat: int = res["mat"]
	var color: Color = mountain.terrain.palette[mat] if mat > 0 else Color8(130, 120, 110)
	if mat == 1 or mat == 2:
		color = mountain.terrain.palette[3]  # трава → земля
	var shake: float = tool["shake"]
	var style: String = tool["style"]
	# звук и эффекты
	if stones > 0.0:
		var pitch := clampf(1.25 - radius * 0.04, 0.55, 1.2) * randf_range(0.92, 1.08)
		var hard: float = Config.materials[mat]["hardness"]
		if hard >= 1.5:
			Sfx.play("hit", pos, -6.0 + minf(radius, 8.0), pitch * 1.1, 0.05)
		Sfx.play("dig", pos, -3.0 + minf(radius * 0.8, 9.0), pitch, 0.03)
		fx.dust(pos + normal * 0.5, color, radius)
		# комья земли или щебень: чем твёрже материал и сильнее удар — тем больше
		var n_deb := clampi(int(2.0 + stones * 0.6 + (2.0 if hard >= 1.5 else 0.0)), 2, 12)
		loot.debris(pos, normal, color, n_deb, clampf(radius / 2.2, 0.7, 2.5))
		loot.wake_near(pos, maxf(radius, depth))
	if style == "throw" or style == "blackhole":
		# взрыв раскидывает лежащие камни, чёрная дыра — затягивает
		loot.blast(pos, radius * 2.5, 38.0 if style == "throw" else -30.0)
		Sfx.play("boom", pos, 4.0, 1.0 if style == "throw" else 0.7)
		fx.flash(pos + normal * 2.0, Color8(255, 190, 120) if style == "throw" else Color8(170, 80, 255), 8.0, radius * 4.0, 0.5)
		fx.ring(pos + normal * 0.5, radius * 1.4, Color8(255, 210, 150), 0.6)
	if crit:
		Sfx.play("crystal", pos, 0.0, 0.8)
		fx.sparks(pos, Color8(255, 210, 80), 30)
		GameState.notify.emit("ТРЕЩИНА! Воронка шире, камней ×1.5", Color8(255, 210, 90))
	fx.shake(shake * (0.6 if style != "rapid" else 0.25))
	if stones > 0.0:
		var value: float = res["value"] * Config.world_value(mountain.number)
		if crit:
			stones *= 1.5
			value *= 1.5
		GameState.data["total_stones"] += stones
		GameState.unlock("FIRST_STONE")
		if GameState.data["total_stones"] >= 10000:
			GameState.unlock("STONES_10K")
		if tool.get("direct", false):
			loot.direct(pos, stones, value, color)
		else:
			var push := player.global_position - pos
			push.y = 0
			push = push.normalized() if push.length() > 0.1 else Vector3.ZERO
			if not loot.spawn(pos + push * 1.5 + normal * 1.0, push, stones, value, color):
				loot.direct(pos, stones, value, color)
	# широкий удар задевает руды
	if radius >= 5.0:
		for n in mountain.nodes_in_radius(pos, radius):
			_hit_node(n, float(tool["node_damage"]) * mult * 0.5, tier, n.global_position, true)

## Инструмент не берёт этот материал: звон, искры и подсказка
func _too_hard(pos: Vector3, normal: Vector3, mat: int, tool: Dictionary) -> void:
	Sfx.play("clang", pos, -6.0, randf_range(1.2, 1.4))
	fx.sparks(pos + normal * 0.3, Color8(255, 230, 170), 10)
	fx.dust(pos + normal * 0.4, Color8(150, 145, 140), 1.0)
	var now := Time.get_ticks_msec() / 1000.0
	if now - clang_t < 2.5:
		return
	clang_t = now
	var mname: String = Config.materials[mat]["name"] if mat > 0 and mat < Config.materials.size() else "Rock"
	var ru: String = Config.mat_names_ru.get(mname, "камень")
	var need := ""
	var hard: float = Config.materials[mat]["hardness"] if mat > 0 else 1.5
	for t in range(1, Config.tools.size() + 1):
		if Config.dig_efficiency(t, hard) > 0.0:
			need = Config.tool_def(t)["name"]
			break
	var who: String = "Руками" if GameState.data["tool_tier"] <= 1 else String(tool["name"])
	GameState.notify.emit("%s %s не взять. Нужен инструмент покрепче: %s" % [who, ru, need], Color8(255, 170, 140))

func _hit_heart(dmg: float, pos: Vector3) -> void:
	var h := mountain.heart
	if h == null or finale_running:
		return
	match h.hit(dmg):
		"shield":
			Sfx.play("clang", pos, -2.0, 0.7)
			fx.sparks(pos, h.color.lightened(0.5), 16)
			var now := Time.get_ticks_msec() / 1000.0
			if now - clang_t > 1.5:
				clang_t = now
				GameState.notify.emit("Сердце под щитом! Перенеси ещё %d%% горы" % int((1.0 - mountain.move_progress()) * 100.0), Color8(255, 150, 170))
		"hit":
			Sfx.play("hit", pos, 0.0, randf_range(0.6, 0.75))
			fx.sparks(pos, h.color.lightened(0.4), 12)
			fx.float_text(pos + Vector3(0, 2, 0), "-%d" % int(dmg), h.color.lightened(0.5), 64)
		"broken":
			_heart_broken()

func _heart_pulse() -> void:
	var h := mountain.heart
	if h == null or not mountain.heart_open or finale_running:
		return
	var hp := h.global_position
	var r: float = Config.heart["pulse_radius"]
	fx.ring(hp, r * 0.7, h.color, 0.9)
	fx.flash(hp, h.color, 6.0, 40.0, 0.5)
	Sfx.play("boom", hp, -14.0, 0.6)
	var d := player.global_position - hp
	if d.length() < r * 0.6:
		var push := Vector3(d.x, 0, d.z).normalized() * 18.0
		player.velocity += push + Vector3(0, 14, 0)
		fx.shake(0.35)

## Сердце разбито: награда, гора проваливается, растёт следующая в новом биоме
func _heart_broken() -> void:
	if finale_running:
		return
	finale_running = true
	var n := mountain.number
	var hpos := mountain.heart.global_position
	var col: Color = mountain.heart.color
	var reward := floorf(Config.completion_reward_for(n) * GameState.multiplier())
	GameState.add_coins(reward)
	GameState.data["mountains"] = int(GameState.data.get("mountains", 0)) + 1
	GameState.unlock("FIRST_MOUNTAIN")
	mountain.heart.visible = false
	fx.gem_burst(hpos, col)
	fx.sparks(hpos, col.lightened(0.4), 60)
	fx.flash(hpos, col, 14.0, 90.0, 1.4)
	fx.ring(hpos, 30.0, col, 1.2)
	fx.shake(0.9)
	Sfx.play("boom", hpos, 2.0, 0.7)
	Sfx.play("fanfare")
	GameState.notify.emit("СЕРДЦЕ РАЗБИТО! Гора №%d переехала! +%s монет" % [n, Config.fmt(reward)], Color8(255, 130, 170))
	fx.float_text(player.global_position + Vector3(0, 7, 0), "+%s" % Config.fmt(reward), Color8(255, 215, 80), 120)
	GameState.save_game()
	await get_tree().create_timer(2.5).timeout
	# игрока — домой, гора проваливается
	if player.carrying:
		pebbles.clear()
	player.global_position = Config.mountain["spawn_pos"] + Vector3(0, 1, 0)
	player.velocity = Vector3.ZERO
	loot.clear()
	var tw := create_tween()
	tw.tween_property(mountain, "position:y", -mountain.H * 1.3, 4.0).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	for i in 8:
		get_tree().create_timer(i * 0.45).timeout.connect(func():
			var a := randf() * TAU
			fx.dust(mountain.center + Vector3(cos(a), 0, sin(a)) * mountain.R * 0.9 + Vector3(0, 2, 0), Color8(150, 135, 115), 14.0)
			fx.shake(0.25))
	Sfx.play("boom", mountain.center, -2.0, 0.45)
	await tw.finished
	_switch_mountain(n + 1)
	mountain.position.y = -mountain.H * 1.3
	var nb: String = mountain.biome["name"]
	GameState.notify.emit("Растёт гора №%d: %s!" % [n + 1, nb], Color8(150, 255, 170))
	var tw2 := create_tween()
	tw2.tween_property(mountain, "position:y", 0.0, 4.5).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	for i in 6:
		get_tree().create_timer(i * 0.6).timeout.connect(func(): fx.shake(0.2))
	await tw2.finished
	mountain.position.y = 0.0
	finale_running = false
	_save_mountain()

## Камни доехали по конвейеру до переработчика
func _on_belt_delivered(stones: float, value: float) -> void:
	var coins := floorf(value * GameState.multiplier())
	GameState.add_coins(coins)
	if not finale_running:
		mountain.delivered += stones
	GameState.data["belt_delivered"] = float(GameState.data.get("belt_delivered", 0.0)) + stones
	GameState.unlock("FIRST_BELT")
	belt_acc += coins

func _switch_mountain(n: int) -> void:
	n = clampi(n, 1, 99)
	loot.clear()
	mountain.position.y = 0.0
	mountain.generate(n, randi() % 100000 + 1)
	pebbles.setup()
	world.apply_biome(mountain.biome)
	world.set_mountain(mountain)
	world.set_trophy(false)
	world.set_site_progress(0.0)
	shield_notified = false
	conveyor.clear_zone()
	robots.rebuild()
	_save_mountain()

func _hit_node(node: OreNode, dmg: float, tier: int, pos: Vector3, silent: bool) -> void:
	var r := node.damage(dmg, tier, silent)
	match r:
		"clang":
			if silent:
				return
			Sfx.play("clang", pos, -2.0)
			fx.sparks(pos, Color8(255, 230, 160), 18)
			var now := Time.get_ticks_msec() / 1000.0
			if now - clang_t > 1.2:
				clang_t = now
				GameState.notify.emit("Дзынь! %s не поддаётся. Нужен: %s" % [node.ore_name, Config.tool_def(node.min_tier)["name"]], Color8(255, 160, 140))
		"hit":
			Sfx.play("hit", pos, -2.0, randf_range(1.1, 1.3))
			fx.sparks(pos, Color(node.def["color"]).lightened(0.3), 8)
		"broken":
			_break_node(node)

func _break_node(node: OreNode) -> void:
	var pos := node.global_position
	var def := node.def
	var c: Color = def["color"]
	var wv := Config.world_value(mountain.number)
	var gems: int = def["gems"]
	var each: float = float(def["value"]) * wv
	for i in gems:
		if not loot.spawn(pos, Vector3.ZERO, 1.0, each, c, node.ore_name, c, 1):
			loot.direct(pos, 1.0, each, c)
	Sfx.play("crystal", pos, 0.0)
	Sfx.play("hit", pos, 0.0, 0.8)
	fx.gem_burst(pos, c)
	loot.debris(pos, Vector3.UP, c.darkened(0.2), 10, 1.4)
	fx.flash(pos, c, 4.0, 14.0, 0.5)
	fx.shake(0.15)
	GameState.data["ores_broken"] += 1
	GameState.unlock("FIRST_ORE")
	GameState.notify.emit("%s! Самоцветы: %d × %s" % [node.ore_name, gems, Config.fmt(each)], c.lightened(0.3))
	mountain.broken_nodes[node.node_id] = true
	node.queue_free()

func _throw_dynamite(target: Vector3, time: float) -> void:
	var d := Node3D.new()
	add_child(d)
	var red := Models.mat(Color8(210, 40, 35), 0.6)
	for i in 3:
		Models.cyl(d, 0.2, 0.2, 1.2, Color.WHITE, Vector3(-0.22 + i * 0.22, 0, 0), Vector3.ZERO, 8, red)
	Models.ball(d, 0.12, Color.WHITE, Vector3(0, 0.75, 0), 6, Models.glow_mat(Color8(255, 200, 80), 6.0))
	var from := _hand_pos()
	d.global_position = from
	Sfx.play("whoosh", from, -4.0, 0.8)
	var mid := from.lerp(target, 0.5) + Vector3(0, 6.0 + from.distance_to(target) * 0.15, 0)
	var tw := create_tween()
	tw.tween_method(func(t: float):
		if is_instance_valid(d):
			d.global_position = from.lerp(mid, t).lerp(mid.lerp(target, t), t)
			d.rotation = Vector3(t * 9.0, t * 4.0, 0)
	, 0.0, 1.0, time * 0.95)
	tw.tween_callback(d.queue_free)

func _black_hole_fx(target: Vector3, time: float) -> void:
	var b := Models.ball(self, 1.0, Color.BLACK, Vector3.ZERO, 16, Models.mat(Color(0.02, 0, 0.05), 0.1))
	b.global_position = target + Vector3(0, 2, 0)
	b.scale = Vector3.ONE * 0.2
	var ring := Models.torus(b, 1.1, 1.5, Color.WHITE, Vector3.ZERO, Vector3(0.4, 0, 0), Models.glow_mat(Color8(170, 80, 255), 4.0, 0.9))
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var tw := create_tween()
	tw.tween_property(b, "scale", Vector3.ONE * 5.0, time * 0.75).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(b, "rotation:y", TAU * 2.0, time)
	tw.tween_property(b, "scale", Vector3.ONE * 0.05, time * 0.25).set_ease(Tween.EASE_IN)
	tw.tween_callback(b.queue_free)

## Откуда вылетает динамит / луч: из руки перед камерой или из руки персонажа
func _hand_pos() -> Vector3:
	if rig.first_person and viewmodel:
		return viewmodel.grip.global_position + rig.forward() * 0.6
	return player.hand_r.global_position

func _laser_fx(target: Vector3) -> void:
	if laser == null:
		laser = MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.12
		cm.bottom_radius = 0.12
		cm.height = 1.0
		cm.radial_segments = 6
		laser.mesh = cm
		laser.material_override = Models.glow_mat(Color8(90, 230, 255), 6.0, 0.9)
		laser.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(laser)
	var hp := _hand_pos()
	var from := hp + (target - hp).normalized() * (0.6 if rig.first_person else 1.5)
	var mid := (from + target) * 0.5
	var length := from.distance_to(target)
	laser.visible = true
	laser.global_position = mid
	var dir := (target - from).normalized()
	var side := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	var x := dir.cross(side).normalized()
	laser.global_basis = Basis(x, dir, x.cross(dir)).scaled(Vector3(1, length, 1))
	laser_t = 0.15
	fx.sparks(target, Color8(150, 240, 255), 6)
	Sfx.play("beep", target, -14.0, 2.2, 0.08)

# ----------------------------------------------------------------------
# Камни, продажа
# ----------------------------------------------------------------------
func _on_collected(stones: float, gem: bool) -> void:
	Sfx.play("pop", null, -10.0 if not gem else -4.0, randf_range(0.95, 1.15) * (1.4 if gem else 1.0), 0.04)

func _on_bag_full() -> void:
	hud.flash_bag_full()
	GameState.notify.emit("Рюкзак полон! Неси камни в переработчик", Color8(255, 170, 120))
	Sfx.play("error", null, -10.0)

func _sell() -> void:
	var r := GameState.empty_bag()
	var stones: float = r[0]
	var value: float = r[1]
	var coins := floorf(value * GameState.multiplier())
	GameState.add_coins(coins)
	GameState.data["sells"] += 1
	GameState.unlock("FIRST_SELL")
	mountain.delivered += stones
	var hopper := world.processor_intake + Vector3(0, 7.0, 0)
	for i in clampi(int(ceil(stones / 15.0)), 2, 10):
		var delay := i * 0.05
		get_tree().create_timer(delay).timeout.connect(func():
			loot.fly_visual(player.global_position + Vector3(0, 3.5, 0), hopper, Color8(140, 125, 110), 1.0, 0.5))
	Sfx.play("sell", null, -2.0)
	fx.float_text(player.global_position + Vector3(0, 6.5, 0), "+%s" % Config.fmt(coins), Color8(255, 215, 80), 96)
	fx.sparks(hopper, Color8(255, 210, 80), 16)
	GameState.notify.emit("Сдано %s камней: +%s монет" % [Config.fmt(stones), Config.fmt(coins)], Color8(255, 220, 110))
	GameState.save_game()

func _on_bought(kind: String, tier: int) -> void:
	match kind:
		"tool":
			player.refresh_tool()
			GameState.notify.emit("Новый инструмент: %s!" % Config.tool_def(tier)["name"], Color8(150, 230, 150))
			fx.sparks(player.global_position + Vector3(0, 3, 0), Color8(255, 230, 120), 20)
		"bag":
			player.refresh_bag()
			player.update_bag_fill(GameState.bag_count() / maxf(GameState.capacity(), 1.0))
			GameState.notify.emit("Теперь у тебя: %s" % Config.bag_def(tier)["name"], Color8(150, 230, 150))
		"detector":
			if pebbles.detector_on:
				player.set_detector(true)
			GameState.notify.emit("Куплен %s" % Config.detector[tier - 1]["name"], Color8(150, 230, 150))
		"scanner":
			GameState.notify.emit("Новый сканер: %s" % Config.scanner[tier - 1]["name"], Color8(150, 230, 150))
		"robot":
			robots.rebuild()
			GameState.notify.emit("%s уже идёт копать! Поставь воронку (C), и он будет носить камни туда" % Config.robots[tier - 1]["name"], Color8(150, 230, 150))
		"belt_speed":
			conveyor.refresh_speed()
			GameState.notify.emit("Лента теперь %d м/с" % int(Config.belt_speed(tier)), Color8(150, 230, 150))
		_:
			GameState.notify.emit("Улучшение куплено!", Color8(150, 230, 150))

func _update_hall_board() -> void:
	var d := GameState.data
	var best: float = d["best_pebble_time"]
	var t := "—" if best <= 0.0 else "%d:%02d" % [int(best) / 60, int(best) % 60]
	world.set_hall_text("Камешков найдено: %d\nЛучшее время: %s" % [d["pebbles_found"], t])

# ----------------------------------------------------------------------
# Сохранение мира
# ----------------------------------------------------------------------
func _save_mountain() -> void:
	if not mountain:
		return
	var f := FileAccess.open(MOUNTAIN_SAVE + ".tmp", FileAccess.WRITE)
	if f == null:
		return
	f.store_var({"version": 1, "mountain": mountain.export_state(), "pebbles": pebbles.export_state()})
	f.close()
	var dir := DirAccess.open("user://")
	dir.remove("mountain.dat")
	dir.rename("mountain.dat.tmp", "mountain.dat")
	_update_hall_board()

func _load_mountain() -> bool:
	if not FileAccess.file_exists(MOUNTAIN_SAVE):
		return false
	var f := FileAccess.open(MOUNTAIN_SAVE, FileAccess.READ)
	if f == null:
		return false
	var d = f.get_var()
	f.close()
	if typeof(d) != TYPE_DICTIONARY or not d.has("mountain"):
		return false
	mountain.import_state(d["mountain"])
	pebbles.import_state(d.get("pebbles", {}))
	if pebbles.state == "none" and pebbles.hidden.is_empty() and pebbles.pickups.is_empty():
		pebbles.setup()
	shield_notified = mountain.move_progress() >= 1.0
	return true

func save_all() -> void:
	if conveyor:
		conveyor.save_layout()
	GameState.save_game()
	_save_mountain()

func _save_and_quit() -> void:
	save_all()
	get_tree().quit()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		if ready_done:
			save_all()
		get_tree().quit()

# ----------------------------------------------------------------------
# Консоль разработчика
# ----------------------------------------------------------------------
func _on_command(text: String) -> void:
	var parts := text.split(" ", false)
	var cmd := parts[0].to_lower()
	var arg := parts[1] if parts.size() > 1 else ""
	var out := ""
	match cmd:
		"help":
			out = "coins N · tool N · bag N · magnet N · speed N · detector N · scanner N · maxall · robot 1..4 · norobots · beltdemo\n" + \
				"tp hall|processor|mountain|top|pebble · pebble (где настоящий) · move P (0..1)\n" + \
				"mountain N · next · prev (другая гора/биом) · weak (трещина) · newmountain · fps · save · reset yes · time day|evening|night|0..1"
		"time":
			world.set_time_of_day(arg if arg != "" else "day")
			out = "Время суток: %.2f" % world.day_t
		"coins", "give":
			GameState.add_coins(float(arg) if arg != "" else 100000.0)
			out = "Монеты: %s" % Config.fmt(GameState.coins())
		"tool", "bag", "magnet", "detector", "scanner":
			var key: String = {"tool": "tool_tier", "bag": "bag_tier", "magnet": "magnet_level", "detector": "detector_tier", "scanner": "scanner_tier"}[cmd]
			var maxv: int = {"tool": Config.tools.size(), "bag": Config.bags.size(), "magnet": Config.magnet.size(), "detector": Config.detector.size(), "scanner": Config.scanner.size()}[cmd]
			GameState.data[key] = clampi(int(arg), 1, maxv)
			_refresh_all()
			out = "%s = %d" % [key, GameState.data[key]]
		"speed":
			GameState.data["speed_level"] = clampi(int(arg), 0, Config.speed["max_level"])
			out = "Скорость: %d" % GameState.walk_speed()
		"maxall":
			GameState.data["tool_tier"] = Config.tools.size()
			GameState.data["bag_tier"] = Config.bags.size()
			GameState.data["magnet_level"] = Config.magnet.size()
			GameState.data["detector_tier"] = Config.detector.size()
			GameState.data["scanner_tier"] = Config.scanner.size()
			GameState.data["speed_level"] = Config.speed["max_level"]
			_refresh_all()
			out = "Всё на максимум"
		"tp":
			var p := Vector3.ZERO
			match arg:
				"hall": p = Config.pebble["hall_pos"] + Vector3(0, 2, 14)
				"processor": p = world.processor_intake + Vector3(0, 1, -4)
				"mountain": p = Vector3(0, 0, mountain.R + 6.0)
				"top": p = Vector3(0, mountain.terrain.surface_y(0, 0) + 2.0, 0)
				"pebble":
					for h in pebbles.hidden:
						if h["real"]:
							p = Vector3(h["pos"].x, mountain.terrain.surface_y(h["pos"].x, h["pos"].z) + 2.0, h["pos"].z)
					for pk in pebbles.pickups:
						if pk["real"]:
							p = pk["node"].global_position + Vector3(2, 1, 0)
				_: p = Config.mountain["spawn_pos"]
			player.global_position = p
			player.velocity = Vector3.ZERO
			out = "Телепорт: %s" % str(p.round())
		"pebble":
			for h in pebbles.hidden:
				if h["real"]:
					out = "Настоящий камешек: %s (глубина %.0f)" % [str(h["pos"].round()), mountain.terrain.surface_y(h["pos"].x, h["pos"].z) - h["pos"].y]
			if out == "":
				out = "Состояние камешка: %s" % pebbles.state
		"move":
			mountain.delivered = mountain.move_goal_stones() * clampf(float(arg), 0.0, 1.0)
			out = "Переезд: %d%%" % int(mountain.move_progress() * 100.0)
		"weak":
			out = "Трещина: %s" % ("есть" if mountain.spawn_weak_point() else "не нашлось места")
		"mountain", "next", "prev":
			var n := mountain.number
			if cmd == "next": n += 1
			elif cmd == "prev": n -= 1
			else: n = int(arg) if arg != "" else n
			_switch_mountain(n)
			player.global_position = Config.mountain["spawn_pos"] + Vector3(0, 1, 0)
			player.velocity = Vector3.ZERO
			out = "Гора №%d · %s" % [mountain.number, mountain.biome["name"]]
		"newmountain":
			loot.clear()
			mountain.generate(mountain.number, randi() % 100000 + 1)
			pebbles.setup()
			world.set_mountain(mountain)
			world.set_trophy(false)
			shield_notified = false
			player.global_position = Config.mountain["spawn_pos"] + Vector3(0, 1, 0)
			out = "Новая гора №%d" % mountain.number
		"robot":
			var rt := clampi(int(arg) if arg != "" else 1, 1, Config.robots.size())
			GameState.add_robot(rt)
			robots.rebuild()
			out = "Робот: %s. Флот: %s" % [Config.robots[rt - 1]["name"], str(GameState.data["robots"])]
		"norobots":
			GameState.data["robots"] = []
			robots.rebuild()
			out = "Роботы убраны"
		"beltdemo":
			# воронка у подножия и лента к переработчику (для проверки)
			GameState.add_coins(200000)
			var hz := int(ceil((mountain.R + 14.0) / 4.0))
			var x0 := 6
			conveyor.place("hopper", Vector2i(x0, hz), 0)
			var c := Vector2i(x0, hz + 1)
			while not conveyor.in_intake(c) and c.y < 60:
				var kind := "crusher" if c.y == hz + 6 else ("booster" if c.y == hz + 3 else "belt")
				var err := conveyor.place(kind, c, 0)
				if err != "":
					out = "Не встало (%d,%d): %s" % [c.x, c.y, err]
					break
				if c.y >= 32:
					break
				c.y += 1
			# поворот к переработчику
			var cur := c
			conveyor.rotate_piece(cur, 3)
			cur.x -= 1
			while not conveyor.in_intake(cur) and cur.x > -10:
				conveyor.place("belt", cur, 3)
				cur.x -= 1
			if out == "":
				out = "Линия построена. Воронок: %d, деталей: %d" % [conveyor.hoppers.size(), conveyor.grid.size()]
		"fps":
			hud.fps_lbl.visible = not hud.fps_lbl.visible
			out = "FPS: %s" % ("вкл" if hud.fps_lbl.visible else "выкл")
		"save":
			save_all()
			out = "Сохранено в %s" % ProjectSettings.globalize_path("user://")
		"reset":
			if arg == "yes":
				GameState.reset_progress()
				DirAccess.open("user://").remove("mountain.dat")
				_refresh_all()
				out = "Прогресс сброшен. Перезапусти игру, чтобы вырастить новую гору."
			else:
				out = "Чтобы сбросить прогресс, напиши: reset yes"
		_:
			out = "Неизвестная команда. help — список"
	console.print_line(out)

func _refresh_all() -> void:
	player.refresh_tool()
	player.refresh_bag()
	if pebbles.detector_on:
		player.set_detector(true)
	GameState.coins_changed.emit(GameState.coins())
	GameState.bag_changed.emit(GameState.bag_count(), GameState.capacity())
	GameState.upgrades_changed.emit()
