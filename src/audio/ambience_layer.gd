class_name AmbienceLayer
extends Resource
## Una capa de ambiente en bucle y cuándo suena. Listas vacías = siempre.

enum TimeOfDay { ANY, DAY, NIGHT }

@export var id: StringName
@export_file("*.ogg", "*.wav") var path: String = ""
@export_range(-40.0, 12.0, 0.5) var volume_db: float = -6.0
## Índices de SimTime.Season (0 primavera ... 3 invierno).
@export var seasons: Array[int] = []
## Ids de clima (clear, cloudy, rain, snow, storm).
@export var weathers: Array[StringName] = []
@export var time_of_day: TimeOfDay = TimeOfDay.ANY

var _stream: AudioStream
var _loaded := false


func matches(season: int, weather: StringName, is_night: bool) -> bool:
	if not seasons.is_empty() and not seasons.has(season):
		return false
	if not weathers.is_empty() and not weathers.has(weather):
		return false
	match time_of_day:
		TimeOfDay.DAY:
			return not is_night
		TimeOfDay.NIGHT:
			return is_night
	return true


## El archivo en bucle, o null si todavía no existe.
func get_stream() -> AudioStream:
	if not _loaded:
		_loaded = true
		if path != "" and ResourceLoader.exists(path):
			_stream = load(path) as AudioStream
			AudioLoop.set_loop(_stream, true)
	return _stream
