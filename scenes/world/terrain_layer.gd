extends Node2D
## Dibuja la cuadrícula de terreno. Solo se redibuja al cambiar el mundo.
## Usa assets/tilesets/terrain.png (4 variantes por fila, filas según
## TerrainDef.atlas_row) si existe; si no, colores de respaldo.

const TILESET_PATH := "res://assets/tilesets/terrain.png"
const VARIANTS := 4
const TREE_PATH := "res://assets/sprites/props/tree.png"

var grid: WorldGrid:
	set(value):
		grid = value
		queue_redraw()

var _atlas: Texture2D
var _tree: Texture2D


func _ready() -> void:
	if ResourceLoader.exists(TILESET_PATH):
		_atlas = load(TILESET_PATH)
	if ResourceLoader.exists(TREE_PATH):
		_tree = load(TREE_PATH)


func _draw() -> void:
	if grid == null:
		return
	var size := Vector2(grid.cell_size, grid.cell_size)
	for y in grid.height:
		for x in grid.width:
			var cell := Vector2i(x, y)
			var t := grid.get_terrain(cell)
			var rect := Rect2(Vector2(x, y) * size, size)
			if _atlas != null:
				var variant := _variant(cell)
				draw_texture_rect_region(_atlas, rect, Rect2(Vector2(variant, t.atlas_row) * size, size))
			else:
				draw_rect(rect, t.color.lightened(0.04 * _variant(cell)))
	_draw_trees()


## Árboles decorativos en parte del bosque (no afectan la simulación).
func _draw_trees() -> void:
	if _tree == null:
		return
	for y in grid.height:
		for x in grid.width:
			if grid.get_terrain(Vector2i(x, y)).id != &"forest_floor":
				continue
			if absi((x * 92837111) ^ (y * 689287499)) % 5 != 0:
				continue
			var base := grid.cell_to_world(Vector2i(x, y)) + Vector2(0, grid.cell_size * 0.5)
			draw_texture(_tree, base - Vector2(16, 32))


## Variante estable por celda (no consume RNG de la simulación).
static func _variant(cell: Vector2i) -> int:
	var h := (cell.x * 73856093) ^ (cell.y * 19349663)
	return absi(h) % VARIANTS
