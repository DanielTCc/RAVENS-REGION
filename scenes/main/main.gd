extends Node2D
## Escena de arranque: muestra el estado del reloj. Placeholder hasta tener mundo.

@onready var _label: Label = $HUD/TimeLabel


func _ready() -> void:
	Simulation.ticked.connect(_on_ticked)
	_on_ticked(Simulation.get_tick())


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_accept"):
		Simulation.clock.paused = not Simulation.clock.paused
	elif event.is_action_pressed("ui_right"):
		Simulation.clock.time_scale = minf(Simulation.clock.time_scale * 2.0, 64.0)
	elif event.is_action_pressed("ui_left"):
		Simulation.clock.time_scale = maxf(Simulation.clock.time_scale / 2.0, 0.25)
	else:
		return
	_on_ticked(Simulation.get_tick())


func _on_ticked(tick: int) -> void:
	_label.text = "%s\nTick %d · x%s · semilla %d%s" % [
		SimTime.format(tick),
		tick,
		Simulation.clock.time_scale,
		Simulation.random.world_seed,
		" · PAUSA" if Simulation.clock.paused else "",
	]
