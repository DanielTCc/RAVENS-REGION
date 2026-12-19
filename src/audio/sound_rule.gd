class_name SoundRule
extends Resource
## Cuándo suena una señal: un tipo de evento de la simulación y, si hace
## falta, condiciones sobre sus datos. Las condiciones se comparan como texto
## y pueden usar los datos que agrega el director: "source_def" (arbusto,
## charca...) y "species" (especie del organismo).

@export var event_type: StringName
## Clave -> valor que el evento debe tener, por ejemplo {"need": "thirst"}.
@export var conditions: Dictionary = {}
@export var cue: SoundCue


func matches(context: Dictionary) -> bool:
	if String(context.get("type", "")) != String(event_type):
		return false
	for key in conditions:
		if str(context.get(key, "")) != str(conditions[key]):
			return false
	return true
