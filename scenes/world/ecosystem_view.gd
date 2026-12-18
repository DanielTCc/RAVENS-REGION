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
const INTENT_LABELS := {
	&"seek_hunger": "buscar comida",
	&"seek_thirst": "buscar agua",
	&"rest": "descansar",
	&"sleep": "dormir",
	&"explore": "explorar",
	&"idle": "nada",
	&"": "-",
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
const TREE_SPRITE := "res://assets/sprites/props/tree.png"
const ANIM_MS_PER_FRAME := 160

@export var setup: EcosystemSetup = preload("res://data/worlds/prototype.tres")
@export var status_label: Label
## Muestra radio de percepción, camino y recuerdos.
@export var debug_overlay: bool = true

var ecosystem: EcosystemState
var _terrain: Node2D
var _daylight: CanvasModulate
var _crow_tex: Texture2D
var _bush_tex: Texture2D
var _tree_tex: Texture2D
var _facing := {}  # crow id -> 1 (derecha) / -1 (izquierda)
var _last_pos := {}


func _ready() -> void:
	_crow_tex = _load_optional(CROW_SHEET)
	_bush_tex = _load_optional(BUSH_SHEET)
	_tree_tex = _load_optional(TREE_SPRITE)
	_terrain = TerrainLayer.new()
	_terrain.show_behind_parent = true
	add_child(_terrain)
	_daylight = CanvasModulate.new()
	add_child(_daylight)
	Simulation.world_started.connect(func(_seed): _rebuild())
	Simulation.ticked.connect(_on_ticked)
	_rebuild()


func _process(_delta: float) -> void:
	if _crow_tex != null:
		queue_redraw()  # animación de sprites


static func _load_optional(path: String) -> Texture2D:
	return load(path) if ResourceLoader.exists(path) else null


func _rebuild() -> void:
	ecosystem = setup.build(Simulation.rng("world_layout"))
	ecosystem.event_logged.connect(_on_event)
	_terrain.grid = ecosystem.grid
	_facing.clear()
	_last_pos.clear()
	_refresh()


func _on_ticked(tick: int) -> void:
	ecosystem.step(tick)
	_refresh()


func _on_event(event: Dictionary) -> void:
	match event.type:
		"crow_died":
			print("[tick %d] %s murió por %s tras %d ticks" % [
				event.tick, event.name, event.cause, event.age_ticks])
		"source_discovered":
			print("[tick %d] cuervo %d descubrió %s en (%d, %d)" % [
				event.tick, event.crow, event.kind, event.x, event.y])


func _refresh() -> void:
	queue_redraw()
	var tick := Simulation.get_tick()
	_terrain.modulate = SEASON_TINTS[SimTime.season(tick)]
	_daylight.color = Color.WHITE.lerp(NIGHT_COLOR, _darkness(tick))
	for crow in ecosystem.crows:
		var prev: Vector2 = _last_pos.get(crow.id, crow.position)
		if absf(crow.position.x - prev.x) > 0.01:
			_facing[crow.id] = signf(crow.position.x - prev.x)
		_last_pos[crow.id] = crow.position
	if status_label == null:
		return
	var lines: PackedStringArray = []
	for crow in ecosystem.crows:
		if crow.alive:
			lines.append("%s · %s (%s) · hambre %d · sed %d · energía %d · recuerda %d" % [
				crow.name, INTENT_LABELS.get(crow.intent, String(crow.intent)), ACTION_LABELS[crow.action],
				crow.needs.get_value(&"hunger"),
				crow.needs.get_value(&"thirst"),
				crow.needs.get_value(&"energy"),
				crow.memory.entries.size()])
			lines.append("  " + _scores_text(crow.last_scores))
		else:
			lines.append("%s · murió por %s (tick %d)" % [crow.name, crow.death_cause, crow.death_tick])
	status_label.text = "\n".join(lines)
	status_label.size.y = 0
	status_label.position.y = get_viewport_rect().size.y - status_label.get_combined_minimum_size().y - 2


static func _scores_text(scores: Dictionary) -> String:
	var ids := scores.keys()
	ids.sort_custom(func(a, b): return scores[a] > scores[b])
	var parts: PackedStringArray = []
	for id in ids.slice(0, 4):
		parts.append("%s %.2f" % [INTENT_LABELS.get(id, String(id)), scores[id]])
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
	_draw_trees()
	for source in ecosystem.sources:
		_draw_source(source)
	if debug_overlay:
		_draw_debug()
	for crow in ecosystem.crows:
		_draw_crow(crow)


## Árboles decorativos en parte del bosque (no afectan la simulación).
func _draw_trees() -> void:
	var g := ecosystem.grid
	if g == null or _tree_tex == null:
		return
	for y in g.height:
		for x in g.width:
			var cell := Vector2i(x, y)
			if g.get_terrain(cell).id != &"forest_floor":
				continue
			if absi((x * 92837111) ^ (y * 689287499)) % 5 != 0:
				continue
			var base := g.cell_to_world(cell) + Vector2(0, g.cell_size * 0.5)
			draw_texture(_tree_tex, base - Vector2(16, 32))


func _draw_source(source: ResourceSource) -> void:
	var fill: float = source.amount / source.def.capacity
	var is_food: bool = source.def.satisfies == &"hunger"
	if is_food and _bush_tex != null:
		var frame := 2 if source.is_empty() else (0 if fill > 0.5 else 1)
		draw_texture_rect_region(_bush_tex, Rect2(source.position - Vector2(8, 8), Vector2(16, 16)),
				Rect2(frame * 16, 0, 16, 16))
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
		# Recuerdos: rombo cuya opacidad es la fiabilidad.
		for entry in crow.memory.entries.values():
			var rel: float = crow.memory.reliability(entry, ecosystem.current_tick)
			var c := (FOOD_COLOR if entry.kind == &"hunger" else WATER_COLOR).lightened(0.5)
			c.a = 0.25 + 0.75 * rel
			var p: Vector2 = entry.position + Vector2(0, -11)
			draw_colored_polygon(PackedVector2Array([p + Vector2(0, -3), p + Vector2(3, 0), p + Vector2(0, 3), p + Vector2(-3, 0)]), c)
		if crow.perception_radius > 0.0:
			draw_arc(crow.position, crow.perception_radius, 0.0, TAU, 48, Color(1, 1, 1, 0.18), 1.0)
		if not crow.path.is_empty():
			var pts := PackedVector2Array([crow.position])
			pts.append_array(crow.path)
			draw_polyline(pts, Color(1, 1, 1, 0.35), 1.0)


func _draw_crow(crow: CrowState) -> void:
	if _crow_tex == null:
		var color := Color.BLACK if crow.alive else Color(0.4, 0.4, 0.4)
		draw_circle(crow.position, 3.0, color)
		if not crow.alive:
			draw_line(crow.position + Vector2(-4, -4), crow.position + Vector2(4, 4), Color.DARK_RED, 1.0)
			draw_line(crow.position + Vector2(-4, 4), crow.position + Vector2(4, -4), Color.DARK_RED, 1.0)
		return
	var row_info: Array = CROW_ROWS.get(crow.action, [0, 4])
	if crow.action == CrowState.Action.MOVING and crow.path.size() <= 1 \
			and crow.position.distance_to(crow.path_goal) < 24.0:
		row_info = [1, 4]  # tramo final: saltitos en el suelo
	var frame := (Time.get_ticks_msec() / ANIM_MS_PER_FRAME + crow.id) % int(row_info[1])
	var src := Rect2(Vector2(frame, row_info[0]) * CROW_FRAME, CROW_FRAME)
	var facing: float = _facing.get(crow.id, 1.0)
	draw_set_transform(crow.position.round(), 0.0, Vector2(facing, 1.0))
	draw_texture_rect_region(_crow_tex, Rect2(-CROW_ANCHOR, CROW_FRAME), src)
	draw_set_transform(Vector2.ZERO)
