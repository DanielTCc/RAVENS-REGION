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
		_check_creature_tool()
		_check_world_tools()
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


func _check_creature_tool() -> void:
	print("Herramienta Criaturas: elegir especie y soltarla")
	_main._set_tool(_main.Tool.CROW)
	var box: Control = _main._species_box
	_check(box.visible and _main._species_buttons.size() == 5, "paleta con 5 criaturas (%d)" % _main._species_buttons.size())
	_check(_inside(box.get_global_rect(), _view_size()), "la paleta queda dentro de la pantalla")
	_check(not box.get_global_rect().intersects(_main._tool_box.get_global_rect()), "y no tapa las herramientas")
	_check(not box.get_global_rect().intersects(_main._speed_box.get_global_rect()), "ni los botones de velocidad")
	if _main._portrait:
		_check(box.get_global_rect().end.y <= _view_size().y - _main._insets.y + 0.5, "ni el estado de abajo")
	var eco: EcosystemState = _main._view.ecosystem
	var water: Vector2 = eco.grid.cell_to_world(eco.grid.cells_with_terrain([&"shallow_water"])[0])
	var grass: Vector2 = eco.grid.cell_to_world(eco.grid.cells_with_terrain([&"grass"])[0])
	_main.set_spawn_species(&"cow")
	var before := eco.animals.size()
	_check(not _main._spawn_selected(water), "una vaca no se suelta en el agua")
	_check(_main._spawn_selected(grass) and eco.animals.size() == before + 1, "sí en el pasto")
	_check(eco.animals[-1].def.species_id == &"cow" and _main._view.selected_crow == eco.animals[-1], "es una vaca y queda seleccionada")
	_main.set_spawn_species(&"crow")
	var crows := eco.crows.size()
	_check(_main._spawn_selected(water) and eco.crows.size() == crows + 1, "el cuervo sí se puede soltar sobre el agua")
	_main._set_tool(_main.Tool.INSPECT)
	_check(not box.visible, "la paleta se oculta con otra herramienta")
	print("Ficha y rayo")
	var cow: CrowState = eco.animals[-1]
	_main._apply_tool(cow.position)
	_check(_main._sheet.visible and _main._sheet.organism == cow, "tocar un animal con Ver abre su ficha")
	_check(_inside(_main._sheet.get_global_rect(), _view_size()), "la ficha queda dentro de la pantalla")
	_main._set_tool(_main.Tool.LIGHTNING)
	_main._apply_tool(cow.position)
	_check(not cow.alive and cow.death_cause == &"lightning", "el rayo la mata")
	_check(_main._sheet.visible, "la ficha sigue abierta y muestra que murió")
	_main._set_tool(_main.Tool.INSPECT)
	_main.toggle_sheet()


func _check_world_tools() -> void:
	print("Paletas de plantas, líquidos y terreno")
	var eco: EcosystemState = _main._view.ecosystem
	var counts := {_main.Tool.PLANTS: 4, _main.Tool.LIQUIDS: 4, _main.Tool.TERRAIN: 5}
	for t in counts:
		_main._set_tool(t)
		var box: Control = _main._palettes[t]
		_check(box.visible and _main._palette_buttons[t].size() == counts[t],
				"%s: paleta con %d opciones" % [_main.TOOL_LABELS[t], counts[t]])
		_check(_inside(box.get_global_rect(), _view_size()), "%s: dentro de la pantalla" % _main.TOOL_LABELS[t])
		_check(not box.get_global_rect().intersects(_main._tool_box.get_global_rect()), "%s: no tapa las herramientas" % _main.TOOL_LABELS[t])
		for other in counts:
			if other != t:
				_check(not _main._palettes[other].visible, "%s: la otra paleta se oculta" % _main.TOOL_LABELS[t])
	var grass_cells := eco.grid.cells_with_terrain([&"grass"])
	var free: Array[Vector2i] = []
	for c in grass_cells:
		if eco.can_place_source(eco.grid.cell_to_world(c)) and eco.can_paint_terrain(eco.grid.cell_to_world(c), &"rock"):
			free.append(c)
	var spot: Vector2 = eco.grid.cell_to_world(free[0])
	_main._set_tool(_main.Tool.PLANTS)
	_main.set_palette_choice(_main.Tool.PLANTS, &"tree_1")
	_main._apply_tool(spot)
	_check(eco.grid.tree_species(free[0]) == 1, "Plantas: planta un pino")
	_main._set_tool(_main.Tool.ERASE)
	_main._apply_tool(spot)
	_check(not eco.grid.has_tree(free[0]) and eco.grid.stumps.has(free[0]), "Borrar: lo tala")
	_main._set_tool(_main.Tool.TERRAIN)
	_main.set_palette_choice(_main.Tool.TERRAIN, &"sand")
	_main._apply_tool(spot)
	_check(eco.grid.get_terrain(free[0]).id == &"sand", "Terreno: pinta arena")
	_main._set_tool(_main.Tool.LIQUIDS)
	_main.set_palette_choice(_main.Tool.LIQUIDS, &"deep_water")
	_main._apply_tool(spot)
	_check(eco.grid.get_terrain(free[0]).id == &"deep_water", "Líquidos: pone agua profunda")
	_main.set_palette_choice(_main.Tool.LIQUIDS, &"dry")
	_main._apply_tool(spot)
	_check(eco.grid.get_terrain(free[0]).id == &"shallow_water", "Líquidos: secar la vuelve poco profunda")
	var spot2: Vector2 = eco.grid.cell_to_world(free[1])
	var ponds := eco.sources.size()
	_main.set_palette_choice(_main.Tool.LIQUIDS, &"pond")
	_main._apply_tool(spot2)
	_check(eco.sources.size() == ponds + 1 and eco.sources[-1].def.satisfies == &"thirst", "Líquidos: pone una charca")
	_main._set_tool(_main.Tool.INSPECT)
	var empty := Vector2i(-1, -1)
	for c in free:
		var w := eco.grid.cell_to_world(c)
		if eco.organism_at(w, 10.0) == null and eco.source_at(w, 9.0) == null:
			empty = c
			break
	_main._apply_tool(eco.grid.cell_to_world(empty))
	_check(_main._view.selected_cell == empty and _main._view.cell_description(empty) != "", "Ver: tocar una celda vacía la describe")
	_main._set_tool(_main.Tool.INSPECT)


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
