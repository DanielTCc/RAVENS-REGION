class_name ActionDef
extends Resource
## Acción candidata del decisor por utilidad. Su puntaje es el producto de sus
## consideraciones (con compensación por cantidad) por [member weight].
## [member behavior] indica qué conducta ejecuta el organismo al elegirla.

@export var id: StringName = &""
@export var behavior: StringName = &""
@export var param: StringName = &""
@export_range(0.0, 2.0, 0.01) var weight: float = 1.0
## Multiplicador cuando es la acción en curso. Negativo = usar el del BrainDef.
@export var momentum: float = -1.0
@export var considerations: Array[ConsiderationDef] = []
