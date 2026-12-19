extends SceneTree
## Carga todos los scripts del proyecto para encontrar errores y advertencias.
## Con tools/lint_override.cfg copiado como override.cfg, las advertencias
## también fallan. Uso: godot --headless --path . -s res://tools/lint.gd
func _initialize() -> void:
	var files: PackedStringArray = []
	_walk("res://", files)
	for f in files:
		var s = ResourceLoader.load(f, "", ResourceLoader.CACHE_MODE_IGNORE)
		if s == null:
			printerr("No compila: ", f)
	print("Scripts revisados: %d" % files.size())
	quit()
func _walk(dir: String, out: PackedStringArray) -> void:
	for d in DirAccess.get_directories_at(dir):
		if d.begins_with("."):
			continue
		_walk(dir.path_join(d), out)
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd") and dir.path_join(f) != get_script().resource_path:
			out.append(dir.path_join(f))
