class_name BrainDef
extends Resource
## Decisor por utilidad definido por datos: lista de acciones y ajustes.

@export var actions: Array[ActionDef] = []
## Multiplicador del puntaje de la acción en curso (evita cambiar de idea
## por diferencias mínimas).
@export var momentum: float = 1.3
## Ruido aleatorio máximo sumado a cada puntaje (rompe empates, da variedad).
@export_range(0.0, 0.2, 0.005) var noise: float = 0.01
