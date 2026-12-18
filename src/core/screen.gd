extends Node
## Autoload "Screen": adapta el tamaño base de la vista a la orientación.
##
## La ventana usa estiramiento "canvas_items" con escala entera y aspecto
## "expand": el pixel art se agranda en múltiplos exactos (se ve nítido), el
## texto se dibuja a la resolución real y la vista llena toda la pantalla sin
## barras. En vertical el tamaño base pasa a 360x640 para que la escala no
## quede chica en un teléfono.

signal layout_changed(portrait: bool)

const LANDSCAPE := Vector2i(640, 360)
const PORTRAIT := Vector2i(360, 640)

var portrait := false


func _ready() -> void:
	get_tree().root.size_changed.connect(_update)
	_update()


func _update() -> void:
	var root := get_tree().root
	var win := root.size
	var p := win.y > win.x
	var base := PORTRAIT if p else LANDSCAPE
	if root.content_scale_size != base:
		root.content_scale_size = base
	if p != portrait:
		portrait = p
		layout_changed.emit(p)


## Tamaño visible actual en unidades de juego.
func view_size() -> Vector2:
	return get_tree().root.get_visible_rect().size
