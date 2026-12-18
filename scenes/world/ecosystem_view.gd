extends Node2D
## Observa y dibuja el EcosystemState. No guarda datos de simulación propios:
## solo conecta el estado al reloj de Simulation y lo representa.
## Dibujo provisional con primitivas hasta tener sprites.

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

@export var setup: EcosystemSetup = preload("res://data/worlds/prototype.tres")
@export var status_label: Label

var ecosystem: EcosystemState
var _terrain: Node2D
var _daylight: CanvasModulate


func _ready() -> void:
	_terrain = TerrainLayer.new()
	_terrain.show_behind_parent = true
	add_child(_terrain)
	_daylight = CanvasModulate.new()
	add_child(_daylight)
	Simulation.world_started.connect(func(_seed): _rebuild())
	Simulation.ticked.connect(_on_ticked)
	_rebuild()


func _rebuild() -> void:
	ecosystem = setup.build(Simulation.rng("world_layout"))
	ecosystem.event_logged.connect(_on_event)
	_terrain.grid = ecosystem.grid
	_refresh()


func _on_ticked(tick: int) -> void:
	ecosystem.step(tick)
	_refresh()


func _on_event(event: Dictionary) -> void:
	if event.type == "crow_died":
		print("[tick %d] %s murió por %s tras %d ticks" % [
			event.tick, event.name, event.cause, event.age_ticks])


func _refresh() -> void:
	queue_redraw()
	var tick := Simulation.get_tick()
	_terrain.modulate = SEASON_TINTS[SimTime.season(tick)]
	_daylight.color = Color.WHITE.lerp(NIGHT_COLOR, _darkness(tick))
	if status_label == null:
		return
	var lines: PackedStringArray = []
	for crow in ecosystem.crows:
		if crow.alive:
			lines.append("%s · %s · hambre %d · sed %d · energía %d" % [
				crow.name, ACTION_LABELS[crow.action],
				crow.needs.get_value(&"hunger"),
				crow.needs.get_value(&"thirst"),
				crow.needs.get_value(&"energy")])
		else:
			lines.append("%s · murió por %s (tick %d)" % [crow.name, crow.death_cause, crow.death_tick])
	status_label.text = "\n".join(lines)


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
	for crow in ecosystem.crows:
		if not crow.alive:
			continue
		# Recuerdos: rombo cuya opacidad es la fiabilidad.
		for entry in crow.memory.entries.values():
			var rel: float = crow.memory.reliability(entry, ecosystem.current_tick)
			var c := FOOD_COLOR if entry.kind == &"hunger" else WATER_COLOR
			c = c.lightened(0.5)
			c.a = 0.25 + 0.75 * rel
			var p: Vector2 = entry.position + Vector2(0, -11)
			draw_colored_polygon(PackedVector2Array([p + Vector2(0, -3), p + Vector2(3, 0), p + Vector2(0, 3), p + Vector2(-3, 0)]), c)
	for crow in ecosystem.crows:
		if crow.alive and crow.perception_radius > 0.0:
			draw_arc(crow.position, crow.perception_radius, 0.0, TAU, 48, Color(1, 1, 1, 0.18), 1.0)
		if crow.alive and not crow.path.is_empty():
			var pts := PackedVector2Array([crow.position])
			pts.append_array(crow.path)
			draw_polyline(pts, Color(1, 1, 1, 0.35), 1.0)
	for source in ecosystem.sources:
		var fill: float = source.amount / source.def.capacity
		var base := FOOD_COLOR if source.def.satisfies == &"hunger" else WATER_COLOR
		var color := EMPTY_COLOR if source.is_empty() else base
		draw_circle(source.position, 3.0 + 5.0 * fill, color)
		draw_arc(source.position, 8.0, 0.0, TAU, 16, base, 1.0)
	for crow in ecosystem.crows:
		var color := Color.BLACK if crow.alive else Color(0.4, 0.4, 0.4)
		draw_circle(crow.position, 3.0, color)
		if not crow.alive:
			draw_line(crow.position + Vector2(-4, -4), crow.position + Vector2(4, 4), Color.DARK_RED, 1.0)
			draw_line(crow.position + Vector2(-4, 4), crow.position + Vector2(4, -4), Color.DARK_RED, 1.0)
