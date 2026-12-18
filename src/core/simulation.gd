extends Node
## Autoload "Simulation": dueño del reloj y del RNG del mundo.
##
## Los sistemas del mundo se conectan a [signal ticked] y nunca usan delta de
## frame para lógica. Para aleatoriedad piden un flujo con [method rng]:
##     Simulation.ticked.connect(_on_tick)
##     var rng := Simulation.rng("crow_needs")
##
## Semilla: --seed=N en los argumentos de usuario (godot -- --seed=42),
## o DEFAULT_SEED si no se indica.

## Se emite una vez por tick simulado, en orden, con el número de tick (>= 1).
signal ticked(tick: int)
## Se emite al iniciar o reiniciar el mundo con una semilla.
signal world_started(world_seed: int)

const DEFAULT_SEED := 20261218

var clock := SimClock.new()
var random := SimRng.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	start(_seed_from_cmdline())


## (Re)inicia el mundo con una semilla. Reinicia el reloj a tick 0.
func start(world_seed: int) -> void:
	clock = SimClock.new()
	random = SimRng.new(world_seed)
	world_started.emit(world_seed)


func _process(delta: float) -> void:
	step(clock.consume(delta))


## Simula [param count] ticks inmediatamente, sin depender de frames.
func step(count: int = 1) -> void:
	for i in count:
		ticked.emit(clock.advance_tick())


## Atajo a [method SimRng.stream].
func rng(stream_name: String) -> RandomNumberGenerator:
	return random.stream(stream_name)


func get_tick() -> int:
	return clock.tick


func get_state() -> Dictionary:
	return {"clock": clock.get_state(), "rng": random.get_state()}


func set_state(state: Dictionary) -> void:
	clock.set_state(state.get("clock", {}))
	random.set_state(state.get("rng", {}))


func _seed_from_cmdline() -> int:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seed="):
			return int(arg.trim_prefix("--seed="))
	return DEFAULT_SEED
