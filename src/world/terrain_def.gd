class_name TerrainDef
extends Resource
## Definición (datos) de un tipo de terreno de la cuadrícula lógica.

@export var id: StringName = &""
@export var display_name: String = ""
## Si es false, ningún organismo puede ocupar ni atravesar la celda (acantilado, roca).
@export var passable: bool = true
## Costo relativo de atravesar la celda (1 = normal). Lo usa la navegación y
## divide la velocidad de movimiento.
@export_range(0.1, 20.0, 0.1) var move_cost: float = 1.0
## Multiplicador del radio de percepción de quien está en la celda (bosque < 1).
@export_range(0.0, 2.0, 0.05) var visibility: float = 1.0
## Fila del atlas assets/tilesets/terrain.png (4 variantes por fila).
@export var atlas_row: int = 0
## Color de respaldo cuando no hay tileset.
@export var color: Color = Color.MAGENTA
## Agua: ningún animal duerme ni descansa en estas celdas.
@export var is_water: bool = false
## Árboles: 1 de cada N celdas de este terreno tiene un árbol (0 = ninguno).
## Los árboles son lugares para dormir de los animales que vuelan.
@export var tree_one_in: int = 0
## Prioridad de los bordes: el terreno de mayor prioridad se derrama sobre
## las celdas vecinas (roca > pasto > bosque > tierra > arena > agua).
@export var edge_priority: int = 0
## Fila de assets/tilesets/water_anim.png para el agua (-1 = no es agua animada).
@export var water_row: int = -1
