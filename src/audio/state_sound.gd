class_name StateSound
extends Resource
## Sonido ligado a lo que está haciendo un organismo (su acción): al empezar,
## al terminar o de vez en cuando mientras dura.

enum Trigger { ENTER, EXIT, WHILE }

## Valor de CrowState.Action (0 quieto, 1 moviéndose, 2 comiendo/bebiendo,
## 3 descansando, 5 explorando).
@export var action: int = 0
@export var trigger: Trigger = Trigger.WHILE
## Solo mientras consume esta necesidad (vacío = cualquiera).
@export var need: StringName = &""
@export var cue: SoundCue
## Para WHILE: segundos reales entre repeticiones, al azar entre los dos.
@export var interval_min: float = 4.0
@export var interval_max: float = 10.0


func applies_to(organism_action: int, organism_need: StringName) -> bool:
	return organism_action == action and (need == &"" or need == organism_need)
