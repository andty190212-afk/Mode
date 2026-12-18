extends CanvasLayer
class_name MainMenu
## Главное меню: живой мир на фоне, название игры, «Играть», «Настройки», «Выход».

signal play
signal settings
signal quit

var root: Control

func _ready() -> void:
	layer = 15
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.theme = UiTheme.theme()
	add_child(root)
	# затемнение слева, чтобы текст читался на фоне мира
	var grad := Gradient.new()
	grad.set_color(0, Color(0.03, 0.04, 0.07, 0.92))
	grad.set_color(1, Color(0.03, 0.04, 0.07, 0.0))
	grad.add_point(0.45, Color(0.03, 0.04, 0.07, 0.7))
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(1, 0)
	gt.width = 256
	gt.height = 4
	var shade := TextureRect.new()
	shade.texture = gt
	shade.anchor_bottom = 1.0
	shade.anchor_right = 0.62
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(shade)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	UiTheme.place(v, 0, 0.5, 110, 0)
	v.custom_minimum_size = Vector2(520, 0)
	root.add_child(v)
	var tag := UiTheme.lbl("ПРОСТАЯ ИГРА ПРО ОДНУ ГОРУ", 15, UiTheme.ACCENT, true)
	v.add_child(tag)
	var t1 := UiTheme.lbl("ПЕРЕТАЩИ", 74, UiTheme.TEXT, true)
	t1.add_theme_constant_override("line_spacing", -18)
	v.add_child(t1)
	var t2 := UiTheme.lbl("ГОРУ", 96, UiTheme.ACCENT, true)
	v.add_child(t2)
	var sub := UiTheme.lbl("по одному камешку", 26, Color(1, 1, 1, 0.8))
	v.add_child(sub)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 26)
	v.add_child(gap)
	var has_save: bool = float(GameState.data.get("play_time", 0.0)) > 5.0
	var play_btn := UiTheme.button("Продолжить" if has_save else "Играть", 62, 24)
	UiTheme.primary(play_btn)
	play_btn.custom_minimum_size = Vector2(360, 62)
	play_btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	play_btn.pressed.connect(func(): Sfx.play("click"); play.emit())
	v.add_child(play_btn)
	var set_btn := UiTheme.button("Настройки", 54, 20)
	set_btn.custom_minimum_size = Vector2(360, 54)
	set_btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	set_btn.pressed.connect(func(): Sfx.play("click"); settings.emit())
	v.add_child(set_btn)
	var quit_btn := UiTheme.button("Выход", 54, 20)
	quit_btn.custom_minimum_size = Vector2(360, 54)
	quit_btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	quit_btn.pressed.connect(func(): Sfx.play("click"); quit.emit())
	v.add_child(quit_btn)
	if has_save:
		var d := GameState.data
		var st := UiTheme.lbl("Монет: %s   ·   Камней добыто: %s" % [Config.fmt(GameState.coins()), Config.fmt(d.get("total_stones", 0.0))], 15, UiTheme.MUTED)
		v.add_child(st)
	var ver := UiTheme.lbl("v%s  ·  Enter — играть" % Config.VERSION, 13, Color(1, 1, 1, 0.45))
	UiTheme.place(ver, 0, 1, 110, -28)
	root.add_child(ver)

func _unhandled_input(event: InputEvent) -> void:
	if visible and event is InputEventKey and event.pressed and not event.echo and (event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER or event.keycode == KEY_SPACE):
		play.emit()
		get_viewport().set_input_as_handled()

func fade_out() -> void:
	var tw := root.create_tween()
	tw.tween_property(root, "modulate:a", 0.0, 0.45)
	tw.tween_callback(func(): visible = false; root.modulate.a = 1.0)
