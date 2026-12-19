class_name CrowDef
extends Resource
## Definición (datos) de la especie cuervo. Ningún nodo guarda estos valores.

@export var species_id: StringName = &"crow"
@export var needs: Array[NeedDef] = []
@export var perception: PerceptionDef
@export var memory: MemoryDef
## Decisor por utilidad. Si es null se usa la regla mínima de necesidades.
@export var brain: BrainDef
## Necesidad que se recupera descansando.
@export var rest_need: StringName = &"energy"
## Puntos de energía recuperados por tick al descansar.
@export var rest_recovery_per_tick: float = 0.6
## Velocidad de movimiento en unidades de mundo por tick.
@export var move_speed: float = 2.0
## Gasto extra de energía por tick mientras se mueve.
@export var move_energy_cost_per_tick: float = 0.05
## Unidades que puede consumir por tick al comer o beber.
@export var intake_per_tick: float = 2.0
## Mientras come o bebe, la carencia percibida no baja de este valor hasta
## saciarse (entrada need_drive del decisor): así no deja la comida a medias.
@export_range(0.0, 1.0, 0.05) var consume_commitment: float = 0.6
## Horas antes del anochecer en que empieza a prever lo que gastará durante
## la noche (come y bebe de más antes de dormir). 0 = no anticipa.
@export var forecast_hours: float = 3.0
## Distancia a la que puede consumir un recurso.
@export var reach_distance: float = 4.0
## Sonidos de la especie (se consultan antes que el banco general). Opcional.
@export var sound_bank: SoundBank


func get_need(id: StringName) -> NeedDef:
	for need in needs:
		if need.id == id:
			return need
	return null
