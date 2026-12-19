extends SceneTree
## Pruebas de la pantalla de juego en distintos tamaños de ventana: el mapa
## cubre la vista, los controles quedan dentro y no se pisan, y los menús se
## centran. Ejecutar: godot --headless --path . -s res://tests/test_layout.gd

## Rama android: además de PC, teléfonos en vertical y en horizontal, con la
## interfaz táctil (botones de 30).
const SIZES := [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(800, 600), Vector2i(2560, 1080), Vector2i(1366, 768),
		Vector2i(1080, 2400), Vector2i(720, 1600), Vector2i(1440, 3200), Vector2i(1200, 1920), Vector2i(2400, 1080), Vector2i(1080, 2400)]

var _failures := 0
var _frame := 0
var _main: Node
var _size_index := 0


func _initialize() -> void:
	UiTheme.force_touch = 1
	root.size = SIZES[0]
	root.get_node("Simulation").start(11)
	change_scene_to_file("res://scenes/main/main.tscn")


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   ", msg)
	else:
		_failures += 1
		printerr("  FALLO ", msg)


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame == 3:
		_main = current_scene
	# Cada tamaño: se aplica en un cuadro y se revisa en el siguiente.
	if _frame >= 3 and _frame % 2 == 1 and _size_index < SIZES.size():
		root.size = SIZES[_size_index]
	elif _frame >= 4 and _frame % 2 == 0 and _size_index < SIZES.size():
		_check_size(SIZES[_size_index])
		_size_index += 1
	elif _size_index == SIZES.size():
		_size_index += 1
		_check_camera_limits()
		_check_menus_follow_resize()
		# Volver al menú principal no debe dejar conexiones colgando en la vista.
		_main.get_tree().change_scene_to_file("res://scenes/menu/title_screen.tscn")
	elif _size_index == SIZES.size() + 1 and current_scene != null and current_scene != _main:
		_size_index += 1
		root.size = SIZES[1]
	elif _size_index == SIZES.size() + 2:
		_size_index += 1
		var title: Control = current_scene
		title._show_options()
		_check(_inside(title._options.get_global_rect(), _view_size()), "opciones dentro de la pantalla de inicio")
		change_scene_to_file("res://scenes/main/main.tscn")
	elif _size_index == SIZES.size() + 3 and current_scene != null and current_scene.name == "Main":
		_size_index += 1
		# Los menús centrados se conectan con funciones anónimas; las de la
		# pantalla de inicio (ya liberada) no deben seguir conectadas.
		var lambdas := 0
		for c in root.size_changed.get_connections():
			if (c.callable as Callable).get_method() == "<anonymous lambda>":
				lambdas += 1
		_check(lambdas == 0, "sin conexiones de menús ya liberados (%d)" % lambdas)
		print("RESULTADO: %s" % ("OK" if _failures == 0 else "%d FALLOS" % _failures))
		# Cortar el sonido y dar tiempo a que el motor libere las
		# reproducciones antes de salir (igual que Audio.quit_game).
		root.get_node("Audio").shutdown()
		create_timer(0.3).timeout.connect(quit.bind(1 if _failures > 0 else 0))
	return false


func _view_size() -> Vector2:
	return root.get_visible_rect().size


func _inside(r: Rect2, vs: Vector2) -> bool:
	return r.position.x >= -0.5 and r.position.y >= -0.5 and r.end.x <= vs.x + 0.5 and r.end.y <= vs.y + 0.5


func _visible_world() -> Rect2:
	var inv: Transform2D = _main.get_canvas_transform().affine_inverse()
	var fr: Rect2 = _main._free_rect()
	return Rect2(inv * fr.position, Vector2.ZERO).expand(inv * fr.end)


func _check_size(win: Vector2i) -> void:
	var vs := _view_size()
	print("Ventana %dx%d (vista %dx%d)" % [win.x, win.y, vs.x, vs.y])
	var world: Rect2 = _main._view.world_rect()
	var seen := _visible_world()
	_check(world.grow(0.5).encloses(seen), "solo se ve mapa, sin bordes vacíos")
	_check(is_equal_approx(seen.size.x, world.size.x) or is_equal_approx(seen.size.y, world.size.y) or _main._camera.zoom.x > _main._min_zoom + 0.001,
			"con el zoom mínimo el mapa llena la vista en un eje")
	var boxes: Array[Control] = [_main._top_box, _main._speed_box, _main._tool_box, _main._label, _main.get_node("HUD/CrowLabel")]
	var all_in := true
	for b in boxes:
		all_in = all_in and _inside(b.get_global_rect(), vs)
	_check(all_in, "todos los controles dentro de la pantalla")
	_check(not _main._tool_box.get_global_rect().intersects(_main._speed_box.get_global_rect()), "herramientas y velocidad no se pisan")
	_check(not _main._top_box.get_global_rect().intersects(_main._speed_box.get_global_rect()), "menú y velocidad no se pisan")
	var portrait := vs.y > vs.x
	_check(root.get_node("Screen").portrait == portrait, "la orientación detectada coincide (%s)" % ("vertical" if portrait else "horizontal"))
	if portrait:
		_check(vs.x >= 359.5 and vs.y >= 639.5 and minf(vs.x, vs.y) < 400.5, "en vertical la vista parte de 360x640")
		_check(_main._free_rect().size.y > vs.y * 0.5, "el mapa ocupa más de la mitad del alto (%.0f)" % _main._free_rect().size.y)
		var status: Rect2 = _main.get_node("HUD/CrowLabel").get_global_rect()
		_check(not status.intersects(_main._speed_box.get_global_rect()), "el estado no tapa la velocidad")
		_check(_main._top_bar.visible and _main._bottom_bar.visible, "franjas de arriba y abajo visibles")
		_check(_main._label.get_global_rect().end.x <= _main._top_box.get_global_rect().position.x, "la fecha no tapa el menú")
	else:
		_check(not _main._top_bar.visible, "en horizontal no hay franjas")


func _check_camera_limits() -> void:
	print("Límites de la cámara")
	for k in 40:
		_main._zoom_at(Vector2(100, 100), 1.5)
	_check(is_equal_approx(_main._camera.zoom.x, _main._max_zoom), "el zoom se detiene en el máximo")
	_main._camera.position += Vector2(1e5, 1e5)
	_main._clamp_camera()
	_check(_main._view.world_rect().grow(0.5).encloses(_visible_world()), "la cámara no sale del mapa con zoom")
	for k in 40:
		_main._zoom_at(Vector2(100, 100), 0.5)
	_check(is_equal_approx(_main._camera.zoom.x, _main._min_zoom), "el zoom se detiene en el mínimo")
	_check(_main._view.world_rect().grow(0.5).encloses(_visible_world()), "y tampoco sale del mapa sin zoom")


func _check_menus_follow_resize() -> void:
	print("Los menús siguen centrados al cambiar el tamaño")
	_main.open_pause_menu()
	var panel: Control = _main._pause_menu._panel
	var before := panel.get_global_rect().get_center()
	root.size = SIZES[2]
	root.size_changed.emit()
	var vs := _view_size()
	var after := panel.get_global_rect().get_center()
	_check(after.distance_to(vs * 0.5) < 1.5, "la pausa queda en el centro (%s -> %s)" % [before, after])
	_check(_inside(panel.get_global_rect(), vs), "y dentro de la pantalla")
	_main.close_pause_menu()
