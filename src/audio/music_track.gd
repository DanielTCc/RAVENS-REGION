class_name MusicTrack
extends Resource
## Un tema musical y el contexto en que suena (menu, day, night, winter...).

@export var context: StringName = &"day"
@export_file("*.ogg") var path: String = ""
@export_range(-40.0, 12.0, 0.5) var volume_db: float = -4.0

var _stream: AudioStream
var _loaded := false


func get_stream() -> AudioStream:
	if not _loaded:
		_loaded = true
		if path != "" and ResourceLoader.exists(path):
			_stream = load(path) as AudioStream
			AudioLoop.set_loop(_stream, context == &"menu")
	return _stream
