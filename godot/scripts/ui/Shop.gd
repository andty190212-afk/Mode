extends CanvasLayer
class_name Shop
## Магазин [B]: инструменты, рюкзаки, улучшения, приборы.

signal bought(kind: String, tier: int)

var panel: PanelContainer
var tabs: TabContainer
var lists := {}
var coins_lbl: Label

func _ready() -> void:
	layer = 10
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UiTheme.theme()
	add_child(root)
	panel = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiTheme.panel_box(Color(0.1, 0.12, 0.15, 0.97), 20))
	panel.custom_minimum_size = Vector2(940, 640)
	UiTheme.place(panel, 0.5, 0.5, 0, 0)
	root.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	panel.add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	head.add_child(UiTheme.lbl("Лавка горняка", 30, UiTheme.ACCENT, true))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(sp)
	coins_lbl = UiTheme.lbl("", 24, UiTheme.ACCENT, true)
	head.add_child(coins_lbl)
	var close := Button.new()
	close.text = "  Закрыть [B]  "
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(func(): Sfx.play("click"); toggle())
	head.add_child(close)
	tabs = TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tabs.add_theme_font_size_override("font_size", 19)
	v.add_child(tabs)
	for t in [["tool", "Инструменты"], ["bag", "Рюкзаки"], ["upgrade", "Улучшения"], ["device", "Приборы"]]:
		var sc := ScrollContainer.new()
		sc.name = t[1]
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		tabs.add_child(sc)
		var list := VBoxContainer.new()
		list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		list.add_theme_constant_override("separation", 8)
		sc.add_child(list)
		lists[t[0]] = list
	tabs.tab_changed.connect(func(_i): Sfx.play("click"))
	panel.visible = false
	GameState.coins_changed.connect(func(_c): if panel.visible: refresh())
	GameState.upgrades_changed.connect(func(): if panel.visible: refresh())

func is_open() -> bool:
	return panel.visible

func toggle() -> void:
	panel.visible = not panel.visible
	if panel.visible:
		refresh()

func _row(list: VBoxContainer, title: String, desc: String, stats: String, price: float, state: String, kind: String, tier: int) -> void:
	var p := PanelContainer.new()
	var owned := state == "owned"
	var col := Color(0.16, 0.19, 0.24, 0.95) if not owned else Color(0.14, 0.22, 0.16, 0.95)
	p.add_theme_stylebox_override("panel", UiTheme.panel_box(col, 12))
	list.add_child(p)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	p.add_child(h)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 2)
	h.add_child(info)
	info.add_child(UiTheme.lbl(title, 21, UiTheme.TEXT, true))
	var dl := UiTheme.lbl(desc, 15, UiTheme.MUTED)
	dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_child(dl)
	if stats != "":
		info.add_child(UiTheme.lbl(stats, 15, Color8(170, 210, 255)))
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(190, 50)
	btn.focus_mode = Control.FOCUS_NONE
	btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	match state:
		"owned":
			btn.text = "Есть"
			btn.disabled = true
		"next":
			btn.text = "Купить  %s" % Config.fmt(price)
			if GameState.coins() < price:
				btn.disabled = true
				btn.text = "%s монет" % Config.fmt(price)
		"locked":
			btn.text = "%s монет" % Config.fmt(price)
			btn.disabled = true
		"max":
			btn.text = "Максимум"
			btn.disabled = true
	if state == "next" and not btn.disabled:
		var sb := UiTheme.panel_box(Color8(60, 140, 70), 10)
		sb.shadow_size = 2
		btn.add_theme_stylebox_override("normal", sb)
		var sbh := UiTheme.panel_box(Color8(75, 165, 85), 10)
		btn.add_theme_stylebox_override("hover", sbh)
	btn.pressed.connect(func(): _buy(kind, tier))
	h.add_child(btn)
	if state == "next" and not list.has_meta("next_row"):
		list.set_meta("next_row", p)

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
	coins_lbl.text = "Монеты: %s   " % Config.fmt(GameState.coins())
	for l in lists.values():
		for c in l.get_children():
			l.remove_child(c)
			c.queue_free()
		l.remove_meta("next_row")
	var d := GameState.data
	for i in Config.tools.size():
		var t: Dictionary = Config.tools[i]
		var stats := "Воронка %.1f · сила %.2f · урон по рудам %d · дальность %d" % [t["dig_radius"], t["power"], t["node_damage"], t["range"]]
		_row(lists["tool"], t["name"], t["desc"], stats, t["price"], _state_for(d["tool_tier"], i + 1), "tool", i + 1)
	for i in Config.bags.size():
		var b: Dictionary = Config.bags[i]
		_row(lists["bag"], b["name"], "Вмещает %s камней" % Config.fmt(b["capacity"]), "", b["price"], _state_for(d["bag_tier"], i + 1), "bag", i + 1)
	# улучшения: магнит и скорость
	var ml: int = d["magnet_level"]
	if ml < Config.magnet.size():
		var m: Dictionary = Config.magnet[ml]
		_row(lists["upgrade"], "Магнит, уровень %d" % (ml + 1), "Камни сами летят в рюкзак с расстояния %d (сейчас %d)" % [m["radius"], Config.magnet[ml - 1]["radius"]], "", m["price"], "next", "magnet", ml + 1)
	else:
		_row(lists["upgrade"], "Магнит", "Максимальный радиус", "", 0, "max", "magnet", ml)
	var sl: int = d["speed_level"]
	if sl < Config.speed["max_level"]:
		_row(lists["upgrade"], "Ботинки, уровень %d" % (sl + 1), "Скорость %d → %d" % [GameState.walk_speed(), GameState.walk_speed() + Config.speed["per_level"]], "", Config.speed_price(sl), "next", "speed", sl + 1)
	else:
		_row(lists["upgrade"], "Ботинки", "Максимальная скорость", "", 0, "max", "speed", sl)
	for i in Config.detector.size():
		var de: Dictionary = Config.detector[i]
		_row(lists["device"], de["name"], de["desc"], "Радиус сигнала %d" % de["range"], de["price"], _state_for(d["detector_tier"], i + 1), "detector", i + 1)
	for i in Config.scanner.size():
		var s: Dictionary = Config.scanner[i]
		_row(lists["device"], "Сканер: " + s["name"], s["desc"], "Радиус %d · перезарядка %d с · меток %d" % [s["radius"], s["cooldown"], s["max"]], s["price"], _state_for(d["scanner_tier"], i + 1), "scanner", i + 1)
	_scroll_to_next.call_deferred()

func _scroll_to_next() -> void:
	for k in ["tool", "bag"]:
		var l: VBoxContainer = lists[k]
		if l.has_meta("next_row"):
			var row: Control = l.get_meta("next_row")
			var sc: ScrollContainer = l.get_parent()
			if is_instance_valid(row):
				sc.scroll_vertical = maxi(int(row.position.y) - 120, 0)
