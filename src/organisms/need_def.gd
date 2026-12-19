class_name NeedDef
extends Resource
## Definición (datos) de una necesidad fisiológica.
## El valor representa la reserva disponible: max_value = satisfecha, 0 = muerte.

@export var id: StringName = &""
@export var max_value: float = 100.0
@export var initial_value: float = 100.0
## Cuánto baja la reserva en cada tick, en reposo.
@export var decay_per_tick: float = 0.1
## Por debajo de este valor la necesidad se considera urgente.
@export var urgent_threshold: float = 40.0
## Por encima de este valor el organismo deja de atenderla.
@export var satisfied_threshold: float = 95.0
