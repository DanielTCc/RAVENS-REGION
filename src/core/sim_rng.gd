class_name SimRng
extends RefCounted
## RNG determinista con semilla de mundo y flujos independientes por sistema.
##
## Cada sistema pide su propio flujo con [method stream] ("weather", "crow_ai",
## etc.). La semilla de cada flujo se deriva de la semilla del mundo y del nombre,
## así agregar o quitar un sistema no altera la secuencia de los demás.
## Misma semilla + mismos ticks = misma historia.

var world_seed: int = 0
var _streams: Dictionary = {}  # String -> RandomNumberGenerator


func _init(seed_value: int = 0) -> void:
	world_seed = seed_value


## Devuelve el flujo con ese nombre, creándolo si no existe.
func stream(stream_name: String) -> RandomNumberGenerator:
	if not _streams.has(stream_name):
		var rng := RandomNumberGenerator.new()
		rng.seed = derive_seed(world_seed, stream_name)
		_streams[stream_name] = rng
	return _streams[stream_name]


## Semilla estable a partir de la semilla del mundo y un nombre.
## Usa FNV-1a de 32 bits propio para no depender de hash() del motor,
## que puede cambiar entre versiones de Godot.
static func derive_seed(base_seed: int, stream_name: String) -> int:
	var h := 0x811C9DC5
	for b in stream_name.to_utf8_buffer():
		h = ((h ^ b) * 0x01000193) & 0xFFFFFFFF
	return base_seed ^ (h << 31) ^ h


func get_state() -> Dictionary:
	var streams := {}
	for stream_name in _streams:
		streams[stream_name] = _streams[stream_name].state
	return {"world_seed": world_seed, "streams": streams}


func set_state(state: Dictionary) -> void:
	world_seed = int(state.get("world_seed", 0))
	_streams.clear()
	var streams: Dictionary = state.get("streams", {})
	for stream_name in streams:
		stream(stream_name).state = int(streams[stream_name])
