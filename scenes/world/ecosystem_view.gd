extends Node2D
## Observa y dibuja el EcosystemState (cuervos, animales, fuentes y restos). No guarda datos de simulación propios:
## solo conecta el estado al reloj de Simulation y lo representa.
## Usa los sprites de assets/ si existen; si no, dibuja con primitivas.

const ACTION_LABELS := {
	CrowState.Action.IDLE: "quieto",
	CrowState.Action.MOVING: "en camino",
	CrowState.Action.CONSUMING: "comiendo/bebiendo",
	CrowState.Action.RESTING: "descansando",
	CrowState.Action.DEAD: "muerto",
	CrowState.Action.EXPLORING: "explorando",
	CrowState.Action.HANDLING: "usando el pico",
}
const FOOD_COLOR := Color("4f8a3c")
## Nueces, ramitas y escondites (dibujados con primitivas).
const NUT_COLOR := Color("8a5a2b")
const NUT_SHADE := Color("5a3a1c")
const TWIG_COLOR := Color("7a5a3a")
const CACHE_COLOR := Color("4a3a28")
const WATER_COLOR := Color("3b6fb6")
const EMPTY_COLOR := Color("6b5b4b")
const TerrainLayer := preload("res://scenes/world/terrain_layer.gd")
## Tinte del terreno por estación (primavera, verano, otoño, invierno).
const SEASON_TINTS := [Color(1, 1, 1), Color(1.05, 1.0, 0.85), Color(1.1, 0.88, 0.7), Color(0.85, 0.92, 1.1)]
const NIGHT_COLOR := Color(0.32, 0.36, 0.55)

## Hoja del cuervo: cuadros de 24x24 mirando a la derecha, 4 columnas.
## Filas: 0 quieto, 1 saltitos, 2 vuelo, 3 picotear, 4 dormir, 5 muerto.
## El ancla son las patas (x=12, y=21 dentro del cuadro).
const CROW_SHEET := "res://assets/sprites/crow/crow.png"
const CROW_FRAME := Vector2(24, 24)
const CROW_ANCHOR := Vector2(12, 21)
const CROW_ROWS := {  # Action -> [fila, cuadros]
	CrowState.Action.IDLE: [0, 4],
	CrowState.Action.MOVING: [2, 4],
	CrowState.Action.EXPLORING: [2, 4],
	CrowState.Action.CONSUMING: [3, 4],
	CrowState.Action.HANDLING: [3, 4],
	CrowState.Action.RESTING: [4, 2],
	CrowState.Action.DEAD: [5, 1],
}
## Cadáver del cuervo: 4 etapas de descomposición en cuadros de 24x24.
const CROW_CORPSE := "res://assets/sprites/crow/crow_corpse.png"
## Cuánto más arriba se dibuja un cuervo posado en la copa de un árbol.
const PERCH_LIFT := Vector2(0, -14)
## Animales: filas de la hoja (ver AnimalDef.sprite_sheet).
const ANIMAL_ROWS := {  # Action -> [fila, cuadros]
	CrowState.Action.IDLE: [0, 4],
	CrowState.Action.MOVING: [1, 4],
	CrowState.Action.EXPLORING: [1, 4],
	CrowState.Action.CONSUMING: [2, 4],
	CrowState.Action.RESTING: [3, 2],
}
const ANIMAL_DEAD_ROW := 4
## Arbusto: 3 cuadros de 16x16 (lleno, a medias, vacío).
const BUSH_SHEET := "res://assets/sprites/resources/berry_bush.png"
## Arbusto por estación: 4 filas (primavera..invierno) x 3 cuadros.
const BUSH_SEASONS := "res://assets/sprites/resources/berry_bush_seasons.png"
## Árboles: cuadros de 32x32; fila = especie * 4 + estación; columnas 0-1
## vaivén con el viento y 2 tocón. El tronco está abajo al centro.
const TREES_SHEET := "res://assets/sprites/props/trees.png"
## Árbol único de respaldo (32x32) si todavía no existe la hoja de especies.
const TREE_SINGLE := "res://assets/sprites/props/tree.png"
const TREE_SHADOW := "res://assets/sprites/props/tree_shadow.png"
const TREE_FRAME := Vector2(32, 32)
## Milisegundos por cuadro del vaivén según el clima (más viento, más rápido).
const TREE_SWAY_MS := {&"storm": 220, &"rain": 420, &"snow": 650}
const TREE_SWAY_DEFAULT_MS := 800
## Sin hoja de especies: tinte de la copa por especie y por estación.
const TREE_SPECIES_TINT := [Color(1, 1, 1), Color(0.7, 0.88, 0.78), Color(1.12, 1.12, 0.92)]
const TREE_SEASON_TINT := [Color(1.05, 1.08, 1.0), Color(1, 1, 1), Color(1.3, 0.85, 0.5), Color(0.9, 0.95, 1.1)]
## Oscurecimiento por clima (multiplica la luz del día).
const WEATHER_LIGHT := {&"cloudy": Color(0.88, 0.88, 0.92), &"rain": Color(0.78, 0.8, 0.88), &"storm": Color(0.6, 0.62, 0.72), &"snow": Color(0.92, 0.94, 1.0)}
const ANIM_MS_PER_FRAME := 160
## Marcadores de 16x16: selección, celda válida, celda inválida, recuerdo.
const MARKERS := "res://assets/sprites/ui/markers.png"
## Objetos sueltos: cuadros de 8x8 (nuez, ramita, escondite, nuez en el
## pico, ramita en el pico). El ancla es el centro del cuadro.
const ITEMS_SHEET := "res://assets/sprites/props/items.png"
const ITEM_FRAME := Vector2(8, 8)
const ITEM_FRAMES := {&"nut": 0, &"twig": 1, &"cache": 2}
const ITEM_CARRY_FRAMES := {&"nut": 3, &"twig": 4}
enum Marker { SELECT, VALID, INVALID, MEMORY }

@export var setup: EcosystemSetup = preload("res://data/worlds/prototype.tres")
@export var status_label: Label
## Avisa que cambió el texto de [member status_label] (la escena lo acomoda).
signal status_updated
## Muestra radio de percepción, camino y recuerdos.
@export var debug_overlay: bool = true

var ecosystem: EcosystemState
var _terrain: Node2D
var _daylight: CanvasModulate
var _crow_tex: Texture2D
var _crow_corpse: Texture2D
## Hojas de los animales por ruta (null si el archivo todavía no existe).
var _animal_tex := {}
var _bush_tex: Texture2D
var _bush_seasons: Texture2D
var _trees_tex: Texture2D
var _tree_single: Texture2D
var _tree_shadow: Texture2D
var _weather_layer: Node2D
var _markers: Texture2D
var _items_tex: Texture2D
var _facing := {}  # crow id -> 1 (derecha) / -1 (izquierda)
var _last_pos := {}
## Posición de cada cuervo antes del último tick, para interpolar el dibujo.
var _prev_pos := {}
## Cuervo o animal seleccionado (se muestra en el HUD), null = el primer cuervo vivo.
var selected_crow: CrowState
## Fuente seleccionada, o null.
var selected_source: ResourceSource
## Celda tocada cuando no había nadie ni fuente (muestra terreno y árbol).
var selected_cell := Vector2i(-1, -1)
## Vista previa de la herramienta: celda bajo el cursor y si es válida.
var preview_pos := Vector2.INF
var preview_ok := false
## Rayos que se están dibujando: {"pos", "ms", "seed"} (solo vista).
var _strikes: Array[Dictionary] = []
const STRIKE_MS := 450
const SCORCH_MS := 4000


func _ready() -> void:
	_crow_tex = _load_optional(CROW_SHEET)
	_crow_corpse = _load_optional(CROW_CORPSE)
	_bush_tex = _load_optional(BUSH_SHEET)
	_bush_seasons = _load_optional(BUSH_SEASONS)
	_trees_tex = _load_optional(TREES_SHEET)
	_tree_single = _load_optional(TREE_SINGLE)
	_tree_shadow = _load_optional(TREE_SHADOW)
	var fx := CanvasLayer.new()
	fx.layer = 0
	add_child(fx)
	_weather_layer = WeatherLayer.new()
	fx.add_child(_weather_layer)
	_markers = _load_optional(MARKERS)
	_items_tex = _load_optional(ITEMS_SHEET)
	_terrain = TerrainLayer.new()
	_terrain.show_behind_parent = true
	add_child(_terrain)
	_daylight = CanvasModulate.new()
	add_child(_daylight)
	Simulation.world_started.connect(func(_seed): _rebuild())
	Simulation.ticked.connect(_on_ticked)
	_rebuild()


func _process(_delta: float) -> void:
	queue_redraw()  # interpolación y animación cada frame
	if not _strikes.is_empty():
		var now := Time.get_ticks_msec()
		_strikes = _strikes.filter(func(s): return now - int(s.ms) < SCORCH_MS)
		_refresh_light()


static func _load_optional(path: String) -> Texture2D:
	return load(path) if ResourceLoader.exists(path) else null


func _rebuild() -> void:
	var saved := Simulation.take_pending_save()
	if saved.is_empty():
		ecosystem = setup.build(Simulation.rng("world_layout"))
	else:
		setup = SaveGame.setup_for(saved, setup)
		ecosystem = SaveGame.restore_world(saved, setup)
	ecosystem.event_logged.connect(_on_event)
	Audio.attach_world(ecosystem)
	_terrain.grid = ecosystem.grid
	_facing.clear()
	_last_pos.clear()
	_prev_pos.clear()
	selected_crow = null
	selected_source = null
	selected_cell = Vector2i(-1, -1)
	_refresh()


func _on_ticked(tick: int) -> void:
	for crow in ecosystem.organisms():
		_prev_pos[crow.id] = crow.position
	ecosystem.step(tick)
	_refresh()


## Posición a dibujar: entre el tick anterior y el actual según el tiempo
## real acumulado, así el movimiento es fluido aunque la lógica vaya a 10 ticks/s.
func draw_position(crow: CrowState) -> Vector2:
	var prev: Vector2 = _prev_pos.get(crow.id, crow.position)
	if prev.distance_squared_to(crow.position) > 64.0 * 64.0:
		return crow.position  # salto (carga, teletransporte)
	return prev.lerp(crow.position, Simulation.clock.interpolation_alpha())


# --- Herramientas del jugador ----------------------------------------------

func select_at(pos: Vector2) -> void:
	selected_crow = ecosystem.organism_at(pos, 10.0)
	selected_source = null if selected_crow != null else ecosystem.source_at(pos, 9.0)
	selected_cell = Vector2i(-1, -1)
	if selected_crow == null and selected_source == null and ecosystem.grid != null:
		selected_cell = ecosystem.grid.world_to_cell(pos)
	_refresh()


## Pone una fuente de [param def] en la celda de [param pos]. Devuelve si pudo.
func place_source(def: ResourceDef, pos: Vector2) -> bool:
	var p := ecosystem.snap_to_cell(pos)
	if not ecosystem.can_place_source(p):
		return false
	var src := ecosystem.add_source(def, p)
	ecosystem.log_event(&"player_placed_source", {"source": src.id, "def": String(def.id), "x": p.x, "y": p.y})
	_refresh()
	return true


## Borrar: quita la fuente bajo [param pos]; si no hay, tala el árbol de la celda.
func erase_at(pos: Vector2) -> bool:
	var src := ecosystem.source_at(pos, 9.0)
	if src == null:
		var cut := ecosystem.cut_tree(pos)
		_refresh()
		return cut
	if selected_source == src:
		selected_source = null
	ecosystem.remove_source(src.id)
	_refresh()
	return true


## True si la herramienta Borrar haría algo en [param pos].
func can_erase(pos: Vector2) -> bool:
	if ecosystem.source_at(pos, 9.0) != null:
		return true
	return ecosystem.grid != null and ecosystem.grid.has_tree(ecosystem.grid.world_to_cell(pos))


## Pinta [param terrain_id] (o seca el agua con EcosystemState.DRY) en la celda de [param pos].
func paint_terrain(pos: Vector2, terrain_id: StringName) -> bool:
	var ok := ecosystem.paint_terrain(pos, terrain_id)
	if ok:
		_refresh()
	return ok


## Planta un árbol de [param species] (0 roble, 1 pino, 2 abedul) en la celda de [param pos].
func plant_tree(pos: Vector2, species: int) -> bool:
	var ok := ecosystem.plant_tree(pos, species)
	if ok:
		_refresh()
	return ok


## True si se puede soltar un organismo de [param def] en [param pos]: el cuervo
## en cualquier celda transitable; los animales solo en tierra firme.
func can_spawn(def: CrowDef, pos: Vector2) -> bool:
	if ecosystem.grid == null:
		return true
	var cell := ecosystem.grid.world_to_cell(ecosystem.snap_to_cell(pos))
	if not ecosystem.grid.is_passable(cell):
		return false
	return not (def is AnimalDef and ecosystem.grid.is_water(cell))


## Suelta un animal de [param def] en la celda de [param pos]. Su casa es ese lugar.
func spawn_animal(def: AnimalDef, pos: Vector2) -> bool:
	if not can_spawn(def, pos):
		return false
	var p := ecosystem.snap_to_cell(pos)
	var animal := ecosystem.add_animal(def, p)
	ecosystem.log_event(&"player_spawned", {"crow": animal.id, "species": String(def.species_id), "x": p.x, "y": p.y})
	selected_crow = animal
	_refresh()
	return true


func spawn_crow(pos: Vector2) -> bool:
	var p := ecosystem.snap_to_cell(pos)
	if not can_spawn(setup.crow_def, p):
		return false
	selected_crow = ecosystem.add_crow(setup.crow_def, p)
	_refresh()
	return true


## El jugador lanza un rayo en [param pos]. Mata a los que estén justo ahí;
## selecciona al primero para que se vea en la ficha. Devuelve cuántos mató.
func strike(pos: Vector2) -> int:
	var killed := ecosystem.strike_lightning(pos)
	_strikes.append({"pos": pos, "ms": Time.get_ticks_msec(), "seed": ecosystem.events.size()})
	if not killed.is_empty():
		selected_crow = killed[0]
	_refresh()
	return killed.size()


## Contenido para guardar la partida en este instante.
func capture_save() -> Dictionary:
	return SaveGame.capture(ecosystem, Simulation.get_state(), setup.resource_path)


func _exit_tree() -> void:
	Audio.detach_world(ecosystem)


func world_rect() -> Rect2:
	return ecosystem.grid.bounds() if ecosystem != null and ecosystem.grid != null else get_viewport_rect()


func _on_event(event: Dictionary) -> void:
	if not OS.is_debug_build():
		return  # en el juego exportado no se llena el registro del sistema
	match event.type:
		"crow_died", "source_discovered":
			print("[%s] %s" % [SimTime.format(event.tick), HistoryText.describe(event, ecosystem)])


func _refresh() -> void:
	queue_redraw()
	var tick := Simulation.get_tick()
	_terrain.modulate = SEASON_TINTS[SimTime.season(tick)]
	if ecosystem.climate != null:
		_weather_layer.weather = ecosystem.climate.weather
	_weather_layer.season = SimTime.season(tick)
	_refresh_light()
	if selected_crow != null and selected_crow.remains_gone:
		selected_crow = null
	for crow in ecosystem.organisms():
		var prev: Vector2 = _last_pos.get(crow.id, crow.position)
		if absf(crow.position.x - prev.x) > 0.01:
			_facing[crow.id] = signf(crow.position.x - prev.x)
		_last_pos[crow.id] = crow.position
	if status_label == null:
		return
	var lines: PackedStringArray = []
	var shown: Array = []
	if selected_crow == null:
		var living := ecosystem.living_crows()
		if not living.is_empty():
			shown = [living[0]]
	else:
		shown = [selected_crow]
	if selected_source != null:
		var sname: String = selected_source.def.display_name if selected_source.def.display_name != "" else String(selected_source.def.id)
		lines.append("%s #%d · %d/%d · %s" % [sname, selected_source.id, selected_source.amount, selected_source.def.capacity,
				"en enfriamiento" if selected_source.cooldown_left > 0 else ("vacía" if selected_source.is_empty() else "disponible")])
	if selected_cell != Vector2i(-1, -1) and ecosystem.grid != null and ecosystem.grid.in_bounds(selected_cell):
		lines.append(cell_description(selected_cell))
	var alive_count := ecosystem.living_crows().size()
	var counts: PackedStringArray = []
	if ecosystem.crows.size() > 1:
		counts.append("Cuervos vivos: %d de %d" % [alive_count, ecosystem.crows.size()])
	if not ecosystem.animals.is_empty():
		counts.append("Animales vivos: %d de %d" % [ecosystem.living_animals().size(), ecosystem.animals.size()])
	if not counts.is_empty():
		lines.append(" · ".join(counts))
	for crow in shown:
		if crow.alive:
			lines.append("%s · %s (%s) · hambre %d · sed %d · energía %d · recuerda %d" % [
				crow.name, HistoryText.intent_name(crow.intent), action_label(crow),
				crow.needs.get_value(&"hunger"),
				crow.needs.get_value(&"thirst"),
				crow.needs.get_value(&"energy"),
				crow.memory.entries.size()])
			lines.append("  " + _scores_text(crow.last_scores))
		else:
			lines.append("%s · murió de %s (%s) · %s" % [crow.name, HistoryText.need_name(crow.death_cause),
					SimTime.format(crow.death_tick), HistoryText.remains_text(crow.decomposition)])
	status_label.text = "\n".join(lines)
	status_updated.emit()


## Texto de una celda: terreno, árbol o tocón, y el pasto que queda.
func cell_description(cell: Vector2i) -> String:
	var g := ecosystem.grid
	var parts: PackedStringArray = [g.get_terrain(cell).display_name]
	if g.has_tree(cell):
		parts.append(WorldGrid.TREE_NAMES[g.tree_species(cell)])
	elif g.stumps.has(cell):
		parts.append("tocón de %s" % WorldGrid.TREE_NAMES[g.stumps[cell]].to_lower())
	if g.get_terrain(cell).id == &"grass" and ecosystem.grass_at(cell) < 0.99:
		parts.append("pasto al %d %%" % roundi(ecosystem.grass_at(cell) * 100.0))
	if g.has_tree(cell) and ecosystem.grubs_at(cell) < 0.99:
		parts.append("larvas en la corteza al %d %%" % roundi(ecosystem.grubs_at(cell) * 100.0))
	var here := {}
	for item in ecosystem.items:
		if g.world_to_cell(item.position) == cell:
			here[item.kind] = int(here.get(item.kind, 0)) + 1
	for kind in here:
		var n: int = here[kind]
		var item_name := WorldItem.display_name(kind)
		parts.append("%d %s" % [n, item_name if n == 1 else ("nueces" if kind == WorldItem.NUT else item_name + "s")])
	return " · ".join(parts)


## Capa de dibujo: 0 cuerpos, 1 en el suelo, 2 en vuelo o posados en un árbol.
func _draw_layer(o: CrowState) -> int:
	if not o.alive:
		return 0
	if o.is_perched(ecosystem):
		return 2
	if not (o is AnimalState) and (o.action == CrowState.Action.MOVING or o.action == CrowState.Action.EXPLORING):
		return 2
	return 1


## Luz del día, del clima y del destello de un rayo reciente.
func _refresh_light() -> void:
	var tick := Simulation.get_tick()
	var light := Color.WHITE.lerp(NIGHT_COLOR, _darkness(tick))
	if ecosystem.climate != null:
		light *= WEATHER_LIGHT.get(ecosystem.climate.weather, Color.WHITE)
	if not _strikes.is_empty():
		var age := Time.get_ticks_msec() - int(_strikes[-1].ms)
		if age < 160:
			light = light.lerp(Color(1.6, 1.6, 1.8), 1.0 - age / 160.0)
	_daylight.color = light


## Qué está haciendo, en palabras de su especie.
func action_label(o: CrowState) -> String:
	if o.action == CrowState.Action.MOVING or o.action == CrowState.Action.EXPLORING:
		if o is AnimalState:
			return "galopando" if o.behavior == AnimalState.BEHAVIOR_GALLOP else "caminando"
		return "volando"
	if o.action == CrowState.Action.RESTING:
		if o.is_perched(ecosystem):
			return "en un árbol"
		return "echado" if o is AnimalState else "descansando"
	if o.action == CrowState.Action.HANDLING:
		return CrowInteractions.activity_label(o)
	if o.action == CrowState.Action.CONSUMING and o is AnimalState and o.consuming_need() == &"hunger" \
			and o.behavior == AnimalState.BEHAVIOR_GRAZE:
		return "picoteando" if o.def.species_id == &"chicken" else "pastando"
	return ACTION_LABELS[o.action]


static func _scores_text(scores: Dictionary) -> String:
	var ids := scores.keys()
	ids.sort_custom(func(a, b): return scores[a] > scores[b])
	var parts: PackedStringArray = []
	for id in ids.slice(0, 4):
		parts.append("%s %.2f" % [HistoryText.intent_name(id), scores[id]])
	return " · ".join(parts)


## 0 = pleno día, 1 = noche cerrada, con amanecer (5-7 h) y atardecer (19-21 h).
static func _darkness(tick: int) -> float:
	var h := SimTime.day_fraction(tick) * 24.0
	if h < 5.0 or h >= 21.0:
		return 1.0
	if h < 7.0:
		return 1.0 - (h - 5.0) / 2.0
	if h >= 19.0:
		return (h - 19.0) / 2.0
	return 0.0


func _draw() -> void:
	if ecosystem == null:
		return
	for source in ecosystem.sources:
		_draw_source(source)
	for item in ecosystem.items:
		_draw_item(item.kind, item.position)
	if debug_overlay:
		_draw_debug()
	_draw_tree_bases()
	# Primero los cuerpos; después los que están en el suelo junto con los
	# árboles, de arriba hacia abajo (profundidad); al final los que vuelan.
	var bodies: Array = []
	for o in ecosystem.organisms():
		if not o.remains_gone:
			bodies.append([_draw_layer(o), o.position.y, o])
	if ecosystem.grid != null:
		var cs := float(ecosystem.grid.cell_size)
		for cell in ecosystem.grid.trees:
			bodies.append([1, (cell.y + 1) * cs - 2.0, cell])
	bodies.sort_custom(func(a, b): return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))
	for entry in bodies:
		var o = entry[2]
		if o is Vector2i:
			_draw_tree(o)
		elif o is AnimalState:
			_draw_animal(o)
		else:
			_draw_crow(o)
	if selected_crow != null:
		var lift := PERCH_LIFT if selected_crow.is_perched(ecosystem) else Vector2.ZERO
		_draw_selection(draw_position(selected_crow) + Vector2(0, -6) + lift)
	_draw_strikes()
	if selected_source != null and ecosystem.sources.has(selected_source):
		_draw_selection(selected_source.position)
	if preview_pos != Vector2.INF:
		if _markers != null:
			_draw_marker(Marker.VALID if preview_ok else Marker.INVALID, preview_pos)
		else:
			var cs := float(ecosystem.cell_size())
			var col := Color(1, 1, 1, 0.5) if preview_ok else Color(1, 0.2, 0.2, 0.5)
			draw_rect(Rect2(preview_pos - Vector2(cs, cs) * 0.5, Vector2(cs, cs)), col, false, 1.0)


## Sombras de los árboles y tocones: van pegados al suelo, debajo de todos.
func _draw_tree_bases() -> void:
	var g := ecosystem.grid
	if g == null:
		return
	for cell in g.trees:
		var base := _tree_base(cell)
		if _tree_shadow != null:
			draw_texture(_tree_shadow, base - Vector2(16, 8))
		else:
			_draw_ellipse(base + Vector2(1, -2), Vector2(10, 4), Color(0, 0, 0, 0.22))
	for cell in g.stumps:
		var base := _tree_base(cell)
		if _trees_tex != null:
			var season := SimTime.season(ecosystem.current_tick)
			draw_texture_rect_region(_trees_tex, Rect2(base - Vector2(16, 32), TREE_FRAME),
					Rect2(Vector2(2, g.stumps[cell] * 4 + season) * TREE_FRAME, TREE_FRAME))
		else:
			_draw_ellipse(base + Vector2(0, -2), Vector2(4, 2), Color("3b2a1d"))
			draw_rect(Rect2(base + Vector2(-3, -5), Vector2(6, 3)), Color("6b4a2e"))
			draw_rect(Rect2(base + Vector2(-2, -5), Vector2(4, 1)), Color("c9a46a"))


## Punto del suelo donde está el tronco del árbol de [param cell].
func _tree_base(cell: Vector2i) -> Vector2:
	return ecosystem.grid.cell_to_world(cell) + Vector2(0, ecosystem.grid.cell_size * 0.5)


## Árbol con vaivén según el viento, por especie y estación.
func _draw_tree(cell: Vector2i) -> void:
	var g := ecosystem.grid
	var base := _tree_base(cell)
	var species := g.tree_species(cell)
	var season := SimTime.season(ecosystem.current_tick)
	var weather: StringName = ecosystem.climate.weather if ecosystem.climate != null else &""
	var ms: int = TREE_SWAY_MS.get(weather, TREE_SWAY_DEFAULT_MS)
	var h := absi((cell.x * 92837111) ^ (cell.y * 689287499))
	@warning_ignore("integer_division")
	var sway := (Time.get_ticks_msec() / ms + h) % 2
	var dest := Rect2(base - Vector2(16, 32), TREE_FRAME)
	if _trees_tex != null:
		draw_texture_rect_region(_trees_tex, dest, Rect2(Vector2(sway, species * 4 + season) * TREE_FRAME, TREE_FRAME))
		return
	if _tree_single == null:
		draw_rect(Rect2(base + Vector2(-1, -8), Vector2(3, 8)), Color("6b4a2e"))
		draw_circle(base + Vector2(sway, -14), 7.0, Color("2f5a2c") * TREE_SPECIES_TINT[species] * TREE_SEASON_TINT[season])
		return
	# Una sola imagen: el tronco (abajo) quieto y la copa movida 1 px con el viento.
	const TRUNK_H := 10.0
	var top_h := TREE_FRAME.y - TRUNK_H
	draw_texture_rect_region(_tree_single, Rect2(dest.position + Vector2(0, top_h), Vector2(32, TRUNK_H)),
			Rect2(Vector2(0, top_h), Vector2(32, TRUNK_H)))
	var tint: Color = TREE_SPECIES_TINT[species] * TREE_SEASON_TINT[season]
	tint.a = 1.0
	draw_texture_rect_region(_tree_single, Rect2(dest.position + Vector2(sway, 0), Vector2(32, top_h)),
			Rect2(Vector2.ZERO, Vector2(32, top_h)), tint)


func _draw_ellipse(center: Vector2, radius: Vector2, color: Color) -> void:
	var pts := PackedVector2Array()
	for i in 16:
		pts.append(center + Vector2.from_angle(TAU * i / 16.0) * radius)
	draw_colored_polygon(pts, color)


func _draw_marker(marker: Marker, center: Vector2, tint := Color.WHITE) -> void:
	draw_texture_rect_region(_markers, Rect2(center.round() - Vector2(8, 8), Vector2(16, 16)),
			Rect2(int(marker) * 16, 0, 16, 16), tint)


func _draw_selection(center: Vector2) -> void:
	if _markers != null:
		_draw_marker(Marker.SELECT, center)
	else:
		draw_arc(center, 11.0, 0.0, TAU, 24, Color(1, 0.9, 0.3, 0.9), 1.0)


func _draw_source(source: ResourceSource) -> void:
	var fill: float = source.amount / source.def.capacity
	var is_food: bool = source.def.satisfies == &"hunger"
	if is_food and (_bush_tex != null or _bush_seasons != null):
		var frame := 2 if source.is_empty() else (0 if fill > 0.5 else 1)
		var tex := _bush_seasons if _bush_seasons != null else _bush_tex
		var row := SimTime.season(ecosystem.current_tick) if _bush_seasons != null else 0
		draw_texture_rect_region(tex, Rect2(source.position - Vector2(8, 8), Vector2(16, 16)),
				Rect2(frame * 16, row * 16, 16, 16))
		return
	var base := FOOD_COLOR if is_food else WATER_COLOR
	var color := EMPTY_COLOR if source.is_empty() else base
	if is_food:
		draw_circle(source.position, 3.0 + 4.0 * fill, color)
		draw_arc(source.position, 6.0, 0.0, TAU, 16, color.lightened(0.4), 1.0)
		return
	# Charca: barro alrededor y un espejo de agua que se achica al vaciarse.
	var p := source.position.round()
	_draw_ellipse(p, Vector2(7, 4.5), Color("5a4632"))
	if source.is_empty():
		_draw_ellipse(p, Vector2(5, 3), Color("6b5a44"))
		return
	var r := Vector2(6, 3.5) * (0.45 + 0.55 * fill)
	_draw_ellipse(p, r, WATER_COLOR)
	_draw_ellipse(p + Vector2(-r.x * 0.25, -r.y * 0.3), r * 0.45, WATER_COLOR.lightened(0.25))
	@warning_ignore("integer_division")
	var glint := (Time.get_ticks_msec() / 300 + source.id) % 4
	draw_rect(Rect2(p + Vector2(-2 + glint, -1), Vector2(2, 1)), Color(1, 1, 1, 0.6))


## Nuez (bolita marrón), ramita (palito) o escondite (tierra removida).
func _draw_item(kind: StringName, pos: Vector2) -> void:
	var p := pos.round()
	if _items_tex != null and ITEM_FRAMES.has(kind):
		draw_texture_rect_region(_items_tex, Rect2(p - ITEM_FRAME * 0.5, ITEM_FRAME),
				Rect2(Vector2(ITEM_FRAMES[kind], 0) * ITEM_FRAME, ITEM_FRAME))
		return
	match kind:
		WorldItem.NUT:
			_draw_ellipse(p, Vector2(2.0, 1.6), NUT_SHADE)
			_draw_ellipse(p + Vector2(0, -0.5), Vector2(1.5, 1.1), NUT_COLOR)
		WorldItem.TWIG:
			draw_line(p + Vector2(-3, 1), p + Vector2(3, -1), TWIG_COLOR, 1.0)
			draw_line(p + Vector2(1, 0), p + Vector2(2, -2), TWIG_COLOR, 1.0)
		WorldItem.CACHE:
			_draw_ellipse(p, Vector2(3.0, 1.5), Color(CACHE_COLOR, 0.6))
			draw_rect(Rect2(p + Vector2(-1, -1), Vector2(1, 1)), Color(CACHE_COLOR.darkened(0.3), 0.7))


## Lo que lleva en el pico, mirando hacia donde mira el cuervo.
func _draw_carried(kind: StringName, pos: Vector2, facing: float) -> void:
	if _items_tex == null or not ITEM_CARRY_FRAMES.has(kind):
		_draw_item(kind, pos)
		return
	draw_set_transform(pos, 0.0, Vector2(facing, 1.0))
	draw_texture_rect_region(_items_tex, Rect2(-ITEM_FRAME * 0.5, ITEM_FRAME),
			Rect2(Vector2(ITEM_CARRY_FRAMES[kind], 0) * ITEM_FRAME, ITEM_FRAME))
	draw_set_transform(Vector2.ZERO)


func _draw_debug() -> void:
	for crow in ecosystem.organisms():
		if not crow.alive:
			continue
		if selected_crow != null and crow != selected_crow:
			continue
		if crow is AnimalState and crow != selected_crow:
			continue  # con tantos animales, solo el seleccionado
		var at := draw_position(crow)
		# Recuerdos: rombo cuya opacidad es la fiabilidad.
		for entry in crow.memory.entries.values():
			var rel: float = crow.memory.reliability(entry, ecosystem.current_tick)
			var c := (FOOD_COLOR if entry.kind == &"hunger" else WATER_COLOR).lightened(0.5)
			c.a = 0.25 + 0.75 * rel
			var p: Vector2 = entry.position + Vector2(0, -11)
			if _markers != null:
				_draw_marker(Marker.MEMORY, p, Color(1, 1, 1, 0.25 + 0.75 * rel))
				continue
			draw_colored_polygon(PackedVector2Array([p + Vector2(0, -3), p + Vector2(3, 0), p + Vector2(0, 3), p + Vector2(-3, 0)]), c)
		if crow.perception_radius > 0.0:
			draw_arc(at, crow.perception_radius, 0.0, TAU, 48, Color(1, 1, 1, 0.18), 1.0)
		if not crow.path.is_empty():
			var pts := PackedVector2Array([at])
			pts.append_array(crow.path)
			draw_polyline(pts, Color(1, 1, 1, 0.35), 1.0)


func _draw_crow(crow: CrowState) -> void:
	var at := draw_position(crow)
	if not crow.alive:
		_draw_crow_corpse(crow, at)
		return
	if crow.is_perched(ecosystem):
		at += PERCH_LIFT
	if _crow_tex == null:
		var color := Color.BLACK if crow.alive else Color(0.4, 0.4, 0.4)
		draw_circle(at, 3.0, color)
		if not crow.alive:
			draw_line(at + Vector2(-4, -4), at + Vector2(4, 4), Color.DARK_RED, 1.0)
			draw_line(at + Vector2(-4, 4), at + Vector2(4, -4), Color.DARK_RED, 1.0)
		return
	var row_info: Array = CROW_ROWS.get(crow.action, [0, 4])
	if crow.action == CrowState.Action.MOVING and crow.path.size() <= 1 \
			and crow.position.distance_to(crow.path_goal) < 24.0:
		row_info = [1, 4]  # tramo final: saltitos en el suelo
	@warning_ignore("integer_division")
	var frame := (Time.get_ticks_msec() / ANIM_MS_PER_FRAME + crow.id) % int(row_info[1])
	var src := Rect2(Vector2(frame, row_info[0]) * CROW_FRAME, CROW_FRAME)
	var facing: float = _facing.get(crow.id, 1.0)
	draw_set_transform(at.round(), 0.0, Vector2(facing, 1.0))
	draw_texture_rect_region(_crow_tex, Rect2(-CROW_ANCHOR, CROW_FRAME), src)
	draw_set_transform(Vector2.ZERO)
	if crow.carrying != &"":
		# En la punta del pico (más abajo cuando picotea o manipula algo).
		var beak := Vector2(9.0, -8.0) if row_info[0] == 3 else Vector2(8.0, -12.0)
		_draw_carried(crow.carrying, at.round() + Vector2(beak.x * facing, beak.y), facing)


## Etapa del cadáver (0 fresco, 1 hinchado, 2 restos, 3 huesos).
static func corpse_stage(o: CrowState) -> int:
	return clampi(int(o.decomposition * 4.0), 0, 3)


func _draw_crow_corpse(crow: CrowState, at: Vector2) -> void:
	var stage := corpse_stage(crow)
	var fade := 1.0 - maxf(0.0, crow.decomposition - 0.85) / 0.15  # se desvanece al final
	if _crow_corpse != null:
		var facing: float = _facing.get(crow.id, 1.0)
		draw_set_transform(at.round(), 0.0, Vector2(facing, 1.0))
		draw_texture_rect_region(_crow_corpse, Rect2(-CROW_ANCHOR, CROW_FRAME),
				Rect2(Vector2(stage, 0) * CROW_FRAME, CROW_FRAME), Color(1, 1, 1, fade))
		draw_set_transform(Vector2.ZERO)
		return
	if _crow_tex != null and stage < 2:
		# Sin hoja de cadáver: el cuadro de muerto, cada vez más oscuro.
		var tint := Color(1, 1, 1).lerp(Color(0.55, 0.6, 0.45), crow.decomposition * 2.0)
		var src := Rect2(Vector2(0, 5) * CROW_FRAME, CROW_FRAME)
		draw_set_transform(at.round(), 0.0, Vector2(_facing.get(crow.id, 1.0), 1.0))
		draw_texture_rect_region(_crow_tex, Rect2(-CROW_ANCHOR, CROW_FRAME), src, tint)
		draw_set_transform(Vector2.ZERO)
		return
	_draw_placeholder_corpse(at, 4.0, Color(0.13, 0.14, 0.2), stage, fade)


func _animal_texture(def: AnimalDef) -> Texture2D:
	if def.sprite_sheet == "":
		return null
	if not _animal_tex.has(def.sprite_sheet):
		_animal_tex[def.sprite_sheet] = _load_optional(def.sprite_sheet)
	return _animal_tex[def.sprite_sheet]


func _draw_animal(a: AnimalState) -> void:
	var def := a.def as AnimalDef
	var at := draw_position(a)
	if a.alive and a.is_perched(ecosystem):
		at += PERCH_LIFT  # la gallina duerme en una rama
	var facing: float = _facing.get(a.id, 1.0)
	var tex := _animal_texture(def)
	var size := Vector2(def.frame_size)
	if tex != null:
		var row := ANIMAL_DEAD_ROW
		var frame := corpse_stage(a)
		var tint := Color.WHITE
		if a.alive:
			var info: Array = ANIMAL_ROWS.get(a.action, [0, 4])
			row = info[0]
			var ms := ANIM_MS_PER_FRAME
			if a.behavior == AnimalState.BEHAVIOR_GALLOP:
				@warning_ignore("integer_division")
				ms = ANIM_MS_PER_FRAME / 2
			@warning_ignore("integer_division")
			frame = (Time.get_ticks_msec() / ms + a.id) % int(info[1])
		else:
			tint.a = 1.0 - maxf(0.0, a.decomposition - 0.85) / 0.15
		draw_set_transform(at.round(), 0.0, Vector2(facing, 1.0))
		draw_texture_rect_region(tex, Rect2(-def.sprite_anchor, size), Rect2(Vector2(frame, row) * size, size), tint)
		draw_set_transform(Vector2.ZERO)
		return
	_draw_placeholder_animal(a, def, at, facing)


## Marcador provisorio mientras no exista la hoja del animal: cuerpo, cabeza y patas.
func _draw_placeholder_animal(a: AnimalState, def: AnimalDef, at: Vector2, facing: float) -> void:
	var w := float(def.frame_size.x) * 0.55
	var h := float(def.frame_size.y) * 0.28
	if not a.alive:
		var fade := 1.0 - maxf(0.0, a.decomposition - 0.85) / 0.15
		_draw_placeholder_corpse(at, w * 0.5, def.fallback_color, corpse_stage(a), fade)
		return
	var lying := a.action == CrowState.Action.RESTING
	var bob := 0.0
	if a.action == CrowState.Action.MOVING or a.action == CrowState.Action.EXPLORING:
		@warning_ignore("integer_division")
		bob = float((Time.get_ticks_msec() / 120 + a.id) % 2)
	var leg := 0.0 if lying else h * 0.9
	var body := Rect2(at + Vector2(-w * 0.5, -leg - h - bob), Vector2(w, h))
	if not lying:
		for x: float in [0.2, 0.8]:
			var lx: float = body.position.x + body.size.x * x
			draw_line(Vector2(lx, body.end.y), Vector2(lx, at.y), def.fallback_accent, 1.0)
	draw_rect(body, def.fallback_color)
	draw_rect(Rect2(body.position + Vector2(w * 0.3, 1), Vector2(w * 0.25, h * 0.5)), def.fallback_accent)
	var eating := a.action == CrowState.Action.CONSUMING
	var head_y := body.end.y - h * 0.3 if eating else body.position.y - h * 0.3
	var head_x := body.end.x if facing > 0 else body.position.x - h * 0.8
	draw_rect(Rect2(Vector2(head_x, head_y), Vector2(h * 0.8, h * 0.8)), def.fallback_color.darkened(0.15))
	draw_rect(body.grow(0.5), Color(0.1, 0.11, 0.15, 0.8), false, 1.0)


## Cadáver provisorio: bulto que se oscurece, se achica y queda en huesos.
func _draw_placeholder_corpse(at: Vector2, r: float, base: Color, stage: int, fade: float) -> void:
	var bone := Color("d6cfae", fade)
	if stage >= 3:
		draw_line(at + Vector2(-r, -1), at + Vector2(r, -1), bone, 1.0)
		for i in 3:
			var x := -r * 0.5 + r * 0.5 * i
			draw_line(at + Vector2(x, -3), at + Vector2(x, 1), bone, 1.0)
		return
	var col := base.lerp(Color(0.33, 0.3, 0.2), stage / 2.0)
	col.a = fade
	var rr := r * (1.0 - 0.2 * stage)
	draw_colored_polygon(PackedVector2Array([at + Vector2(-rr, 0), at + Vector2(-rr * 0.6, -rr * 0.6),
			at + Vector2(rr * 0.6, -rr * 0.6), at + Vector2(rr, 0)]), col)
	if stage >= 1:
		draw_line(at + Vector2(-rr * 0.5, -rr * 0.4), at + Vector2(rr * 0.5, -rr * 0.4), bone, 1.0)
	if stage == 1:
		# Moscas.
		var t := Time.get_ticks_msec() / 200.0
		for i in 3:
			draw_rect(Rect2(at + Vector2(cos(t + i * 2.1) * rr, -rr - 2 + sin(t * 1.3 + i) * 2), Vector2(1, 1)), Color(0.1, 0.1, 0.1, fade))


## Rayo: zigzag desde el cielo hasta el punto, resplandor y quemadura que se borra.
func _draw_strikes() -> void:
	var now := Time.get_ticks_msec()
	for s in _strikes:
		var age := now - int(s.ms)
		var p: Vector2 = s.pos
		var burn := 1.0 - float(age) / SCORCH_MS
		draw_circle(p, 5.0, Color(0.12, 0.1, 0.08, 0.55 * burn))
		if age >= STRIKE_MS:
			continue
		var t := 1.0 - float(age) / STRIKE_MS
		var rng := RandomNumberGenerator.new()
		@warning_ignore("integer_division")
		rng.seed = int(s.seed) * 7919 + (age / 70)  # titila
		var pts := PackedVector2Array()
		var top := p + Vector2(rng.randf_range(-30, 30), -260)
		var steps := 12
		for i in steps + 1:
			var k := float(i) / steps
			var q := top.lerp(p, k)
			if i > 0 and i < steps:
				q.x += rng.randf_range(-9, 9)
			pts.append(q)
		draw_polyline(pts, Color(0.75, 0.8, 1.0, 0.5 * t), 5.0)
		draw_polyline(pts, Color(1, 1, 1, t), 2.0)
		draw_circle(p, 10.0 * t, Color(1, 1, 0.85, 0.6 * t))
