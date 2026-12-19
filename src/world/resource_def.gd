class_name ResourceDef
extends Resource
## Definición (datos) de una fuente de recursos del mundo: arbusto, charca, etc.

@export var id: StringName = &""
## Nombre que ve el jugador.
@export var display_name: String = ""
## Necesidad que satisface este recurso (por ejemplo &"hunger" o &"thirst").
@export var satisfies: StringName = &""
@export var capacity: float = 100.0
@export var initial_amount: float = 100.0
## Cantidad que se regenera en cada tick, hasta capacity.
@export var regen_per_tick: float = 0.05
## Ticks sin regenerar después de agotarse por completo.
@export var depleted_cooldown_ticks: int = 200
## Cuánto vale una unidad del recurso al consumirla, en puntos de necesidad.
@export var nutrition_per_unit: float = 1.0
## Terrenos (ids de TerrainDef) donde puede aparecer al generar el mundo.
@export var spawn_terrains: Array[StringName] = []
