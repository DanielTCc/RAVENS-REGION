class_name SoundBank
extends Resource
## Conjunto de reglas de sonido. Hay un banco general y cada especie puede
## tener el suyo (CrowDef.sound_bank), que se consulta primero.

@export var rules: Array[SoundRule] = []
@export var states: Array[StateSound] = []
## Señales que se piden por nombre desde el código (interfaz, truenos...).
@export var named: Array[SoundCue] = []


## Primera señal cuya regla coincide con el evento, o null.
func cue_for(context: Dictionary) -> SoundCue:
	for rule in rules:
		if rule != null and rule.cue != null and rule.matches(context):
			return rule.cue
	return null


func cue_named(cue_id: StringName) -> SoundCue:
	for cue in named:
		if cue != null and cue.id == cue_id:
			return cue
	return null
