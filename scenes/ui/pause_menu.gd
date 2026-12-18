extends Control
## Menú de pausa: detiene la simulación mientras está abierto.

signal resume_requested
signal new_world_requested
signal main_menu_requested
signal save_requested(slot: int)
signal load_requested(slot: int)

const OptionsMenu := preload("res://scenes/ui/options_menu.gd")
const SaveSlotsMenu := preload("res://scenes/ui/save_slots_menu.gd")

var _panel: PanelContainer
var _options: PanelContainer
## Lista de ranuras (pública para que la escena muestre el resultado).
var slots: PanelContainer


func _init() -> void:
	theme = UiTheme.get_theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", UiTheme.menu_panel_style())
	add_child(_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	_panel.add_child(box)
	var title := UiTheme.plain_label("Pausa", 14)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	for item in [
		["Continuar", func(): resume_requested.emit()],
		["Guardar partida", _show_slots.bind(SaveSlotsMenu.Mode.SAVE)],
		["Cargar partida", _show_slots.bind(SaveSlotsMenu.Mode.LOAD)],
		["Opciones", _show_options],
		["Nuevo mundo", func(): new_world_requested.emit()],
		["Menú principal", func(): main_menu_requested.emit()],
		["Salir del juego", func(): get_tree().quit()],
	]:
		var b := UiTheme.menu_button(item[0])
		b.pressed.connect(item[1])
		box.add_child(b)
	_options = OptionsMenu.new()
	_options.hide()
	_options.closed.connect(func(): _panel.show())
	add_child(_options)
	slots = SaveSlotsMenu.new()
	slots.hide()
	slots.closed.connect(func(): _panel.show())
	slots.slot_chosen.connect(func(slot):
		if slots.mode == SaveSlotsMenu.Mode.SAVE:
			save_requested.emit(slot)
		else:
			load_requested.emit(slot))
	add_child(slots)


func open() -> void:
	position = Vector2.ZERO
	size = get_viewport_rect().size
	show()
	_options.hide()
	slots.hide()
	_panel.show()
	_panel.reset_size()
	_panel.position = (get_viewport_rect().size - _panel.size) * 0.5


func _show_slots(mode) -> void:
	_panel.hide()
	slots.open(mode)


func _show_options() -> void:
	_panel.hide()
	_options.open()
