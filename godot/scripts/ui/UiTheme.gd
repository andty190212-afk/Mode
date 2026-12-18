extends RefCounted
class_name UiTheme
## Оформление интерфейса: шрифты Rubik, «стеклянные» панели, кнопки, клавиши-подсказки, значки.

static var _font: FontFile
static var _bold: FontFile
static var _theme: Theme

const BG := Color(0.06, 0.07, 0.1, 0.74)
const PANEL := Color(0.08, 0.09, 0.12, 0.94)
const CARD := Color(0.13, 0.15, 0.19, 0.96)
const CARD_HI := Color(0.17, 0.19, 0.24, 0.98)
const ACCENT := Color(1.0, 0.79, 0.29)
const ACCENT_DARK := Color(0.85, 0.55, 0.12)
const GOOD := Color(0.36, 0.82, 0.48)
const INFO := Color(0.42, 0.76, 1.0)
const BAD := Color(1.0, 0.42, 0.38)
const TEXT := Color(0.97, 0.96, 0.93)
const MUTED := Color(0.66, 0.69, 0.75)
const LINE := Color(1, 1, 1, 0.09)

static func _load(latin: String, cyr: String) -> FontFile:
	var f: FontFile = load(latin)
	var c: FontFile = load(cyr)
	f.fallbacks = [c]
	f.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	f.hinting = TextServer.HINTING_LIGHT
	f.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_AUTO
	return f

static func font() -> FontFile:
	if _font == null:
		_font = _load("res://assets/fonts/rubik-latin-500-normal.woff2", "res://assets/fonts/rubik-cyrillic-500-normal.woff2")
	return _font

static func font_bold() -> FontFile:
	if _bold == null:
		_bold = _load("res://assets/fonts/rubik-latin-700-normal.woff2", "res://assets/fonts/rubik-cyrillic-700-normal.woff2")
	return _bold

static func panel_box(color := PANEL, radius := 14, border := 0, border_color := LINE) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(radius)
	s.set_border_width_all(border)
	s.border_color = border_color
	s.content_margin_left = 14
	s.content_margin_right = 14
	s.content_margin_top = 10
	s.content_margin_bottom = 10
	s.shadow_color = Color(0, 0, 0, 0.28)
	s.shadow_size = 10
	s.shadow_offset = Vector2(0, 3)
	s.anti_aliasing = true
	return s

## Полупрозрачная тёмная панель с тонкой светлой каймой
static func glass(radius := 16, alpha := 0.74) -> StyleBoxFlat:
	var s := panel_box(Color(BG.r, BG.g, BG.b, alpha), radius, 1, LINE)
	return s

static func _btn_box(bg: Color, border: Color, radius := 12) -> StyleBoxFlat:
	var s := panel_box(bg, radius, 1, border)
	s.shadow_size = 4
	s.content_margin_left = 18
	s.content_margin_right = 18
	return s

static func theme() -> Theme:
	if _theme:
		return _theme
	var t := Theme.new()
	t.default_font = font()
	t.default_font_size = 18
	t.set_color("font_color", "Label", TEXT)
	t.set_color("font_outline_color", "Label", Color(0, 0, 0, 0.55))
	t.set_color("font_shadow_color", "Label", Color(0, 0, 0, 0.0))
	t.set_constant("outline_size", "Label", 0)
	# кнопки
	t.set_stylebox("normal", "Button", _btn_box(Color(0.16, 0.18, 0.23, 0.95), Color(1, 1, 1, 0.08)))
	t.set_stylebox("hover", "Button", _btn_box(Color(0.22, 0.25, 0.31, 0.98), Color(1, 1, 1, 0.22)))
	t.set_stylebox("pressed", "Button", _btn_box(Color(0.12, 0.13, 0.17, 1.0), Color(1, 1, 1, 0.12)))
	t.set_stylebox("disabled", "Button", _btn_box(Color(0.13, 0.14, 0.17, 0.75), Color(1, 1, 1, 0.04)))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_color("font_color", "Button", TEXT)
	t.set_color("font_hover_color", "Button", Color(1, 1, 1))
	t.set_color("font_pressed_color", "Button", ACCENT)
	t.set_color("font_disabled_color", "Button", Color(0.55, 0.57, 0.6))
	t.set_font("font", "Button", font_bold())
	t.set_stylebox("panel", "Panel", panel_box())
	t.set_stylebox("panel", "PanelContainer", panel_box())
	# поля ввода
	var le := panel_box(Color(0.04, 0.05, 0.07, 0.95), 10, 1)
	t.set_stylebox("normal", "LineEdit", le)
	t.set_stylebox("focus", "LineEdit", le)
	t.set_color("font_color", "LineEdit", TEXT)
	# списки
	t.set_stylebox("normal", "OptionButton", _btn_box(Color(0.16, 0.18, 0.23, 0.95), Color(1, 1, 1, 0.08), 10))
	t.set_stylebox("hover", "OptionButton", _btn_box(Color(0.22, 0.25, 0.31, 0.98), Color(1, 1, 1, 0.2), 10))
	t.set_stylebox("pressed", "OptionButton", _btn_box(Color(0.12, 0.13, 0.17, 1.0), Color(1, 1, 1, 0.12), 10))
	t.set_stylebox("focus", "OptionButton", StyleBoxEmpty.new())
	t.set_stylebox("panel", "PopupMenu", panel_box(Color(0.1, 0.11, 0.14, 0.98), 10, 1))
	t.set_stylebox("hover", "PopupMenu", panel_box(Color(0.25, 0.28, 0.35, 1.0), 6))
	t.set_font("font", "PopupMenu", font())
	# полоски
	var pb_bg := panel_box(Color(0, 0, 0, 0.42), 8)
	pb_bg.content_margin_top = 0
	pb_bg.content_margin_bottom = 0
	pb_bg.shadow_size = 0
	var pb_fg := panel_box(ACCENT, 8)
	pb_fg.shadow_size = 0
	t.set_stylebox("background", "ProgressBar", pb_bg)
	t.set_stylebox("fill", "ProgressBar", pb_fg)
	t.set_color("font_color", "ProgressBar", TEXT)
	# слайдеры
	var sl := panel_box(Color(1, 1, 1, 0.12), 4)
	sl.content_margin_top = 3
	sl.content_margin_bottom = 3
	sl.shadow_size = 0
	var sl_fill := panel_box(ACCENT, 4)
	sl_fill.content_margin_top = 3
	sl_fill.content_margin_bottom = 3
	sl_fill.shadow_size = 0
	t.set_stylebox("slider", "HSlider", sl)
	t.set_stylebox("grabber_area", "HSlider", sl_fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", sl_fill)
	t.set_icon("grabber", "HSlider", _circle_tex(22, Color.WHITE))
	t.set_icon("grabber_highlight", "HSlider", _circle_tex(24, ACCENT))
	# флажки
	t.set_color("font_color", "CheckBox", TEXT)
	t.set_color("font_hover_color", "CheckBox", Color.WHITE)
	t.set_color("font_pressed_color", "CheckBox", TEXT)
	t.set_stylebox("normal", "CheckBox", StyleBoxEmpty.new())
	t.set_stylebox("hover", "CheckBox", StyleBoxEmpty.new())
	t.set_stylebox("pressed", "CheckBox", StyleBoxEmpty.new())
	t.set_stylebox("focus", "CheckBox", StyleBoxEmpty.new())
	t.set_stylebox("hover_pressed", "CheckBox", StyleBoxEmpty.new())
	t.set_icon("checked", "CheckBox", _toggle_tex(true))
	t.set_icon("unchecked", "CheckBox", _toggle_tex(false))
	# прокрутка
	var sb := panel_box(Color(1, 1, 1, 0.05), 4)
	sb.content_margin_left = 4
	sb.content_margin_right = 4
	sb.shadow_size = 0
	var grab := panel_box(Color(1, 1, 1, 0.25), 4)
	grab.shadow_size = 0
	t.set_stylebox("scroll", "VScrollBar", sb)
	t.set_stylebox("grabber", "VScrollBar", grab)
	t.set_stylebox("grabber_highlight", "VScrollBar", panel_box(Color(1, 1, 1, 0.4), 4))
	t.set_stylebox("grabber_pressed", "VScrollBar", panel_box(ACCENT, 4))
	_theme = t
	return t

static func _circle_tex(size: int, col: Color) -> ImageTexture:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var c := (size - 1) * 0.5
	for y in size:
		for x in size:
			var d := Vector2(x - c, y - c).length()
			var a := clampf(c - d + 0.5, 0.0, 1.0)
			var shade := 1.0 - clampf((d - c + 3.0) / 3.0, 0.0, 1.0) * 0.12
			img.set_pixel(x, y, Color(col.r * shade, col.g * shade, col.b * shade, a))
	return ImageTexture.create_from_image(img)

## Переключатель-«таблетка» для флажков
static func _toggle_tex(on: bool) -> ImageTexture:
	var w := 46
	var h := 26
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var bg := GOOD if on else Color(0.3, 0.32, 0.37)
	var r := h * 0.5
	for y in h:
		for x in w:
			var px := clampf(x + 0.5, r, w - r)
			var d := Vector2(x + 0.5 - px, y + 0.5 - r).length()
			var a := clampf(r - d, 0.0, 1.0)
			img.set_pixel(x, y, Color(bg, a))
	var kx := w - r if on else r
	for y in h:
		for x in w:
			var d := Vector2(x + 0.5 - kx, y + 0.5 - r).length()
			var a := clampf(r - 3.0 - d, 0.0, 1.0)
			if a > 0.0:
				img.set_pixel(x, y, img.get_pixel(x, y).lerp(Color.WHITE, a))
	return ImageTexture.create_from_image(img)

## Привязка к точке экрана: ax, ay — якорь (0..1), ox, oy — смещение; контрол растёт от якоря
static func place(c: Control, ax: float, ay: float, ox: float, oy: float) -> void:
	c.anchor_left = ax
	c.anchor_right = ax
	c.anchor_top = ay
	c.anchor_bottom = ay
	c.offset_left = ox
	c.offset_right = ox
	c.offset_top = oy
	c.offset_bottom = oy
	c.grow_horizontal = Control.GROW_DIRECTION_END if ax <= 0.0 else (Control.GROW_DIRECTION_BEGIN if ax >= 1.0 else Control.GROW_DIRECTION_BOTH)
	c.grow_vertical = Control.GROW_DIRECTION_END if ay <= 0.0 else (Control.GROW_DIRECTION_BEGIN if ay >= 1.0 else Control.GROW_DIRECTION_BOTH)

static func lbl(text: String, size := 18, color := TEXT, bold := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if bold:
		l.add_theme_font_override("font", font_bold())
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

## Клавиша-подсказка: [B]
static func keycap(key: String, size := 15) -> PanelContainer:
	var p := PanelContainer.new()
	var s := panel_box(Color(0.95, 0.95, 0.97, 0.95), 6)
	s.content_margin_left = 7
	s.content_margin_right = 7
	s.content_margin_top = 1
	s.content_margin_bottom = 2
	s.shadow_size = 0
	s.border_width_bottom = 3
	s.border_color = Color(0.62, 0.64, 0.7)
	p.add_theme_stylebox_override("panel", s)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := lbl(key, size, Color(0.1, 0.11, 0.14), true)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p.add_child(l)
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return p

## Строка «клавиша + действие»
static func key_hint(key: String, text: String, size := 15) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 7)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(keycap(key, size - 2))
	var l := lbl(text, size, Color(1, 1, 1, 0.88))
	l.add_theme_constant_override("outline_size", 4)
	h.add_child(l)
	return h

## Главная (золотая) кнопка
static func primary(btn: Button) -> void:
	btn.add_theme_stylebox_override("normal", _btn_box(ACCENT, Color(1, 0.9, 0.6, 0.6)))
	btn.add_theme_stylebox_override("hover", _btn_box(Color(1.0, 0.86, 0.45), Color(1, 1, 1, 0.8)))
	btn.add_theme_stylebox_override("pressed", _btn_box(ACCENT_DARK, Color(1, 1, 1, 0.3)))
	btn.add_theme_color_override("font_color", Color(0.14, 0.1, 0.04))
	btn.add_theme_color_override("font_hover_color", Color(0.1, 0.07, 0.02))
	btn.add_theme_color_override("font_pressed_color", Color(0.1, 0.07, 0.02))

static func good_button(btn: Button) -> void:
	btn.add_theme_stylebox_override("normal", _btn_box(Color(0.24, 0.62, 0.36), Color(0.6, 1, 0.7, 0.4)))
	btn.add_theme_stylebox_override("hover", _btn_box(Color(0.3, 0.72, 0.43), Color(1, 1, 1, 0.6)))
	btn.add_theme_stylebox_override("pressed", _btn_box(Color(0.18, 0.5, 0.29), Color(1, 1, 1, 0.3)))

static func button(text: String, h := 48, size := 19) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, h)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", size)
	b.mouse_entered.connect(func(): if not b.disabled: Sfx.play("click", null, -18.0, 1.6, 0.03))
	return b

## Монетка (рисуется кодом)
static func coin_icon(size := 30.0) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(size, size)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	c.draw.connect(func():
		var r := size * 0.5
		var ctr := Vector2(r, r)
		c.draw_circle(ctr + Vector2(0, 1.5), r, Color(0.55, 0.32, 0.05))
		c.draw_circle(ctr, r, Color(0.95, 0.66, 0.16))
		c.draw_circle(ctr, r * 0.8, Color(1.0, 0.8, 0.3))
		c.draw_arc(ctr, r * 0.62, PI * 1.1, PI * 1.9, 16, Color(1, 0.95, 0.75), r * 0.14, true)
		c.draw_circle(ctr, r * 0.3, Color(0.93, 0.6, 0.12))
	)
	return c

## Иконка рюкзака (рисуется кодом)
static func bag_icon(size := 26.0, col := Color(0.86, 0.6, 0.32)) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(size, size)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	c.draw.connect(func():
		var s := size
		c.draw_arc(Vector2(s * 0.5, s * 0.3), s * 0.18, PI, TAU, 10, col.darkened(0.3), s * 0.08, true)
		var body := StyleBoxFlat.new()
		body.bg_color = col
		body.set_corner_radius_all(int(s * 0.22))
		body.anti_aliasing = true
		c.draw_style_box(body, Rect2(s * 0.14, s * 0.28, s * 0.72, s * 0.66))
		var pocket := StyleBoxFlat.new()
		pocket.bg_color = col.darkened(0.22)
		pocket.set_corner_radius_all(int(s * 0.1))
		c.draw_style_box(pocket, Rect2(s * 0.28, s * 0.58, s * 0.44, s * 0.24))
	)
	return c
