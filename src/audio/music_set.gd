class_name MusicSet
extends Resource
## La música: temas por contexto y silencio entre uno y otro.

@export var tracks: Array[MusicTrack] = []
@export var fade_time: float = 1.5
## Silencio entre temas durante la partida (segundos, al azar entre los dos).
@export var gap_min: float = 30.0
@export var gap_max: float = 90.0


## Un tema del contexto (al azar si hay varios) que ya tenga archivo, o null.
func pick(context: StringName, rng: RandomNumberGenerator) -> MusicTrack:
	var options: Array[MusicTrack] = []
	for t in tracks:
		if t != null and t.context == context and t.get_stream() != null:
			options.append(t)
	if options.is_empty():
		return null
	return options[rng.randi_range(0, options.size() - 1)]
