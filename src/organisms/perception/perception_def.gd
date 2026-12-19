class_name PerceptionDef
extends Resource
## Parámetros (datos) de la percepción de una especie.

## Radio de visión de día, en unidades de mundo.
@export var radius: float = 96.0
## Multiplicador del radio durante la noche.
@export_range(0.0, 1.0, 0.05) var night_multiplier: float = 0.45
## Cada cuántos ticks se percibe el entorno (1 = siempre).
@export var interval_ticks: int = 1
