extends CanvasLayer
class_name DevConsole
## Консоль разработчика (F1 или `): замена админ-панели из Roblox-версии.

signal command(text: String)

var panel: PanelContainer
var log_lbl: RichTextLabel
var input: LineEdit
var history: Array[String] = []
var hist_i := 0

func _ready() -> void:
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UiTheme.theme()
	add_child(root)
	panel = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiTheme.panel_box(Color(0.03, 0.04, 0.05, 0.92), 0))
	panel.set_anchors_preset(Control.PRESET_TOP_WIDE)
	panel.custom_minimum_size = Vector2(0, 340)
	root.add_child(panel)
	var v := VBoxContainer.new()
	panel.add_child(v)
	log_lbl = RichTextLabel.new()
	log_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	log_lbl.scroll_following = true
	log_lbl.add_theme_font_override("normal_font", UiTheme.font())
	log_lbl.add_theme_font_size_override("normal_font_size", 16)
	v.add_child(log_lbl)
	input = LineEdit.new()
	input.placeholder_text = "команда (help — список)"
	input.text_submitted.connect(_submit)
	v.add_child(input)
	panel.visible = false
	print_line("Консоль разработчика. Напиши help.")

func is_open() -> bool:
	return panel.visible

func toggle() -> void:
	panel.visible = not panel.visible
	if panel.visible:
		input.grab_focus()
		input.clear()
	else:
		input.release_focus()

func print_line(t: String) -> void:
	log_lbl.append_text(t + "\n")

func _submit(t: String) -> void:
	t = t.strip_edges()
	input.clear()
	if t == "":
		return
	history.append(t)
	hist_i = history.size()
	print_line("> " + t)
	command.emit(t)

func _input(event: InputEvent) -> void:
	if not panel.visible or not (event is InputEventKey) or not event.pressed:
		return
	if event.keycode == KEY_UP and history.size() > 0:
		hist_i = maxi(hist_i - 1, 0)
		input.text = history[hist_i]
		input.caret_column = input.text.length()
		get_viewport().set_input_as_handled()
	elif event.keycode == KEY_DOWN and history.size() > 0:
		hist_i = mini(hist_i + 1, history.size())
		input.text = history[hist_i] if hist_i < history.size() else ""
		get_viewport().set_input_as_handled()
