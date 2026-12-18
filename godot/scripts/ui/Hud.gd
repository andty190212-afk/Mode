extends CanvasLayer
class_name Hud
## Интерфейс в игре: монеты, компас, гора и переезд, прицел, инструмент и рюкзак, подсказки, уведомления.

signal button(action: String)

var root: Control
var coins_lbl: Label
var coins_shown := 0.0
var coins_last := -1.0
var coin_pop: Label
var bag_bar: ProgressBar
var bag_lbl: Label
var bag_icon_slot: Control
var tool_name_lbl: Label
var tool_sub_lbl: Label
var tool_icon: TextureRect
var mountain_lbl: Label
var move_bar: ProgressBar
var move_pct: Label
var move_lbl: Label
var pebble_chip: PanelContainer
var pebble_lbl: Label
var combo_lbl: Label
var prompt_box: HBoxContainer
var prompt_key: PanelContainer
var prompt_lbl: Label
var notify_box: VBoxContainer
var ach_box: VBoxContainer
var detector_panel: PanelContainer
var detector_bar: ProgressBar
var detector_lbl: Label
var scan_lbl: Label
var fps_lbl: Label
var help_panel: PanelContainer
var loading_panel: Control
var loading_lbl: Label
var crosshair: Control
var compass: Control
var hints: VBoxContainer
var bag_full_flash := 0.0
var aim_color := Color(1, 1, 1, 0.9)
var aim_active := false
var hit_pulse := 0.0
var yaw := 0.0
var player_pos := Vector3.ZERO
var markers: Array = []      # [{pos, label, color}]
var tool_icon_key := ""

func _ready() -> void:
	layer = 5
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UiTheme.theme()
	add_child(root)
	_build()
	GameState.notify.connect(show_notice)
	GameState.achievement_unlocked.connect(_on_achievement)

func _glass(parent: Control, radius := 16, alpha := 0.82) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiTheme.glass(radius, alpha))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(p)
	return p

func _bar(h: float, fill: Color) -> ProgressBar:
	var b := ProgressBar.new()
	b.custom_minimum_size = Vector2(0, h)
	b.show_percentage = false
	b.max_value = 1.0
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var f := UiTheme.panel_box(fill, int(h * 0.5))
	f.shadow_size = 0
	f.content_margin_top = 0
	f.content_margin_bottom = 0
	b.add_theme_stylebox_override("fill", f)
	var bg := UiTheme.panel_box(Color(1, 1, 1, 0.1), int(h * 0.5))
	bg.shadow_size = 0
	bg.content_margin_top = 0
	bg.content_margin_bottom = 0
	b.add_theme_stylebox_override("background", bg)
	return b

func _build() -> void:
	# --- монеты (слева сверху)
	var cp := _glass(root, 18)
	UiTheme.place(cp, 0, 0, 20, 18)
	var ch := HBoxContainer.new()
	ch.add_theme_constant_override("separation", 10)
	cp.add_child(ch)
	ch.add_child(UiTheme.coin_icon(32))
	coins_lbl = UiTheme.lbl("0", 30, UiTheme.ACCENT, true)
	ch.add_child(coins_lbl)
	coin_pop = UiTheme.lbl("", 22, Color8(255, 236, 150), true)
	coin_pop.add_theme_constant_override("outline_size", 6)
	UiTheme.place(coin_pop, 0, 0, 30, 78)
	coin_pop.modulate.a = 0.0
	root.add_child(coin_pop)
	# --- компас (сверху по центру)
	compass = Control.new()
	compass.custom_minimum_size = Vector2(620, 46)
	UiTheme.place(compass, 0.5, 0, 0, 16)
	compass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	compass.draw.connect(_draw_compass)
	root.add_child(compass)
	# --- гора и переезд (справа сверху)
	var mp := _glass(root, 18)
	UiTheme.place(mp, 1, 0, -20, 18)
	mp.custom_minimum_size = Vector2(360, 0)
	var mv := VBoxContainer.new()
	mv.add_theme_constant_override("separation", 6)
	mp.add_child(mv)
	var mh := HBoxContainer.new()
	mv.add_child(mh)
	mountain_lbl = UiTheme.lbl("ГОРА №1", 17, UiTheme.TEXT, true)
	mountain_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mh.add_child(mountain_lbl)
	move_pct = UiTheme.lbl("0%", 17, Color8(140, 225, 130), true)
	mh.add_child(move_pct)
	move_bar = _bar(10, Color8(110, 205, 110))
	mv.add_child(move_bar)
	move_lbl = UiTheme.lbl("", 13, UiTheme.MUTED)
	move_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	move_lbl.custom_minimum_size = Vector2(330, 0)
	mv.add_child(move_lbl)
	pebble_chip = PanelContainer.new()
	var pcs := UiTheme.panel_box(Color(1.0, 0.82, 0.35, 0.14), 10, 1, Color(1.0, 0.82, 0.35, 0.4))
	pcs.content_margin_top = 5
	pcs.content_margin_bottom = 5
	pcs.content_margin_left = 10
	pcs.shadow_size = 0
	pebble_chip.add_theme_stylebox_override("panel", pcs)
	pebble_chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mv.add_child(pebble_chip)
	pebble_lbl = UiTheme.lbl("", 14, Color8(255, 226, 150), true)
	pebble_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pebble_lbl.custom_minimum_size = Vector2(320, 0)
	pebble_chip.add_child(pebble_lbl)
	# --- прицел
	crosshair = Control.new()
	crosshair.custom_minimum_size = Vector2(60, 60)
	UiTheme.place(crosshair, 0.5, 0.5, 0, 0)
	crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	crosshair.draw.connect(_draw_crosshair)
	root.add_child(crosshair)
	# --- комбо (справа от прицела)
	combo_lbl = UiTheme.lbl("", 26, Color8(255, 200, 90), true)
	combo_lbl.add_theme_constant_override("outline_size", 8)
	UiTheme.place(combo_lbl, 0.5, 0.5, 60, -14)
	combo_lbl.grow_horizontal = Control.GROW_DIRECTION_END
	root.add_child(combo_lbl)
	# --- искатель (под прицелом)
	detector_panel = _glass(root, 12, 0.6)
	UiTheme.place(detector_panel, 0.5, 0.5, 0, 78)
	detector_panel.custom_minimum_size = Vector2(260, 0)
	var dv := VBoxContainer.new()
	dv.add_theme_constant_override("separation", 4)
	detector_panel.add_child(dv)
	detector_lbl = UiTheme.lbl("Камнеискатель", 14, UiTheme.TEXT, true)
	detector_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dv.add_child(detector_lbl)
	detector_bar = _bar(8, UiTheme.INFO)
	dv.add_child(detector_bar)
	detector_panel.visible = false
	# --- подсказка действия
	prompt_box = HBoxContainer.new()
	prompt_box.add_theme_constant_override("separation", 10)
	prompt_box.alignment = BoxContainer.ALIGNMENT_CENTER
	prompt_box.custom_minimum_size = Vector2(700, 36)
	UiTheme.place(prompt_box, 0.5, 1, 0, -150)
	prompt_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(prompt_box)
	prompt_key = UiTheme.keycap("F", 18)
	prompt_box.add_child(prompt_key)
	prompt_lbl = UiTheme.lbl("", 21, Color8(255, 244, 214), true)
	prompt_lbl.add_theme_constant_override("outline_size", 7)
	prompt_box.add_child(prompt_lbl)
	prompt_box.visible = false
	# --- инструмент и рюкзак (снизу по центру)
	var hb := _glass(root, 18)
	UiTheme.place(hb, 0.5, 1, 0, -20)
	var hh := HBoxContainer.new()
	hh.add_theme_constant_override("separation", 16)
	hb.add_child(hh)
	var slot := PanelContainer.new()
	var ss := UiTheme.panel_box(Color(1, 1, 1, 0.07), 12, 1, Color(1, 0.8, 0.3, 0.55))
	ss.content_margin_left = 4
	ss.content_margin_right = 4
	ss.content_margin_top = 4
	ss.content_margin_bottom = 4
	ss.shadow_size = 0
	slot.add_theme_stylebox_override("panel", ss)
	slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hh.add_child(slot)
	tool_icon = TextureRect.new()
	tool_icon.custom_minimum_size = Vector2(62, 62)
	tool_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tool_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tool_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.add_child(tool_icon)
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 2)
	tv.custom_minimum_size = Vector2(190, 0)
	tv.alignment = BoxContainer.ALIGNMENT_CENTER
	hh.add_child(tv)
	tool_name_lbl = UiTheme.lbl("Голые руки", 19, UiTheme.TEXT, true)
	tv.add_child(tool_name_lbl)
	tool_sub_lbl = UiTheme.lbl("", 13, UiTheme.MUTED)
	tv.add_child(tool_sub_lbl)
	var sep := ColorRect.new()
	sep.color = UiTheme.LINE
	sep.custom_minimum_size = Vector2(1, 56)
	sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hh.add_child(sep)
	var bv := VBoxContainer.new()
	bv.add_theme_constant_override("separation", 6)
	bv.alignment = BoxContainer.ALIGNMENT_CENTER
	hh.add_child(bv)
	var bh := HBoxContainer.new()
	bh.add_theme_constant_override("separation", 8)
	bv.add_child(bh)
	bag_icon_slot = UiTheme.bag_icon(24)
	bh.add_child(bag_icon_slot)
	bag_lbl = UiTheme.lbl("Рюкзак 0 / 12", 17, UiTheme.TEXT, true)
	bh.add_child(bag_lbl)
	bag_bar = _bar(14, UiTheme.ACCENT)
	bag_bar.custom_minimum_size = Vector2(300, 14)
	bv.add_child(bag_bar)
	# --- уведомления (слева, под монетами)
	notify_box = VBoxContainer.new()
	UiTheme.place(notify_box, 0, 0, 20, 96)
	notify_box.custom_minimum_size = Vector2(420, 0)
	notify_box.add_theme_constant_override("separation", 8)
	notify_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(notify_box)
	ach_box = VBoxContainer.new()
	UiTheme.place(ach_box, 0.5, 0, 0, 84)
	ach_box.custom_minimum_size = Vector2(380, 0)
	ach_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(ach_box)
	# --- клавиши (слева снизу)
	hints = VBoxContainer.new()
	hints.add_theme_constant_override("separation", 6)
	UiTheme.place(hints, 0, 1, 20, -20)
	hints.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(hints)
	for k in [["B", "Лавка"], ["Q", "Искатель"], ["E", "Сканер"], ["F", "Фонарик"], ["T", "Домой"], ["C", "Стройка"], ["Ctrl", "Присесть"], ["V", "Вид"], ["H", "Помощь"]]:
		var row := UiTheme.key_hint(k[0], k[1], 15)
		hints.add_child(row)
		if k[0] == "E":
			scan_lbl = row.get_child(1)
	fps_lbl = UiTheme.lbl("", 14, Color(1, 1, 1, 0.6))
	UiTheme.place(fps_lbl, 1, 1, -20, -12)
	root.add_child(fps_lbl)
	fps_lbl.visible = false
	_build_help()
	_build_loading()

# ----------------------------------------------------------------------
# Прицел и компас
# ----------------------------------------------------------------------
func _draw_crosshair() -> void:
	var c := crosshair.size * 0.5
	var col := aim_color if aim_active else Color(1, 1, 1, 0.75)
	var gap := 6.0 + hit_pulse * 7.0
	var ln := 7.0
	var sh := Color(0, 0, 0, 0.45)
	for d in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
		crosshair.draw_line(c + d * gap + Vector2(1, 1), c + d * (gap + ln) + Vector2(1, 1), sh, 3.0, true)
		crosshair.draw_line(c + d * gap, c + d * (gap + ln), col, 2.0, true)
	crosshair.draw_circle(c, 2.6, sh)
	crosshair.draw_circle(c, 1.8, col)
	if aim_active:
		crosshair.draw_arc(c, 19.0 + hit_pulse * 4.0, 0, TAU, 40, Color(col, 0.35 + hit_pulse * 0.4), 1.5, true)

func _draw_compass() -> void:
	var w := compass.size.x
	var h := compass.size.y
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.06, 0.07, 0.1, 0.55)
	bg.set_corner_radius_all(14)
	bg.border_color = UiTheme.LINE
	bg.set_border_width_all(1)
	bg.anti_aliasing = true
	compass.draw_style_box(bg, Rect2(0, 6, w, h - 12))
	var span := deg_to_rad(150.0)   # сколько градусов помещается
	var font := UiTheme.font_bold()
	var mid := w * 0.5
	# деления каждые 15°
	for i in 24:
		var ang := i * TAU / 24.0
		var rel := wrapf(ang - yaw, -PI, PI)
		if absf(rel) > span * 0.5:
			continue
		var x := mid - rel / span * w
		var fade := 1.0 - absf(rel) / (span * 0.5)
		if i % 6 == 0:
			var t: String = ["С", "З", "Ю", "В"][i / 6]
			var col := UiTheme.ACCENT if i == 0 else UiTheme.TEXT
			compass.draw_string(font, Vector2(x - 7, h * 0.5 + 7), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(col, fade))
		else:
			compass.draw_line(Vector2(x, h * 0.5 - 4), Vector2(x, h * 0.5 + 4), Color(1, 1, 1, 0.35 * fade), 1.5)
	# метки мест
	for m in markers:
		var d: Vector3 = m["pos"] - player_pos
		if Vector2(d.x, d.z).length() < 4.0:
			continue
		var ang := atan2(-d.x, -d.z)
		var rel := wrapf(ang - yaw, -PI, PI)
		var clamped := clampf(rel, -span * 0.5, span * 0.5)
		var x := mid - clamped / span * w
		var col: Color = m["color"]
		var pts := PackedVector2Array([Vector2(x, h - 6), Vector2(x - 6, h + 3), Vector2(x + 6, h + 3)])
		compass.draw_colored_polygon(pts, col)
		compass.draw_circle(Vector2(x, 6), 4.5, col)
		if absf(rel) < span * 0.12:
			var label: String = m["label"]
			var dist := int(Vector2(d.x, d.z).length())
			var txt := "%s · %d м" % [label, dist]
			var tw := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
			compass.draw_string(font, Vector2(x - tw * 0.5 + 1, h + 21), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0, 0, 0, 0.6))
			compass.draw_string(font, Vector2(x - tw * 0.5, h + 20), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, col.lightened(0.3))
	# центр
	compass.draw_line(Vector2(mid, 2), Vector2(mid, 12), UiTheme.ACCENT, 2.0)

func pulse_hit() -> void:
	hit_pulse = 1.0

# ----------------------------------------------------------------------
func _build_help() -> void:
	help_panel = PanelContainer.new()
	help_panel.add_theme_stylebox_override("panel", UiTheme.panel_box(UiTheme.PANEL, 22, 1))
	UiTheme.place(help_panel, 0.5, 0.5, 0, 0)
	help_panel.custom_minimum_size = Vector2(860, 0)
	root.add_child(help_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	help_panel.add_child(v)
	var t := UiTheme.lbl("Как играть", 32, UiTheme.ACCENT, true)
	v.add_child(t)
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 26)
	v.add_child(cols)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 10)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(left)
	for step in [
		["1", "Копай гору", "Зажми левую кнопку мыши и смотри на склон. Камни сами летят в рюкзак."],
		["2", "Сдавай камни", "Полный рюкзак неси к переработчику (жёлтый круг у здания) — получишь монеты."],
		["3", "Покупай", "В лавке [B] — инструменты мощнее и рюкзаки больше. Гора уезжает на стройку."],
		["4", "Найди ТОТ САМЫЙ камешек", "Искатель [Q] пищит чаще, когда он близко. Откопай, подбери [F] и донеси в Зал славы."],
	]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		left.add_child(row)
		var num := PanelContainer.new()
		var ns := UiTheme.panel_box(UiTheme.ACCENT, 16)
		ns.content_margin_left = 11
		ns.content_margin_right = 11
		ns.content_margin_top = 3
		ns.content_margin_bottom = 3
		ns.shadow_size = 0
		num.add_theme_stylebox_override("panel", ns)
		num.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		num.add_child(UiTheme.lbl(step[0], 18, Color(0.15, 0.1, 0.03), true))
		row.add_child(num)
		var tx := VBoxContainer.new()
		tx.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tx.add_theme_constant_override("separation", 0)
		row.add_child(tx)
		tx.add_child(UiTheme.lbl(step[1], 19, UiTheme.TEXT, true))
		var d := UiTheme.lbl(step[2], 15, UiTheme.MUTED)
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		d.custom_minimum_size = Vector2(430, 0)
		tx.add_child(d)
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 7)
	right.custom_minimum_size = Vector2(300, 0)
	cols.add_child(right)
	right.add_child(UiTheme.lbl("Управление", 19, UiTheme.TEXT, true))
	for k in [["ЛКМ", "копать (держать)"], ["Мышь", "смотреть"], ["WASD", "ходить"], ["Пробел", "прыжок"], ["Ctrl", "присесть"], ["F", "подобрать / фонарик"], ["T", "телепорт домой"], ["C", "стройка конвейера (1–4, R, X)"], ["B", "лавка"], ["Q", "искатель"], ["E", "сканер руд"], ["V", "вид: 1-е / 3-е лицо"], ["Esc", "меню и настройки"], ["F11", "полный экран"]]:
		right.add_child(UiTheme.key_hint(k[0], k[1], 15))
	var tip := UiTheme.lbl("Твёрдые руды колются только инструментом не слабее нужного. Светящиеся трещины на склоне — бей по ним: воронка больше!", 14, UiTheme.MUTED)
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(tip)
	var ok := UiTheme.button("Поехали!", 52, 21)
	UiTheme.primary(ok)
	ok.pressed.connect(func(): Sfx.play("click"); help_panel.visible = false)
	v.add_child(ok)
	help_panel.visible = false

func _build_loading() -> void:
	loading_panel = Control.new()
	loading_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	loading_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(loading_panel)
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.07, 0.09, 0.13)
	loading_panel.add_child(bg)
	# силуэт гор
	var hills := Control.new()
	hills.set_anchors_preset(Control.PRESET_FULL_RECT)
	hills.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hills.draw.connect(func():
		var s := hills.size
		for layer_i in 3:
			var pts := PackedVector2Array()
			var base := s.y * (0.62 + layer_i * 0.09)
			pts.append(Vector2(0, s.y))
			var n := 9
			for i in n + 1:
				var x := s.x * i / n
				var hgt := sin(i * 1.7 + layer_i * 2.3) * 0.5 + 0.5
				pts.append(Vector2(x, base - hgt * s.y * (0.16 - layer_i * 0.035)))
			pts.append(Vector2(s.x, s.y))
			hills.draw_colored_polygon(pts, Color(0.12 + layer_i * 0.03, 0.15 + layer_i * 0.035, 0.2 + layer_i * 0.03))
	)
	loading_panel.add_child(hills)
	var v := VBoxContainer.new()
	UiTheme.place(v, 0.5, 0.3, 0, 0)
	v.custom_minimum_size = Vector2(700, 0)
	loading_panel.add_child(v)
	var t := UiTheme.lbl("ПЕРЕТАЩИ ГОРУ", 64, UiTheme.ACCENT, true)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var t2 := UiTheme.lbl("по одному камешку", 24, UiTheme.MUTED)
	t2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t2)
	loading_lbl = UiTheme.lbl("Гора вырастает…", 18, UiTheme.TEXT)
	loading_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	loading_lbl.custom_minimum_size = Vector2(400, 0)
	UiTheme.place(loading_lbl, 0.5, 1, 0, -50)
	loading_panel.add_child(loading_lbl)

func hide_loading() -> void:
	var tw := create_tween()
	tw.tween_property(loading_panel, "modulate:a", 0.0, 0.8)
	tw.tween_callback(func(): loading_panel.visible = false)

func toggle_help() -> void:
	help_panel.visible = not help_panel.visible
	Sfx.play("click")

func any_window_open() -> bool:
	return help_panel.visible

## Спрятать игровой интерфейс (для главного меню)
func set_game_visible(on: bool) -> void:
	for c in root.get_children():
		if c != loading_panel and c != help_panel:
			c.visible = on
	if on:
		detector_panel.visible = false
		prompt_box.visible = false
		fps_lbl.visible = false

# ----------------------------------------------------------------------
func show_notice(text: String, color := Color.WHITE) -> void:
	for old in notify_box.get_children():
		if old.has_meta("text") and old.get_meta("text") == text and old.modulate.a > 0.3:
			return
	var p := PanelContainer.new()
	var sb := UiTheme.glass(12, 0.78)
	sb.border_width_left = 4
	sb.border_color = Color(color, 0.95)
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := UiTheme.lbl(text, 17, color.lerp(Color.WHITE, 0.35), true)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(380, 0)
	p.add_child(l)
	p.set_meta("text", text)
	notify_box.add_child(p)
	while notify_box.get_child_count() > 4:
		var old := notify_box.get_child(0)
		notify_box.remove_child(old)
		old.queue_free()
	p.modulate.a = 0.0
	var tw := p.create_tween()
	tw.tween_property(p, "modulate:a", 1.0, 0.18)
	tw.tween_interval(4.0)
	tw.tween_property(p, "modulate:a", 0.0, 0.6)
	tw.tween_callback(p.queue_free)

func _on_achievement(_id: String, title: String) -> void:
	var p := PanelContainer.new()
	var sb := UiTheme.panel_box(Color(0.1, 0.1, 0.12, 0.92), 16, 2, UiTheme.ACCENT)
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	p.add_child(h)
	var star := Control.new()
	star.custom_minimum_size = Vector2(40, 40)
	star.draw.connect(func():
		var pts := PackedVector2Array()
		for i in 10:
			var r := 19.0 if i % 2 == 0 else 8.5
			var a := -PI / 2 + i * PI / 5
			pts.append(Vector2(20, 20) + Vector2(cos(a), sin(a)) * r)
		star.draw_colored_polygon(pts, UiTheme.ACCENT)
	)
	h.add_child(star)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	h.add_child(v)
	v.add_child(UiTheme.lbl("ДОСТИЖЕНИЕ", 13, UiTheme.ACCENT, true))
	v.add_child(UiTheme.lbl(title, 21, UiTheme.TEXT, true))
	ach_box.add_child(p)
	Sfx.play("buy", null, -4.0, 1.25)
	var tw := p.create_tween()
	tw.tween_interval(4.2)
	tw.tween_property(p, "modulate:a", 0.0, 0.6)
	tw.tween_callback(p.queue_free)

func flash_bag_full() -> void:
	bag_full_flash = 1.0

func set_prompt(key: String, text: String) -> void:
	if text == "":
		prompt_box.visible = false
		return
	prompt_box.visible = true
	prompt_key.visible = key != ""
	(prompt_key.get_child(0) as Label).text = key
	prompt_lbl.text = text

## Обновление каждый кадр (данные приносит Main)
func update_hud(delta: float, info: Dictionary) -> void:
	var c := GameState.coins()
	if coins_last >= 0.0 and c > coins_last + 0.5:
		coin_pop.text = "+%s" % Config.fmt(c - coins_last)
		coin_pop.modulate.a = 1.0
		coin_pop.position.y = 70
	coins_last = c
	coin_pop.modulate.a = maxf(coin_pop.modulate.a - delta * 0.6, 0.0)
	coin_pop.position.y -= delta * 10.0
	coins_shown = lerpf(coins_shown, c, 1.0 - exp(-delta * 10.0))
	if absf(coins_shown - c) < 1.0:
		coins_shown = c
	coins_lbl.text = Config.fmt(coins_shown) if coins_shown >= 10000 else str(int(round(coins_shown)))
	var cap := GameState.capacity()
	var cnt := GameState.bag_count()
	bag_bar.max_value = cap
	bag_bar.value = cnt
	var bag_def := Config.bag_def(GameState.data["bag_tier"])
	bag_lbl.text = "%s   %s / %s" % [bag_def["name"], Config.fmt(floor(cnt)), Config.fmt(cap)]
	var full := cnt >= cap - 0.001
	var fill_col := Color8(235, 95, 75) if full else UiTheme.ACCENT
	bag_full_flash = maxf(bag_full_flash - delta * 1.5, 0.0)
	if bag_full_flash > 0.0:
		fill_col = fill_col.lerp(Color.WHITE, absf(sin(bag_full_flash * 12.0)) * 0.6)
	var sb: StyleBoxFlat = bag_bar.get_theme_stylebox("fill")
	sb.bg_color = fill_col
	var tool := GameState.tool()
	tool_name_lbl.text = tool["name"]
	var tier: int = GameState.data["tool_tier"]
	var dpf := Config.dig_profile(tier)
	tool_sub_lbl.text = "%.1f×%.1f · %s" % [dpf["w"], dpf["d"], Config.dig_reach_text(tier)]
	var key := "tool%d" % GameState.data["tool_tier"]
	if key != tool_icon_key:
		var tex := IconFactory.get_icon(key)
		if tex:
			tool_icon.texture = tex
			tool_icon_key = key
	mountain_lbl.text = "ГОРА №%d · %s" % [info.get("number", 1), str(info.get("biome", "")).to_upper()]
	var goal: float = info.get("goal", 0.3)
	var mvp: float = info.get("move", 0.0)
	var msb: StyleBoxFlat = move_bar.get_theme_stylebox("fill")
	if info.get("finale", false):
		move_bar.value = 0.0
		move_pct.text = ""
		move_lbl.text = "Сердце разбито! Гора переезжает…"
	elif info.get("heart_open", false):
		var hf: float = info.get("heart_frac", 1.0)
		move_bar.value = hf
		msb.bg_color = Color8(240, 80, 110)
		move_pct.text = "Сердце %d%%" % int(ceil(hf * 100.0))
		move_pct.add_theme_color_override("font_color", Color8(255, 120, 150))
		move_lbl.text = "Щит снят! Иди по светящемуся туннелю (метка «Сердце» на компасе) и разбей Сердце горы — получишь награду и новую гору"
	else:
		move_bar.value = mvp
		msb.bg_color = Color8(110, 205, 110)
		move_pct.text = "%d%%" % int(mvp * 100.0)
		move_pct.add_theme_color_override("font_color", Color8(140, 225, 130))
		move_lbl.text = "Перенеси %d%% горы на стройку, чтобы снять щит Сердца" % int(goal * 100.0)
	var ps: String = info.get("pebble", "none")
	match ps:
		"hidden": pebble_lbl.text = "ТОТ САМЫЙ камешек спрятан в горе — включи искатель [Q]"
		"out": pebble_lbl.text = "Камешек откопан! Найди луч света и нажми F"
		"carried": pebble_lbl.text = "Неси камешек в Зал славы — метка на компасе"
		"delivered": pebble_lbl.text = "Камешек этой горы — в Зале славы"
		_: pebble_lbl.text = ""
	pebble_chip.visible = pebble_lbl.text != ""
	var combo: int = info.get("combo", 0)
	combo_lbl.text = "×%.2f" % (1.0 + minf(combo, Config.combo["max"]) * Config.combo["bonus_per_hit"]) if combo >= 5 else ""
	var pr: Array = info.get("prompt", ["", ""])
	set_prompt(pr[0], pr[1])
	detector_panel.visible = info.get("detector_on", false)
	if detector_panel.visible:
		detector_bar.value = info.get("signal", 0.0)
		var real: bool = info.get("signal_real", false)
		var dsb: StyleBoxFlat = detector_bar.get_theme_stylebox("fill")
		dsb.bg_color = Color8(255, 90, 90) if real else UiTheme.INFO
		detector_lbl.text = "%s · сигнал %d%%\n%s" % [info.get("detector_name", ""), int(info.get("signal", 0.0) * 100.0), info.get("detector_hint", "")]
	var cd: float = info.get("scan_cd", 0.0)
	if scan_lbl:
		scan_lbl.text = "Сканер · %dс" % int(ceil(cd)) if cd > 0.0 else "Сканер"
	# прицел и компас
	aim_active = info.get("aim_active", false)
	aim_color = info.get("aim_color", Color.WHITE)
	hit_pulse = maxf(hit_pulse - delta * 5.0, 0.0)
	crosshair.queue_redraw()
	yaw = info.get("yaw", 0.0)
	player_pos = info.get("player_pos", Vector3.ZERO)
	markers = info.get("markers", [])
	compass.queue_redraw()
	if fps_lbl.visible:
		fps_lbl.text = "FPS %d" % Engine.get_frames_per_second()
