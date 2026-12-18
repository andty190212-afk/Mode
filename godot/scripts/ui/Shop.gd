extends CanvasLayer
class_name Shop
## Лавка [B]: карточки инструментов, рюкзаков, улучшений и приборов с 3D-иконками.

signal bought(kind: String, tier: int)

var panel: PanelContainer
var dim: ColorRect
var grid: GridContainer
var scroll: ScrollContainer
var coins_lbl: Label
var cat_buttons := {}
var category := "tool"
var icon_factory: IconFactory
var _next_card: Control

const CATS := [["tool", "Инструменты"], ["bag", "Рюкзаки"], ["upgrade", "Улучшения"], ["device", "Приборы"], ["robot", "Роботы"]]

func _ready() -> void:
	layer = 10
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UiTheme.theme()
	add_child(root)
	dim = ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.05, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)
	panel = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiTheme.panel_box(Color(0.07, 0.08, 0.11, 0.97), 24, 1))
	panel.custom_minimum_size = Vector2(1180, 720)
	UiTheme.place(panel, 0.5, 0.5, 0, 0)
	root.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	panel.add_child(v)
	# шапка
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 14)
	v.add_child(head)
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 0)
	head.add_child(tv)
	tv.add_child(UiTheme.lbl("ЛАВКА ГОРНЯКА", 30, UiTheme.ACCENT, true))
	tv.add_child(UiTheme.lbl("Инструменты мощнее — гора быстрее", 15, UiTheme.MUTED))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(sp)
	var cp := PanelContainer.new()
	var cps := UiTheme.panel_box(Color(1, 0.8, 0.3, 0.12), 14, 1, Color(1, 0.8, 0.3, 0.45))
	cps.shadow_size = 0
	cp.add_theme_stylebox_override("panel", cps)
	cp.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(cp)
	var ch := HBoxContainer.new()
	ch.add_theme_constant_override("separation", 8)
	cp.add_child(ch)
	ch.add_child(UiTheme.coin_icon(26))
	coins_lbl = UiTheme.lbl("", 24, UiTheme.ACCENT, true)
	ch.add_child(coins_lbl)
	var close := UiTheme.button("×", 46, 26)
	close.custom_minimum_size = Vector2(46, 46)
	close.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	close.pressed.connect(func(): Sfx.play("click"); toggle())
	head.add_child(close)
	# тело: категории слева, карточки справа
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 16)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(body)
	var cats := VBoxContainer.new()
	cats.add_theme_constant_override("separation", 8)
	cats.custom_minimum_size = Vector2(210, 0)
	body.add_child(cats)
	for c in CATS:
		var b := UiTheme.button(c[1], 54, 19)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var id: String = c[0]
		b.pressed.connect(func(): Sfx.play("click"); _set_category(id))
		cats.add_child(b)
		cat_buttons[id] = b
	var spc := Control.new()
	spc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cats.add_child(spc)
	var hint := UiTheme.lbl("Покупать можно только по порядку: следующий предмет подсвечен золотом.", 14, UiTheme.MUTED)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size = Vector2(200, 0)
	cats.add_child(hint)
	cats.add_child(UiTheme.key_hint("B", "закрыть", 14))
	scroll = ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_bottom", 8)
	scroll.add_child(margin)
	grid = GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_child(grid)
	panel.visible = false
	dim.visible = false
	GameState.coins_changed.connect(func(_c): if panel.visible: refresh())
	GameState.upgrades_changed.connect(func(): if panel.visible: refresh())

func is_open() -> bool:
	return panel.visible

func toggle() -> void:
	panel.visible = not panel.visible
	dim.visible = panel.visible
	if panel.visible:
		refresh()
		panel.modulate.a = 0.0
		var tw := panel.create_tween()
		tw.tween_property(panel, "modulate:a", 1.0, 0.15)

func _set_category(id: String) -> void:
	category = id
	refresh()

func _card(title: String, desc: String, stats: Array, price: float, state: String, kind: String, tier: int, icon_key: String) -> void:
	var p := PanelContainer.new()
	var next := state == "next"
	var owned := state == "owned" or state == "max"
	var border := Color(1, 0.8, 0.3, 0.75) if next else (Color(0.4, 0.85, 0.5, 0.35) if owned else UiTheme.LINE)
	var sb := UiTheme.panel_box(UiTheme.CARD_HI if next else UiTheme.CARD, 16, 2 if next else 1, border)
	sb.shadow_size = 6
	p.add_theme_stylebox_override("panel", sb)
	p.custom_minimum_size = Vector2(296, 0)
	grid.add_child(p)
	if state == "locked":
		p.modulate = Color(1, 1, 1, 0.6)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 7)
	p.add_child(v)
	# иконка
	var ib := PanelContainer.new()
	var ibs := UiTheme.panel_box(Color(1, 1, 1, 0.04), 12)
	ibs.shadow_size = 0
	ib.add_theme_stylebox_override("panel", ibs)
	v.add_child(ib)
	var icon := TextureRect.new()
	icon.custom_minimum_size = Vector2(0, 112)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ib.add_child(icon)
	if icon_key != "":
		icon.texture = IconFactory.get_icon(icon_key)
		if icon.texture == null and icon_factory:
			icon_factory.icon_ready.connect(func(k: String):
				if k == icon_key and is_instance_valid(icon):
					icon.texture = IconFactory.get_icon(k))
	else:
		var art := Control.new()
		art.custom_minimum_size = Vector2(0, 112)
		art.draw.connect(func():
			var c := art.size * 0.5
			if kind == "magnet":
				art.draw_arc(c + Vector2(0, -6), 30, 0, PI, 24, Color8(225, 70, 60), 18, true)
				for sx in [-1, 1]:
					art.draw_rect(Rect2(c.x + sx * 30 - 9, c.y - 40, 18, 34), Color8(225, 70, 60))
					art.draw_rect(Rect2(c.x + sx * 30 - 9, c.y - 52, 18, 13), Color8(210, 215, 225))
			else:
				for i in 3:
					var x := c.x - 34 + i * 26
					art.draw_polyline(PackedVector2Array([Vector2(x, c.y - 26), Vector2(x + 22, c.y), Vector2(x, c.y + 26)]), Color(1, 0.8, 0.3, 0.45 + i * 0.25), 9, true)
		)
		ib.add_child(art)
	# название + бейдж состояния
	var badge_txt := ""
	var badge_col := UiTheme.GOOD
	match state:
		"owned": badge_txt = "Есть"
		"max": badge_txt = "Максимум"
		"next":
			badge_txt = "Следующий"
			badge_col = UiTheme.ACCENT
		"locked":
			badge_txt = "Позже"
			badge_col = UiTheme.MUTED
	var th := HBoxContainer.new()
	th.add_theme_constant_override("separation", 8)
	v.add_child(th)
	var tl := UiTheme.lbl(title, 19, UiTheme.TEXT, true)
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tl.custom_minimum_size = Vector2(160, 0)
	th.add_child(tl)
	var badge := PanelContainer.new()
	var bs := UiTheme.panel_box(Color(badge_col, 0.16), 8, 1, Color(badge_col, 0.5))
	bs.content_margin_left = 8
	bs.content_margin_right = 8
	bs.content_margin_top = 2
	bs.content_margin_bottom = 2
	bs.shadow_size = 0
	badge.add_theme_stylebox_override("panel", bs)
	badge.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	badge.add_child(UiTheme.lbl(badge_txt, 12, badge_col.lightened(0.2), true))
	th.add_child(badge)
	var dl := UiTheme.lbl(desc, 14, UiTheme.MUTED)
	dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dl.custom_minimum_size = Vector2(260, 40)
	v.add_child(dl)
	if not stats.is_empty():
		var sf := HFlowContainer.new()
		sf.add_theme_constant_override("h_separation", 6)
		sf.add_theme_constant_override("v_separation", 6)
		v.add_child(sf)
		for s in stats:
			var chip := PanelContainer.new()
			var cs := UiTheme.panel_box(Color(0.42, 0.76, 1.0, 0.12), 8)
			cs.content_margin_left = 8
			cs.content_margin_right = 8
			cs.content_margin_top = 2
			cs.content_margin_bottom = 3
			cs.shadow_size = 0
			chip.add_theme_stylebox_override("panel", cs)
			chip.add_child(UiTheme.lbl(s, 13, Color8(170, 215, 255), true))
			sf.add_child(chip)
	var grow := Control.new()
	grow.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(grow)
	var btn := UiTheme.button("", 46, 18)
	match state:
		"owned":
			btn.text = "Куплено"
			btn.disabled = true
		"max":
			btn.text = "Максимум"
			btn.disabled = true
		"next":
			if GameState.coins() >= price:
				btn.text = "Купить · %s" % Config.fmt(price)
				UiTheme.good_button(btn)
			else:
				btn.text = "Нужно %s" % Config.fmt(price)
				btn.disabled = true
		"locked":
			btn.text = Config.fmt(price)
			btn.disabled = true
	btn.pressed.connect(func(): _buy(kind, tier))
	v.add_child(btn)
	if next and _next_card == null:
		_next_card = p

func _buy(kind: String, tier: int) -> void:
	var err := GameState.buy(kind, tier)
	if err == "":
		Sfx.play("buy")
		bought.emit(kind, tier)
	else:
		Sfx.play("error")
		GameState.notify.emit(err, UiTheme.BAD)
	refresh()

func _state_for(current: int, tier: int) -> String:
	if tier <= current:
		return "owned"
	if tier == current + 1:
		return "next"
	return "locked"

func refresh() -> void:
	coins_lbl.text = Config.fmt(GameState.coins())
	for id in cat_buttons.keys():
		var b: Button = cat_buttons[id]
		if id == category:
			UiTheme.primary(b)
		else:
			for s in ["normal", "hover", "pressed"]:
				b.remove_theme_stylebox_override(s)
			for c in ["font_color", "font_hover_color", "font_pressed_color"]:
				b.remove_theme_color_override(c)
	for c in grid.get_children():
		grid.remove_child(c)
		c.queue_free()
	_next_card = null
	var d := GameState.data
	match category:
		"tool":
			for i in Config.tools.size():
				var t: Dictionary = Config.tools[i]
				var dpf := Config.dig_profile(i + 1)
				var stats := ["Ширина %.1f" % dpf["w"], "Глубина %.1f" % dpf["d"], "Берёт: %s" % Config.dig_reach_text(i + 1), "Дальность %d" % t["range"]]
				_card(t["name"], t["desc"], stats, t["price"], _state_for(d["tool_tier"], i + 1), "tool", i + 1, "tool%d" % (i + 1))
		"bag":
			for i in Config.bags.size():
				var b: Dictionary = Config.bags[i]
				_card(b["name"], "Чем больше — тем реже ходить к переработчику.", ["Ёмкость %s" % Config.fmt(b["capacity"])], b["price"], _state_for(d["bag_tier"], i + 1), "bag", i + 1, "bag%d" % (i + 1))
		"upgrade":
			var ml: int = d["magnet_level"]
			if ml < Config.magnet.size():
				var m: Dictionary = Config.magnet[ml]
				_card("Магнит · ур. %d" % (ml + 1), "Камни сами летят в рюкзак издалека.", ["Радиус %d › %d" % [Config.magnet[ml - 1]["radius"], m["radius"]]], m["price"], "next", "magnet", ml + 1, "")
			else:
				_card("Магнит", "Максимальный радиус притяжения.", [], 0, "max", "magnet", ml, "")
			var sl: int = d["speed_level"]
			if sl < Config.speed["max_level"]:
				_card("Ботинки · ур. %d" % (sl + 1), "Ходишь быстрее — чаще сдаёшь камни.", ["Скорость %d › %d" % [GameState.walk_speed(), GameState.walk_speed() + Config.speed["per_level"]]], Config.speed_price(sl), "next", "speed", sl + 1, "")
			else:
				_card("Ботинки", "Максимальная скорость.", [], 0, "max", "speed", sl, "")
			var bl: int = d["belt_speed"]
			if bl < Config.belt["max_speed_level"]:
				_card("Скорость ленты · ур. %d" % (bl + 1), "Конвейер (клавиша C) везёт камни быстрее.", ["%d › %d м/с" % [int(Config.belt_speed(bl)), int(Config.belt_speed(bl + 1))]], Config.belt_speed_price(bl), "next", "belt_speed", bl + 1, "")
			else:
				_card("Скорость ленты", "Лента на максимуме.", [], 0, "max", "belt_speed", bl, "")
		"device":
			for i in Config.detector.size():
				var de: Dictionary = Config.detector[i]
				_card(de["name"], de["desc"], ["Радиус %d" % de["range"]], de["price"], _state_for(d["detector_tier"], i + 1), "detector", i + 1, "det%d" % (i + 1))
			for i in Config.scanner.size():
				var s: Dictionary = Config.scanner[i]
				_card("Сканер: " + s["name"], s["desc"], ["Радиус %d" % s["radius"], "Перезарядка %dс" % s["cooldown"]], s["price"], _state_for(d["scanner_tier"], i + 1), "scanner", i + 1, "")
		"robot":
			var have: Array = d["robots"]
			for i in Config.robots.size():
				var r: Dictionary = Config.robots[i]
				var cnt := have.count(i + 1)
				var why := GameState.robot_can_buy(i + 1)
				var stats := ["Кузов %s" % Config.fmt(r["carry"]), "Воронка %.1f" % r["dig_radius"], "Берёт: %s" % Config.dig_reach_text(int(r["tool_tier"]))]
				if cnt > 0:
					stats.append("У тебя: %d" % cnt)
				var desc: String = r["desc"] + ". Сам копает склон и носит камни в твою воронку (или в рюкзак). Мест: %d/%d" % [have.size(), Config.ROBOT_SLOTS]
				if have.size() >= Config.ROBOT_SLOTS and why == "":
					desc += " — заменит самого слабого"
				_card(r["name"], desc, stats, r["price"], "next" if why == "" else "locked", "robot", i + 1, "robot%d" % (i + 1))
	_scroll_to_next.call_deferred()

func _scroll_to_next() -> void:
	await get_tree().process_frame
	if _next_card and is_instance_valid(_next_card):
		scroll.scroll_vertical = maxi(int(_next_card.position.y) - 20, 0)
