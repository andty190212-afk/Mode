extends CanvasLayer
class_name Hud
## Интерфейс: монеты, рюкзак, прогресс переезда, камешек, уведомления, кнопки.

signal button(action: String)

var root: Control
var coins_lbl: Label
var coins_shown := 0.0
var bag_bar: ProgressBar
var bag_lbl: Label
var tool_lbl: Label
var mountain_lbl: Label
var move_bar: ProgressBar
var move_lbl: Label
var pebble_lbl: Label
var combo_lbl: Label
var prompt_lbl: Label
var notify_box: VBoxContainer
var ach_box: VBoxContainer
var detector_panel: PanelContainer
var detector_bar: ProgressBar
var detector_lbl: Label
var scan_btn: Button
var det_btn: Button
var fps_lbl: Label
var help_panel: PanelContainer
var loading_panel: Control
var loading_lbl: Label
var bag_full_flash := 0.0

func _ready() -> void:
	layer = 5
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UiTheme.theme()
	add_child(root)
	_build()
	GameState.coins_changed.connect(func(_c): pass)
	GameState.notify.connect(show_notice)
	GameState.achievement_unlocked.connect(_on_achievement)

func _panel(parent: Control, color := UiTheme.BG, radius := 14) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiTheme.panel_box(color, radius))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(p)
	return p

func _build() -> void:
	# --- монеты (слева сверху)
	var cp := _panel(root)
	UiTheme.place(cp, 0, 0, 18, 16)
	var ch := HBoxContainer.new()
	ch.add_theme_constant_override("separation", 10)
	cp.add_child(ch)
	var coin := Panel.new()
	coin.custom_minimum_size = Vector2(30, 30)
	var cs := UiTheme.panel_box(UiTheme.ACCENT, 15)
	cs.border_color = Color8(200, 140, 30)
	cs.set_border_width_all(3)
	cs.shadow_size = 0
	coin.add_theme_stylebox_override("panel", cs)
	coin.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ch.add_child(coin)
	coins_lbl = UiTheme.lbl("0", 30, UiTheme.ACCENT, true)
	ch.add_child(coins_lbl)
	# --- гора и переезд (сверху по центру)
	var mp := _panel(root)
	UiTheme.place(mp, 0.5, 0, 0, 14)
	mp.custom_minimum_size = Vector2(520, 0)
	var mv := VBoxContainer.new()
	mv.add_theme_constant_override("separation", 4)
	mp.add_child(mv)
	mountain_lbl = UiTheme.lbl("Гора №1 · Зелёный холм", 20, UiTheme.TEXT, true)
	mountain_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mv.add_child(mountain_lbl)
	move_bar = ProgressBar.new()
	move_bar.custom_minimum_size = Vector2(480, 16)
	move_bar.show_percentage = false
	move_bar.max_value = 1.0
	var fill := UiTheme.panel_box(Color8(120, 200, 110), 8)
	fill.shadow_size = 0
	move_bar.add_theme_stylebox_override("fill", fill)
	mv.add_child(move_bar)
	move_lbl = UiTheme.lbl("", 15, UiTheme.MUTED)
	move_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mv.add_child(move_lbl)
	pebble_lbl = UiTheme.lbl("", 16, Color8(255, 225, 140))
	pebble_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mv.add_child(pebble_lbl)
	# --- рюкзак (снизу по центру)
	var bp := _panel(root)
	UiTheme.place(bp, 0.5, 1, 0, -18)
	bp.custom_minimum_size = Vector2(460, 0)
	var bv := VBoxContainer.new()
	bv.add_theme_constant_override("separation", 4)
	bp.add_child(bv)
	tool_lbl = UiTheme.lbl("", 16, UiTheme.MUTED)
	tool_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bv.add_child(tool_lbl)
	var bag_stack := Control.new()
	bag_stack.custom_minimum_size = Vector2(430, 30)
	bv.add_child(bag_stack)
	bag_bar = ProgressBar.new()
	bag_bar.show_percentage = false
	bag_bar.set_anchors_preset(Control.PRESET_FULL_RECT)
	bag_stack.add_child(bag_bar)
	bag_lbl = UiTheme.lbl("Рюкзак 0 / 12", 18, UiTheme.TEXT, true)
	bag_lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	bag_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bag_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	bag_lbl.add_theme_constant_override("outline_size", 6)
	bag_stack.add_child(bag_lbl)
	# --- подсказка взаимодействия
	prompt_lbl = UiTheme.lbl("", 22, Color8(255, 240, 200), true)
	prompt_lbl.add_theme_constant_override("outline_size", 8)
	prompt_lbl.custom_minimum_size = Vector2(700, 30)
	UiTheme.place(prompt_lbl, 0.5, 1, 0, -130)
	prompt_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(prompt_lbl)
	# --- комбо
	combo_lbl = UiTheme.lbl("", 26, Color8(255, 200, 90), true)
	combo_lbl.add_theme_constant_override("outline_size", 8)
	UiTheme.place(combo_lbl, 0.5, 0.5, 120, 60)
	root.add_child(combo_lbl)
	# --- уведомления
	notify_box = VBoxContainer.new()
	UiTheme.place(notify_box, 0.5, 0, 0, 160)
	notify_box.custom_minimum_size = Vector2(720, 0)
	notify_box.add_theme_constant_override("separation", 6)
	notify_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(notify_box)
	ach_box = VBoxContainer.new()
	UiTheme.place(ach_box, 1, 0, -18, 16)
	ach_box.custom_minimum_size = Vector2(320, 0)
	ach_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(ach_box)
	# --- кнопки справа
	var side := VBoxContainer.new()
	UiTheme.place(side, 1, 0.5, -18, 0)
	side.custom_minimum_size = Vector2(184, 0)
	side.add_theme_constant_override("separation", 8)
	root.add_child(side)
	for b in [["shop", "Магазин  [B]"], ["detector", "Искатель  [Q]"], ["scan", "Сканер  [E]"], ["help", "Помощь  [H]"], ["menu", "Меню  [Esc]"]]:
		var btn := Button.new()
		btn.text = b[1]
		btn.custom_minimum_size = Vector2(184, 44)
		btn.focus_mode = Control.FOCUS_NONE
		var action: String = b[0]
		btn.pressed.connect(func(): Sfx.play("click"); button.emit(action))
		side.add_child(btn)
		if action == "scan":
			scan_btn = btn
		elif action == "detector":
			det_btn = btn
	# --- камнеискатель
	detector_panel = _panel(root)
	UiTheme.place(detector_panel, 0, 0.5, 18, 0)
	detector_panel.custom_minimum_size = Vector2(240, 0)
	var dv := VBoxContainer.new()
	detector_panel.add_child(dv)
	detector_lbl = UiTheme.lbl("Камнеискатель", 16, UiTheme.TEXT, true)
	dv.add_child(detector_lbl)
	detector_bar = ProgressBar.new()
	detector_bar.custom_minimum_size = Vector2(216, 18)
	detector_bar.show_percentage = false
	detector_bar.max_value = 1.0
	dv.add_child(detector_bar)
	detector_panel.visible = false
	# --- клавиши (слева снизу)
	var keys := UiTheme.lbl("ЛКМ — копать · ПКМ — камера\nWASD — ходить · Пробел — прыжок\nF — подобрать · Q — искатель · E — сканер", 14, Color(1, 1, 1, 0.7))
	UiTheme.place(keys, 0, 1, 18, -10)
	keys.add_theme_constant_override("outline_size", 5)
	root.add_child(keys)
	fps_lbl = UiTheme.lbl("", 14, Color(1, 1, 1, 0.6))
	UiTheme.place(fps_lbl, 1, 1, -18, -10)
	root.add_child(fps_lbl)
	fps_lbl.visible = false
	_build_help()
	_build_loading()

func _build_help() -> void:
	help_panel = PanelContainer.new()
	help_panel.add_theme_stylebox_override("panel", UiTheme.panel_box(UiTheme.PANEL, 18))
	UiTheme.place(help_panel, 0.5, 0.5, 0, 0)
	help_panel.custom_minimum_size = Vector2(660, 0)
	root.add_child(help_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	help_panel.add_child(v)
	v.add_child(UiTheme.lbl("Перетащи гору по одному камешку", 28, UiTheme.ACCENT, true))
	var txt := """Копай гору — камни летят в рюкзак.
Полный рюкзак неси в переработчик (жёлтый круг у здания) — получишь монеты.
Всё сданное едет на стройку: так гора переезжает.
На монеты покупай инструменты и рюкзаки в магазине [B].

В горе спрятан ТОТ САМЫЙ камешек и куча подделок.
Включи камнеискатель [Q] — он пищит чаще, когда камешек рядом.
Откопай, подбери [F] и донеси в Зал славы.

Твёрдые руды колются только инструментом не слабее нужного.
Светящиеся трещины на склоне — бей по ним: воронка больше, камней больше.

ЛКМ (держать) — копать · ПКМ — вращать камеру · колесо — приблизить
WASD — ходить · Пробел — прыжок · E — сканер · Esc — меню
F11 — полный экран · F1 — консоль разработчика"""
	var l := UiTheme.lbl(txt, 17, UiTheme.TEXT)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(l)
	var ok := Button.new()
	ok.text = "Поехали!"
	ok.custom_minimum_size = Vector2(0, 46)
	ok.pressed.connect(func(): Sfx.play("click"); help_panel.visible = false)
	v.add_child(ok)
	help_panel.visible = false

func _build_loading() -> void:
	loading_panel = ColorRect.new()
	loading_panel.color = Color(0.09, 0.11, 0.14)
	loading_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(loading_panel)
	var v := VBoxContainer.new()
	UiTheme.place(v, 0.5, 0.5, 0, 0)
	v.custom_minimum_size = Vector2(600, 0)
	loading_panel.add_child(v)
	var t := UiTheme.lbl("ПЕРЕТАЩИ ГОРУ", 46, UiTheme.ACCENT, true)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var t2 := UiTheme.lbl("по одному камешку", 22, UiTheme.MUTED)
	t2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t2)
	loading_lbl = UiTheme.lbl("Гора вырастает...", 18, UiTheme.TEXT)
	loading_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(loading_lbl)

func hide_loading() -> void:
	var tw := create_tween()
	tw.tween_property(loading_panel, "modulate:a", 0.0, 0.8)
	tw.tween_callback(func(): loading_panel.visible = false)

func toggle_help() -> void:
	help_panel.visible = not help_panel.visible

func any_window_open() -> bool:
	return help_panel.visible

# ----------------------------------------------------------------------
func show_notice(text: String, color := Color.WHITE) -> void:
	for old in notify_box.get_children():
		if old.has_meta("text") and old.get_meta("text") == text and old.modulate.a > 0.3:
			return
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiTheme.panel_box(Color(0.06, 0.07, 0.09, 0.82), 12))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := UiTheme.lbl(text, 19, color, true)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	p.add_child(l)
	p.set_meta("text", text)
	notify_box.add_child(p)
	while notify_box.get_child_count() > 4:
		var old := notify_box.get_child(0)
		notify_box.remove_child(old)
		old.queue_free()
	p.modulate.a = 0.0
	var tw := p.create_tween()
	tw.tween_property(p, "modulate:a", 1.0, 0.2)
	tw.tween_interval(3.8)
	tw.tween_property(p, "modulate:a", 0.0, 0.6)
	tw.tween_callback(p.queue_free)

func _on_achievement(_id: String, title: String) -> void:
	var p := PanelContainer.new()
	var sb := UiTheme.panel_box(Color(0.1, 0.12, 0.16, 0.95), 12, 2, UiTheme.ACCENT)
	p.add_theme_stylebox_override("panel", sb)
	var v := VBoxContainer.new()
	p.add_child(v)
	v.add_child(UiTheme.lbl("Достижение!", 14, UiTheme.ACCENT, true))
	v.add_child(UiTheme.lbl(title, 20, UiTheme.TEXT, true))
	ach_box.add_child(p)
	Sfx.play("buy", null, -4.0, 1.25)
	var tw := p.create_tween()
	tw.tween_interval(4.0)
	tw.tween_property(p, "modulate:a", 0.0, 0.6)
	tw.tween_callback(p.queue_free)

func flash_bag_full() -> void:
	bag_full_flash = 1.0

## Обновление каждый кадр (данные приносит Main)
func update_hud(delta: float, info: Dictionary) -> void:
	var c := GameState.coins()
	coins_shown = lerpf(coins_shown, c, 1.0 - exp(-delta * 10.0))
	if absf(coins_shown - c) < 1.0:
		coins_shown = c
	coins_lbl.text = Config.fmt(coins_shown) if coins_shown >= 10000 else str(int(round(coins_shown)))
	var cap := GameState.capacity()
	var cnt := GameState.bag_count()
	bag_bar.max_value = cap
	bag_bar.value = cnt
	bag_lbl.text = "Рюкзак  %s / %s" % [Config.fmt(floor(cnt)), Config.fmt(cap)]
	var full := cnt >= cap - 0.001
	var fill_col := Color8(230, 90, 70) if full else UiTheme.ACCENT
	bag_full_flash = maxf(bag_full_flash - delta * 1.5, 0.0)
	if bag_full_flash > 0.0:
		fill_col = fill_col.lerp(Color.WHITE, absf(sin(bag_full_flash * 12.0)) * 0.6)
	var sb: StyleBoxFlat = bag_bar.get_theme_stylebox("fill").duplicate()
	sb.bg_color = fill_col
	bag_bar.add_theme_stylebox_override("fill", sb)
	tool_lbl.text = "%s · %s" % [GameState.tool()["name"], Config.bag_def(GameState.data["bag_tier"])["name"]]
	mountain_lbl.text = "Гора №%d · %s" % [info.get("number", 1), info.get("biome", "")]
	var goal: float = info.get("goal", 0.3)
	move_bar.value = info.get("move", 0.0)
	move_lbl.text = "Перенесено на стройку: %d%%  ·  нужно %d%% горы, чтобы снять щит Сердца" % [int(info.get("move", 0.0) * 100.0), int(goal * 100.0)]
	var ps: String = info.get("pebble", "none")
	match ps:
		"hidden": pebble_lbl.text = "ТОТ САМЫЙ камешек спрятан в горе · включи искатель [Q]"
		"out": pebble_lbl.text = "Камешек откопан! Найди луч света и нажми F"
		"carried": pebble_lbl.text = "Неси камешек в Зал славы (по золотой стрелке)"
		"delivered": pebble_lbl.text = "Камешек этой горы — в Зале славы"
		_: pebble_lbl.text = ""
	var combo: int = info.get("combo", 0)
	combo_lbl.text = "Комбо ×%.2f" % (1.0 + minf(combo, Config.combo["max"]) * Config.combo["bonus_per_hit"]) if combo >= 5 else ""
	prompt_lbl.text = info.get("prompt", "")
	detector_panel.visible = info.get("detector_on", false)
	if detector_panel.visible:
		detector_bar.value = info.get("signal", 0.0)
		var real: bool = info.get("signal_real", false)
		var dsb: StyleBoxFlat = detector_bar.get_theme_stylebox("fill").duplicate()
		dsb.bg_color = Color8(255, 80, 80) if real else Color8(110, 200, 255)
		detector_bar.add_theme_stylebox_override("fill", dsb)
		detector_lbl.text = "%s · сигнал %d%%" % [info.get("detector_name", ""), int(info.get("signal", 0.0) * 100.0)]
	var cd: float = info.get("scan_cd", 0.0)
	scan_btn.text = "Сканер  %dс" % int(ceil(cd)) if cd > 0.0 else "Сканер  [E]"
	det_btn.text = "Искатель: вкл" if info.get("detector_on", false) else "Искатель  [Q]"
	if fps_lbl.visible:
		fps_lbl.text = "FPS %d" % Engine.get_frames_per_second()
