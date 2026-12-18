extends RefCounted
class_name UiTheme
## Шрифты и тема интерфейса (Rubik: латиница + кириллица через fallback).

static var _font: FontFile
static var _bold: FontFile
static var _theme: Theme

const BG := Color(0.08, 0.1, 0.13, 0.86)
const PANEL := Color(0.12, 0.14, 0.18, 0.95)
const ACCENT := Color(1.0, 0.78, 0.28)
const GOOD := Color(0.45, 0.85, 0.45)
const BAD := Color(1.0, 0.42, 0.38)
const TEXT := Color(0.96, 0.95, 0.92)
const MUTED := Color(0.7, 0.72, 0.76)

static func _load(latin: String, cyr: String) -> FontFile:
	var f: FontFile = load(latin)
	var c: FontFile = load(cyr)
	f.fallbacks = [c]
	f.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	return f

static func font() -> FontFile:
	if _font == null:
		_font = _load("res://assets/fonts/rubik-latin-500-normal.woff2", "res://assets/fonts/rubik-cyrillic-500-normal.woff2")
	return _font

static func font_bold() -> FontFile:
	if _bold == null:
		_bold = _load("res://assets/fonts/rubik-latin-700-normal.woff2", "res://assets/fonts/rubik-cyrillic-700-normal.woff2")
	return _bold

static func panel_box(color := PANEL, radius := 14, border := 0, border_color := Color(1, 1, 1, 0.08)) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(radius)
	s.set_border_width_all(border)
	s.border_color = border_color
	s.content_margin_left = 12
	s.content_margin_right = 12
	s.content_margin_top = 8
	s.content_margin_bottom = 8
	s.shadow_color = Color(0, 0, 0, 0.25)
	s.shadow_size = 6
	return s

static func theme() -> Theme:
	if _theme:
		return _theme
	var t := Theme.new()
	t.default_font = font()
	t.default_font_size = 18
	t.set_color("font_color", "Label", TEXT)
	t.set_color("font_outline_color", "Label", Color(0, 0, 0, 0.6))
	t.set_constant("outline_size", "Label", 0)
	# кнопки
	var bn := panel_box(Color(0.22, 0.26, 0.33, 0.95), 10)
	var bh := panel_box(Color(0.3, 0.35, 0.44, 0.98), 10)
	var bp := panel_box(Color(0.16, 0.19, 0.24, 1.0), 10)
	var bd := panel_box(Color(0.18, 0.19, 0.21, 0.8), 10)
	for s in [bn, bh, bp, bd]:
		s.shadow_size = 2
	t.set_stylebox("normal", "Button", bn)
	t.set_stylebox("hover", "Button", bh)
	t.set_stylebox("pressed", "Button", bp)
	t.set_stylebox("disabled", "Button", bd)
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_color("font_color", "Button", TEXT)
	t.set_color("font_hover_color", "Button", Color(1, 1, 1))
	t.set_color("font_disabled_color", "Button", Color(0.6, 0.6, 0.62))
	t.set_font("font", "Button", font_bold())
	t.set_stylebox("panel", "Panel", panel_box())
	t.set_stylebox("panel", "PanelContainer", panel_box())
	# поля ввода
	var le := panel_box(Color(0.05, 0.06, 0.08, 0.95), 8)
	t.set_stylebox("normal", "LineEdit", le)
	t.set_stylebox("focus", "LineEdit", le)
	t.set_color("font_color", "LineEdit", TEXT)
	# вкладки
	t.set_stylebox("tab_selected", "TabBar", panel_box(Color(0.3, 0.35, 0.44, 1.0), 10))
	t.set_stylebox("tab_unselected", "TabBar", panel_box(Color(0.16, 0.18, 0.22, 0.9), 10))
	t.set_stylebox("tab_hovered", "TabBar", panel_box(Color(0.24, 0.28, 0.35, 0.95), 10))
	t.set_font("font", "TabBar", font_bold())
	t.set_stylebox("tab_selected", "TabContainer", panel_box(Color(0.3, 0.35, 0.44, 1.0), 10))
	t.set_stylebox("tab_unselected", "TabContainer", panel_box(Color(0.16, 0.18, 0.22, 0.9), 10))
	t.set_stylebox("tab_hovered", "TabContainer", panel_box(Color(0.24, 0.28, 0.35, 0.95), 10))
	t.set_stylebox("panel", "TabContainer", StyleBoxEmpty.new())
	t.set_font("font", "TabContainer", font_bold())
	# полоски
	var pb_bg := panel_box(Color(0, 0, 0, 0.45), 8)
	pb_bg.content_margin_top = 0
	pb_bg.content_margin_bottom = 0
	var pb_fg := panel_box(ACCENT, 8)
	pb_fg.shadow_size = 0
	t.set_stylebox("background", "ProgressBar", pb_bg)
	t.set_stylebox("fill", "ProgressBar", pb_fg)
	t.set_color("font_color", "ProgressBar", TEXT)
	# слайдеры
	var sl := panel_box(Color(0, 0, 0, 0.5), 4)
	sl.content_margin_top = 3
	sl.content_margin_bottom = 3
	t.set_stylebox("slider", "HSlider", sl)
	t.set_stylebox("grabber_area", "HSlider", panel_box(ACCENT, 4))
	t.set_stylebox("grabber_area_highlight", "HSlider", panel_box(ACCENT, 4))
	_theme = t
	return t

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
	return l
