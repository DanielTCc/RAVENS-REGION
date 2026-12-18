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
}
const FOOD_COLOR := Color("4f8a3c")
const WATER_COLOR := Color("3b6fb6")
const EMPTY_COLOR := Color("6b5b4b")

@export var setup: EcosystemSetup = preload("res://data/worlds/prototype.tres")
@export var status_label: Label

var ecosystem: EcosystemState


func _ready() -> void:
	Simulation.world_started.connect(func(_seed): _rebuild())
	Simulation.ticked.connect(_on_ticked)
	_rebuild()


func _rebuild() -> void:
	ecosystem = setup.build(Simulation.rng("world_layout"))
	ecosystem.event_logged.connect(_on_event)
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


func _draw() -> void:
	if ecosystem == null:
		return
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
