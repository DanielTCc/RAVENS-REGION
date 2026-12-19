extends Node2D
## Dibuja el suelo en tres pasadas: los tiles base (este nodo), el agua
## animada ([WaterLayer]) y los bordes entre terrenos ([EdgeLayer]). La base y
## los bordes solo se redibujan cuando cambia el mundo; el agua, unas 4 veces
## por segundo. Los árboles los dibuja EcosystemView, ordenados con los animales.
##
## Usa assets/tilesets/terrain.png (4 variantes por fila, filas según
## TerrainDef.atlas_row) si existe; si no, colores de respaldo. Igual con
## water_anim.png y terrain_edges.png: sin ellos se dibujan efectos simples.

const TILESET_PATH := "res://assets/tilesets/terrain.png"
const WATER_PATH := "res://assets/tilesets/water_anim.png"
const EDGES_PATH := "res://assets/tilesets/terrain_edges.png"
const VARIANTS := 4
## Cuadros por segundo del agua animada.
const WATER_FPS := 4.0
const WATER_FRAMES := 4

var grid: WorldGrid:
	set(value):
		if grid != null and grid.changed.is_connected(_on_grid_changed):
			grid.changed.disconnect(_on_grid_changed)
		grid = value
		if grid != null:
			grid.changed.connect(_on_grid_changed)
		_on_grid_changed()

var _atlas: Texture2D
var _water: WaterLayer
var _edges: EdgeLayer


func _ready() -> void:
	if ResourceLoader.exists(TILESET_PATH):
		_atlas = load(TILESET_PATH)
	_water = WaterLayer.new()
	_water.layer = self
	add_child(_water)
	_edges = EdgeLayer.new()
	_edges.layer = self
	add_child(_edges)
	_on_grid_changed()


func _on_grid_changed() -> void:
	queue_redraw()
	if _water != null:
		_water.queue_redraw()
	if _edges != null:
		_edges.queue_redraw()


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


## Variante estable por celda (no consume RNG de la simulación).
static func _variant(cell: Vector2i) -> int:
	return _hash(cell) % VARIANTS


static func _hash(cell: Vector2i) -> int:
	return WorldGrid.cell_hash(cell)


## Agua animada: cada celda de agua avanza sus cuadros con un desfase propio.
class WaterLayer extends Node2D:
	var layer: Node2D
	var _tex: Texture2D
	var _frame := -1

	func _ready() -> void:
		if ResourceLoader.exists(WATER_PATH):
			_tex = load(WATER_PATH)

	func _process(_delta: float) -> void:
		var f := int(Time.get_ticks_msec() / (1000.0 / WATER_FPS))
		if f != _frame:
			_frame = f
			queue_redraw()

	func _draw() -> void:
		var grid: WorldGrid = layer.grid
		if grid == null:
			return
		var cs := float(grid.cell_size)
		for y in grid.height:
			for x in grid.width:
				var cell := Vector2i(x, y)
				var t := grid.get_terrain(cell)
				if t.water_row < 0:
					continue
				var h := WorldGrid.cell_hash(cell)
				var frame := (_frame + h) % WATER_FRAMES
				var at := Vector2(x, y) * cs
				if _tex != null:
					draw_texture_rect_region(_tex, Rect2(at, Vector2(cs, cs)),
							Rect2(frame * cs, t.water_row * cs, cs, cs))
				else:
					_draw_shimmer(at, cs, h, frame, t.water_row)

	## Sin hoja de agua: destellos de 1 px que se corren con el oleaje.
	func _draw_shimmer(at: Vector2, cs: float, h: int, frame: int, row: int) -> void:
		var col := Color(1, 1, 1, 0.22 if row == 0 else 0.12)
		for i in 2:
			var k := (h >> (i * 5)) & 31
			var px := float((k + frame * 2) % int(cs - 3))
			var py := float(((k >> 2) + i * 7) % int(cs - 2))
			draw_rect(Rect2(at + Vector2(px, py), Vector2(3, 1)), col)
		if frame == (h % WATER_FRAMES):
			draw_rect(Rect2(at + Vector2(h % int(cs - 1), (h >> 4) % int(cs - 1)), Vector2(1, 1)), Color(1, 1, 1, 0.45))


## Bordes: el terreno de mayor prioridad se derrama sobre su vecino.
## Con terrain_edges.png usa la máscara de vecinos (N=1, E=2, S=4, O=8) y las
## esquinas interiores; sin ella dibuja un borde irregular de 1 a 3 px.
class EdgeLayer extends Node2D:
	const DIRS := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
	## Diagonales NE, SE, SO, NO y los dos lados que las forman.
	const CORNERS := [[Vector2i(1, -1), 0, 1], [Vector2i(1, 1), 1, 2], [Vector2i(-1, 1), 2, 3], [Vector2i(-1, -1), 3, 0]]
	var layer: Node2D
	var _tex: Texture2D

	func _ready() -> void:
		if ResourceLoader.exists(EDGES_PATH):
			_tex = load(EDGES_PATH)

	func _draw() -> void:
		var grid: WorldGrid = layer.grid
		if grid == null:
			return
		var order := grid.terrains.duplicate()
		order.sort_custom(func(a: TerrainDef, b: TerrainDef): return a.edge_priority < b.edge_priority)
		for y in grid.height:
			for x in grid.width:
				var cell := Vector2i(x, y)
				var own := grid.get_terrain(cell)
				for t: TerrainDef in order:
					if t.edge_priority > own.edge_priority:
						_draw_cell_edges(grid, cell, t)

	func _draw_cell_edges(grid: WorldGrid, cell: Vector2i, t: TerrainDef) -> void:
		var side := []
		var mask := 0
		for i in 4:
			var n := grid.get_terrain(cell + DIRS[i])
			side.append(n == t)
			if n == t:
				mask |= 1 << i
		var cs := float(grid.cell_size)
		var at := Vector2(cell) * cs
		if mask != 0:
			if _tex != null:
				draw_texture_rect_region(_tex, Rect2(at, Vector2(cs, cs)), Rect2(mask * cs, t.atlas_row * cs, cs, cs))
			else:
				for i in 4:
					if side[i]:
						_rough_edge(at, cs, i, t.color, WorldGrid.cell_hash(cell) + i * 31)
		for c in CORNERS:
			if side[c[1]] or side[c[2]] or grid.get_terrain(cell + c[0]) != t:
				continue
			if _tex != null:
				draw_texture_rect_region(_tex, Rect2(at, Vector2(cs, cs)),
						Rect2((16 + CORNERS.find(c)) * cs, t.atlas_row * cs, cs, cs))
			else:
				var corner := at + Vector2(cs - 2 if c[0].x > 0 else 0, cs - 2 if c[0].y > 0 else 0)
				draw_rect(Rect2(corner, Vector2(2, 2)), t.color)

	## Franja irregular del color del vecino sobre el lado [param side] (0 N, 1 E, 2 S, 3 O).
	func _rough_edge(at: Vector2, cs: float, side: int, col: Color, h: int) -> void:
		for k in int(cs):
			var depth := 1 + ((h >> (k % 13)) ^ k * 7) % 3
			match side:
				0: draw_rect(Rect2(at + Vector2(k, 0), Vector2(1, depth)), col)
				1: draw_rect(Rect2(at + Vector2(cs - depth, k), Vector2(depth, 1)), col)
				2: draw_rect(Rect2(at + Vector2(k, cs - depth), Vector2(1, depth)), col)
				3: draw_rect(Rect2(at + Vector2(0, k), Vector2(depth, 1)), col)
