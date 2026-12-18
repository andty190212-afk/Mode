extends CanvasLayer
class_name PauseMenu
## Меню (Esc): продолжить, настройки, сохранить и выйти. Настройки открываются и из главного меню.

signal quit_requested
signal quality_changed(q: int)
signal view_changed(first_person: bool)
signal closed
signal help_requested

var dim: ColorRect
var panel: PanelContainer
var settings_box: VBoxContainer
var main_box: VBoxContainer
var title: Label
var settings_only := false
var view_opt: OptionButton

func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UiTheme.theme()
	add_child(root)
	dim = ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.05, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)
	panel = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiTheme.panel_box(Color(0.07, 0.08, 0.11, 0.97), 24, 1))
	panel.custom_minimum_size = Vector2(600, 0)
	UiTheme.place(panel, 0.5, 0.5, 0, 0)
	root.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	panel.add_child(v)
	title = UiTheme.lbl("ПАУЗА", 34, UiTheme.ACCENT, true)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	main_box = VBoxContainer.new()
	main_box.add_theme_constant_override("separation", 10)
	v.add_child(main_box)
	for b in [["Продолжить", "resume"], ["Настройки", "settings"], ["Как играть", "help"], ["Сохранить и выйти", "quit"]]:
		var btn := UiTheme.button(b[0], 56, 20)
		var a: String = b[1]
		if a == "resume":
			UiTheme.primary(btn)
		btn.pressed.connect(func(): _on(a))
		main_box.add_child(btn)
	settings_box = VBoxContainer.new()
	settings_box.add_theme_constant_override("separation", 12)
	v.add_child(settings_box)
	_section("Звук")
	_slider("Общая громкость", "master_volume", 0.0, 1.0, true)
	_slider("Музыка", "music_volume", 0.0, 1.0, true)
	_slider("Звуки", "sfx_volume", 0.0, 1.0, true)
	_section("Управление и камера")
	_slider("Чувствительность мыши", "mouse_sens", 0.2, 3.0, false)
	_slider("Угол обзора", "fov", 60.0, 110.0, false, "%d°")
	view_opt = _option("Вид", ["От первого лица", "От третьего лица"], 0 if str(GameState.setting("view")) != "tp" else 1, func(i):
		GameState.set_setting("view", "fp" if i == 0 else "tp")
		view_changed.emit(i == 0))
	_check("Инвертировать мышь по вертикали", "invert_y", func(_on): pass)
	_section("Графика")
	_option("Качество", ["Низкое", "Среднее", "Высокое", "Ультра"], int(GameState.setting("quality")), func(i):
		GameState.set_setting("quality", i)
		quality_changed.emit(i))
	var dc = GameState.setting("day_cycle")
	_option("Время суток", ["Смена дня и ночи", "Всегда день"], int(dc) if dc != null else 0, func(i):
		GameState.set_setting("day_cycle", i))
	_check("Полный экран (F11)", "fullscreen", func(_on): apply_fullscreen())
	var back := UiTheme.button("Готово", 52, 20)
	UiTheme.primary(back)
	back.pressed.connect(func():
		Sfx.play("click")
		GameState.save_game()
		if settings_only:
			_close()
		else:
			settings_box.visible = false
			main_box.visible = true
			title.text = "ПАУЗА")
	settings_box.add_child(back)
	var ver := UiTheme.lbl("Версия %s  ·  сохранения: %s" % [Config.VERSION, ProjectSettings.globalize_path("user://")], 12, UiTheme.MUTED)
	ver.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	ver.custom_minimum_size = Vector2(560, 0)
	v.add_child(ver)
	settings_box.visible = false
	panel.visible = false
	dim.visible = false

func _section(text: String) -> void:
	var l := UiTheme.lbl(text.to_upper(), 13, UiTheme.MUTED, true)
	settings_box.add_child(l)

func _row(text: String) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	settings_box.add_child(h)
	var l := UiTheme.lbl(text, 18)
	l.custom_minimum_size = Vector2(250, 0)
	h.add_child(l)
	return h

func _slider(text: String, key: String, lo: float, hi: float, volume: bool, fmt := "%d%%") -> void:
	var h := _row(text)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = 0.01 if hi <= 3.0 else 1.0
	s.value = float(GameState.setting(key))
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.focus_mode = Control.FOCUS_NONE
	h.add_child(s)
	var val := UiTheme.lbl("", 16, UiTheme.TEXT, true)
	val.custom_minimum_size = Vector2(56, 0)
	val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	h.add_child(val)
	var show := func(x: float):
		if fmt == "%d%%":
			val.text = "%d%%" % int(round(x * 100.0)) if hi <= 1.0 else "%.1f" % x
		else:
			val.text = fmt % int(x)
	if key == "mouse_sens":
		show = func(x: float): val.text = "%.1f" % x
	show.call(s.value)
	s.value_changed.connect(func(x):
		GameState.set_setting(key, x)
		show.call(x)
		if volume:
			Sfx.apply_volumes())

func _option(text: String, items: Array, selected: int, cb: Callable) -> OptionButton:
	var h := _row(text)
	var opt := OptionButton.new()
	opt.focus_mode = Control.FOCUS_NONE
	opt.add_theme_font_override("font", UiTheme.font_bold())
	for it in items:
		opt.add_item(it)
	opt.selected = selected
	opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	opt.custom_minimum_size = Vector2(0, 42)
	opt.item_selected.connect(func(i): Sfx.play("click"); cb.call(i))
	h.add_child(opt)
	return opt

func _check(text: String, key: String, cb: Callable) -> void:
	var h := _row(text)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(sp)
	var c := CheckBox.new()
	c.button_pressed = bool(GameState.setting(key))
	c.focus_mode = Control.FOCUS_NONE
	c.toggled.connect(func(on):
		GameState.set_setting(key, on)
		Sfx.play("click")
		cb.call(on))
	h.add_child(c)

func apply_fullscreen() -> void:
	if DisplayServer.get_name() == "headless":
		return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if GameState.setting("fullscreen") else DisplayServer.WINDOW_MODE_WINDOWED)

func is_open() -> bool:
	return panel.visible

func sync_view(first_person: bool) -> void:
	view_opt.selected = 0 if first_person else 1

func toggle() -> void:
	if panel.visible:
		_close()
		return
	settings_only = false
	panel.visible = true
	dim.visible = true
	settings_box.visible = false
	main_box.visible = true
	title.text = "ПАУЗА"
	get_tree().paused = true
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Sfx.play("click")

## Только настройки (из главного меню)
func open_settings() -> void:
	settings_only = true
	panel.visible = true
	dim.visible = true
	main_box.visible = false
	settings_box.visible = true
	title.text = "НАСТРОЙКИ"

func _close() -> void:
	panel.visible = false
	dim.visible = false
	get_tree().paused = false
	GameState.save_game()
	closed.emit()

func _on(a: String) -> void:
	Sfx.play("click")
	match a:
		"resume":
			_close()
		"settings":
			main_box.visible = false
			settings_box.visible = true
			title.text = "НАСТРОЙКИ"
		"help":
			_close()
			help_requested.emit()
		"quit":
			quit_requested.emit()
