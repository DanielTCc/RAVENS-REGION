extends Node2D
## Observa y dibuja el EcosystemState. No guarda datos de simulación propios:
## solo conecta el estado al reloj de Simulation y lo representa.
## Usa los sprites de assets/ si existen; si no, dibuja con primitivas.

const ACTION_LABELS := {
	CrowState.Action.IDLE: "quieto",
	CrowState.Action.MOVING: "volando",
	CrowState.Action.CONSUMING: "comiendo/bebiendo",
	CrowState.Action.RESTING: "descansando",
	CrowState.Action.DEAD: "muerto",
	CrowState.Action.EXPLORING: "explorando",
}
const FOOD_COLOR := Color("4f8a3c")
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
	CrowState.Action.RESTING: [4, 2],
	CrowState.Action.DEAD: [5, 1],
}
## Arbusto: 3 cuadros de 16x16 (lleno, a medias, vacío).
const BUSH_SHEET := "res://assets/sprites/resources/berry_bush.png"
## Arbusto por estación: 4 filas (primavera..invierno) x 3 cuadros.
const BUSH_SEASONS := "res://assets/sprites/resources/berry_bush_seasons.png"
## Oscurecimiento por clima (multiplica la luz del día).
const WEATHER_LIGHT := {&"cloudy": Color(0.88, 0.88, 0.92), &"rain": Color(0.78, 0.8, 0.88), &"storm": Color(0.6, 0.62, 0.72), &"snow": Color(0.92, 0.94, 1.0)}
const ANIM_MS_PER_FRAME := 160
## Marcadores de 16x16: selección, celda válida, celda inválida, recuerdo.
const MARKERS := "res://assets/sprites/ui/markers.png"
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
var _bush_tex: Texture2D
var _bush_seasons: Texture2D
var _weather_layer: Node2D
var _markers: Texture2D
var _facing := {}  # crow id -> 1 (derecha) / -1 (izquierda)
var _last_pos := {}
## Posición de cada cuervo antes del último tick, para interpolar el dibujo.
var _prev_pos := {}
## Cuervo seleccionado (se muestra en el HUD), null = el primero vivo.
var selected_crow: CrowState
## Fuente seleccionada, o null.
var selected_source: ResourceSource
## Vista previa de la herramienta: celda bajo el cursor y si es válida.
var preview_pos := Vector2.INF
var preview_ok := false


func _ready() -> void:
	_crow_tex = _load_optional(CROW_SHEET)
	_bush_tex = _load_optional(BUSH_SHEET)
	_bush_seasons = _load_optional(BUSH_SEASONS)
	var fx := CanvasLayer.new()
	fx.layer = 0
	add_child(fx)
	_weather_layer = WeatherLayer.new()
	fx.add_child(_weather_layer)
	_markers = _load_optional(MARKERS)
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
	_refresh()


func _on_ticked(tick: int) -> void:
	for crow in ecosystem.crows:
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
	selected_crow = ecosystem.crow_at(pos, 10.0)
	selected_source = null if selected_crow != null else ecosystem.source_at(pos, 9.0)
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


func erase_at(pos: Vector2) -> bool:
	var src := ecosystem.source_at(pos, 9.0)
	if src == null:
		return false
	if selected_source == src:
		selected_source = null
	ecosystem.remove_source(src.id)
	_refresh()
	return true


func spawn_crow(pos: Vector2) -> bool:
	var p := ecosystem.snap_to_cell(pos)
	if ecosystem.grid != null and not ecosystem.grid.is_passable(ecosystem.grid.world_to_cell(p)):
		return false
	selected_crow = ecosystem.add_crow(setup.crow_def, p)
	_refresh()
	return true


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
	var light := Color.WHITE.lerp(NIGHT_COLOR, _darkness(tick))
	if ecosystem.climate != null:
		light *= WEATHER_LIGHT.get(ecosystem.climate.weather, Color.WHITE)
		_weather_layer.weather = ecosystem.climate.weather
	_weather_layer.season = SimTime.season(tick)
	_daylight.color = light
	for crow in ecosystem.crows:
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
	var alive_count := ecosystem.living_crows().size()
	if ecosystem.crows.size() > 1:
		lines.append("Cuervos vivos: %d de %d" % [alive_count, ecosystem.crows.size()])
	for crow in shown:
		if crow.alive:
			lines.append("%s · %s (%s) · hambre %d · sed %d · energía %d · recuerda %d" % [
				crow.name, HistoryText.intent_name(crow.intent), ACTION_LABELS[crow.action],
				crow.needs.get_value(&"hunger"),
				crow.needs.get_value(&"thirst"),
				crow.needs.get_value(&"energy"),
				crow.memory.entries.size()])
			lines.append("  " + _scores_text(crow.last_scores))
		else:
			lines.append("%s · murió de %s (%s)" % [crow.name, HistoryText.need_name(crow.death_cause), SimTime.format(crow.death_tick)])
	status_label.text = "\n".join(lines)
	status_updated.emit()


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
	if debug_overlay:
		_draw_debug()
	for crow in ecosystem.crows:
		_draw_crow(crow)
	if selected_crow != null:
		_draw_selection(draw_position(selected_crow) + Vector2(0, -6))
	if selected_source != null and ecosystem.sources.has(selected_source):
		_draw_selection(selected_source.position)
	if preview_pos != Vector2.INF:
		if _markers != null:
			_draw_marker(Marker.VALID if preview_ok else Marker.INVALID, preview_pos)
		else:
			var cs := float(ecosystem.cell_size())
			var col := Color(1, 1, 1, 0.5) if preview_ok else Color(1, 0.2, 0.2, 0.5)
			draw_rect(Rect2(preview_pos - Vector2(cs, cs) * 0.5, Vector2(cs, cs)), col, false, 1.0)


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


func _draw_debug() -> void:
	for crow in ecosystem.crows:
		if not crow.alive:
			continue
		if selected_crow != null and crow != selected_crow:
			continue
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
