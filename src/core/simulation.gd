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
## Partida cargada que la vista del mundo todavía no tomó (ver [method take_pending_save]).
var _pending_save: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	start(_seed_from_cmdline())


## (Re)inicia el mundo con una semilla. Reinicia el reloj a tick 0.
func start(world_seed: int) -> void:
	_pending_save = {}
	clock = SimClock.new()
	random = SimRng.new(world_seed)
	world_started.emit(world_seed)


## Retoma una partida leída con [method SaveGame.parse]: restaura el reloj y
## los flujos aleatorios y deja el mundo para que la vista lo reconstruya.
func load_game(save_data: Dictionary) -> void:
	var state := SaveGame.simulation_state(save_data)
	clock = SimClock.new()
	random = SimRng.new()
	set_state(state)
	_pending_save = save_data
	world_started.emit(random.world_seed)


## Devuelve la partida pendiente de reconstruir (vacía si no hay) y la olvida.
func take_pending_save() -> Dictionary:
	var data := _pending_save
	_pending_save = {}
	return data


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
