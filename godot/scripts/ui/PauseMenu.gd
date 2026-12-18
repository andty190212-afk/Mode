extends CanvasLayer
class_name PauseMenu
## Меню (Esc): продолжить, настройки, сохранить и выйти.

signal quit_requested
signal quality_changed(q: int)

var panel: PanelContainer
var settings_box: VBoxContainer
var main_box: VBoxContainer

func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UiTheme.theme()
	add_child(root)
	panel = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiTheme.panel_box(Color(0.1, 0.12, 0.15, 0.97), 20))
	panel.custom_minimum_size = Vector2(520, 0)
	UiTheme.place(panel, 0.5, 0.5, 0, 0)
	root.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	panel.add_child(v)
	var title := UiTheme.lbl("Пауза", 32, UiTheme.ACCENT, true)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	main_box = VBoxContainer.new()
	main_box.add_theme_constant_override("separation", 10)
	v.add_child(main_box)
	for b in [["Продолжить", "resume"], ["Настройки", "settings"], ["Сохранить и выйти", "quit"]]:
		var btn := Button.new()
		btn.text = b[0]
		btn.custom_minimum_size = Vector2(0, 52)
		btn.focus_mode = Control.FOCUS_NONE
		var a: String = b[1]
		btn.pressed.connect(func(): _on(a))
		main_box.add_child(btn)
	settings_box = VBoxContainer.new()
	settings_box.add_theme_constant_override("separation", 8)
	v.add_child(settings_box)
	_slider("Общая громкость", "master_volume", 0.0, 1.0)
	_slider("Музыка", "music_volume", 0.0, 1.0)
	_slider("Звуки", "sfx_volume", 0.0, 1.0)
	_slider("Чувствительность мыши", "mouse_sens", 0.2, 3.0)
	var qh := HBoxContainer.new()
	settings_box.add_child(qh)
	var ql := UiTheme.lbl("Графика", 18)
	ql.custom_minimum_size = Vector2(230, 0)
	qh.add_child(ql)
	var opt := OptionButton.new()
	opt.focus_mode = Control.FOCUS_NONE
	for q in ["Низкая", "Средняя", "Высокая"]:
		opt.add_item(q)
	opt.selected = int(GameState.setting("quality"))
	opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	opt.item_selected.connect(func(i): GameState.set_setting("quality", i); quality_changed.emit(i))
	qh.add_child(opt)
	var fs := CheckBox.new()
	fs.text = "Полный экран (F11)"
	fs.button_pressed = bool(GameState.setting("fullscreen"))
	fs.focus_mode = Control.FOCUS_NONE
	fs.toggled.connect(func(on): GameState.set_setting("fullscreen", on); apply_fullscreen())
	settings_box.add_child(fs)
	var inv := CheckBox.new()
	inv.text = "Инвертировать камеру по вертикали"
	inv.button_pressed = bool(GameState.setting("invert_y"))
	inv.focus_mode = Control.FOCUS_NONE
	inv.toggled.connect(func(on): GameState.set_setting("invert_y", on))
	settings_box.add_child(inv)
	var back := Button.new()
	back.text = "Назад"
	back.custom_minimum_size = Vector2(0, 46)
	back.focus_mode = Control.FOCUS_NONE
	back.pressed.connect(func(): Sfx.play("click"); settings_box.visible = false; main_box.visible = true; GameState.save_game())
	settings_box.add_child(back)
	var ver := UiTheme.lbl("Версия %s · сохранения: %s" % [Config.VERSION, ProjectSettings.globalize_path("user://")], 12, UiTheme.MUTED)
	ver.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	v.add_child(ver)
	settings_box.visible = false
	panel.visible = false

func _slider(text: String, key: String, lo: float, hi: float) -> void:
	var h := HBoxContainer.new()
	settings_box.add_child(h)
	var l := UiTheme.lbl(text, 18)
	l.custom_minimum_size = Vector2(230, 0)
	h.add_child(l)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = 0.01
	s.value = float(GameState.setting(key))
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.focus_mode = Control.FOCUS_NONE
	s.value_changed.connect(func(val): GameState.set_setting(key, val); Sfx.apply_volumes())
	h.add_child(s)

func apply_fullscreen() -> void:
	if DisplayServer.get_name() == "headless":
		return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if GameState.setting("fullscreen") else DisplayServer.WINDOW_MODE_WINDOWED)

func is_open() -> bool:
	return panel.visible

func toggle() -> void:
	panel.visible = not panel.visible
	settings_box.visible = false
	main_box.visible = true
	get_tree().paused = panel.visible
	Sfx.play("click")

func _on(a: String) -> void:
	Sfx.play("click")
	match a:
		"resume":
			toggle()
		"settings":
			main_box.visible = false
			settings_box.visible = true
		"quit":
			quit_requested.emit()
