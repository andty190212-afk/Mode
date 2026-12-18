extends Node
## Загружает все скрипты проекта — ошибки компиляции видны в выводе.
func _ready():
	var bad := 0
	for f in _list("res://scripts"):
		var s = load(f)
		if s == null or not (s is GDScript) or not s.can_instantiate():
			print("FAIL ", f)
			bad += 1
	print("COMPILE_DONE bad=", bad)
	get_tree().quit(1 if bad > 0 else 0)

func _list(dir: String) -> Array:
	var out := []
	var d := DirAccess.open(dir)
	for f in d.get_files():
		if f.ends_with(".gd"):
			out.append(dir + "/" + f)
	for sub in d.get_directories():
		out += _list(dir + "/" + sub)
	return out
