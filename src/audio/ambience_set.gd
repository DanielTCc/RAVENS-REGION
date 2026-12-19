class_name AmbienceSet
extends Resource
## Todas las capas de ambiente; suenan a la vez las que coinciden.

@export var layers: Array[AmbienceLayer] = []
## Segundos del fundido al entrar o salir una capa.
@export var fade_time: float = 2.0


func active_layers(season: int, weather: StringName, is_night: bool) -> Array[AmbienceLayer]:
	var out: Array[AmbienceLayer] = []
	for layer in layers:
		if layer != null and layer.matches(season, weather, is_night):
			out.append(layer)
	return out
