class_name SoundCue
extends Resource
## Un sonido con sus variantes. Toma todos los archivos <carpeta>/<prefijo>_<n>
## (.wav u .ogg, n desde 1) que existan, así que sumar una variante es solo
## agregar el archivo con el número siguiente. Si no hay ninguno, no suena.

## Nombre para pedirlo desde el código (por ejemplo &"ui_click").
@export var id: StringName
@export_dir var folder: String = "res://assets/audio/sfx"
@export var prefix: String = ""
## Variantes cargadas a mano (se suman a las encontradas en la carpeta).
@export var streams: Array[AudioStream] = []
## Bus: Music, Ambience, SFX o UI.
@export var bus: StringName = &"SFX"
@export_range(-40.0, 12.0, 0.5) var volume_db: float = 0.0
## Variación aleatoria de volumen, en dB hacia abajo.
@export_range(0.0, 12.0, 0.5) var volume_jitter_db: float = 1.5
@export_range(0.25, 4.0, 0.01) var pitch_min: float = 0.95
@export_range(0.25, 4.0, 0.01) var pitch_max: float = 1.05
## Mayor prioridad puede ocupar la voz de un sonido de menor prioridad.
@export_range(0, 3) var priority: int = 1
## Suena también a x20 y x50 (muertes, cambio de estación, truenos).
@export var important: bool = false
## Copias de este sonido sonando a la vez.
@export_range(1, 16) var max_instances: int = 3
## Segundos mínimos entre dos repeticiones.
@export_range(0.0, 10.0, 0.05) var cooldown: float = 0.08
## Si suena en una posición del mundo (baja con la distancia).
@export var positional: bool = true
## Distancia en unidades del mundo a partir de la cual no se escucha.
@export var max_distance: float = 420.0

const MAX_VARIANTS := 32
const EXTENSIONS := ["wav", "ogg"]

var _cache: Array[AudioStream] = []
var _scanned := false


## Variantes disponibles (se buscan una sola vez).
func get_streams() -> Array[AudioStream]:
	if not _scanned:
		_scanned = true
		_cache = streams.duplicate()
		if prefix != "":
			for n in range(1, MAX_VARIANTS + 1):
				var found := false
				for ext in EXTENSIONS:
					var path := "%s/%s_%d.%s" % [folder, prefix, n, ext]
					if ResourceLoader.exists(path):
						var s := load(path) as AudioStream
						if s != null:
							_cache.append(s)
							found = true
						break
				if not found:
					break
	return _cache


func has_streams() -> bool:
	return not get_streams().is_empty()


## Vuelve a buscar archivos (por ejemplo, después de importar sonidos nuevos).
func rescan() -> void:
	_scanned = false
