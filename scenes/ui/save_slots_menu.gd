extends PanelContainer
## Lista de ranuras de partida, para guardar o para cargar.
## Se usa en la pantalla de inicio (cargar) y en el menú de pausa (las dos cosas).

signal slot_chosen(slot: int)
signal closed

enum Mode { SAVE, LOAD }

var mode: Mode = Mode.LOAD
var _title: Label
var _list: VBoxContainer
var _status: Label
var _confirm_slot := -1


func _init() -> void:
	theme = UiTheme.get_theme()
	add_theme_stylebox_override("panel", UiTheme.menu_panel_style())
	mouse_filter = Control.MOUSE_FILTER_STOP
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	add_child(box)
	_title = UiTheme.plain_label("", 14)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_title)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 3)
	box.add_child(_list)
	_status = UiTheme.plain_label("", 9)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_status)
	var back := UiTheme.menu_button("Volver")
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back.pressed.connect(func(): hide(); closed.emit())
	box.add_child(back)


func open(open_mode: Mode) -> void:
	mode = open_mode
	_title.text = "Guardar partida" if mode == Mode.SAVE else "Cargar partida"
	_confirm_slot = -1
	_status.text = ""
	refresh()
	show()


## Vuelve a leer las ranuras del disco.
func refresh() -> void:
	for child in _list.get_children():
		child.queue_free()
	for i in SaveGame.SLOT_COUNT:
		var info := SaveGame.slot_info(i)
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(300, 30)
		b.add_theme_font_size_override("font_size", 9)
		b.text = "Ranura %d · %s" % [i + 1, info.text]
		b.disabled = mode == Mode.LOAD and not info.ok
		b.pressed.connect(_on_slot_pressed.bind(i, info))
		_list.add_child(b)
	_center.call_deferred()


## Mensaje bajo la lista (por ejemplo "Partida guardada").
func show_status(text: String) -> void:
	_status.text = text
	_center.call_deferred()


func _on_slot_pressed(slot: int, info: Dictionary) -> void:
	# Pisar una partida pide un segundo toque en la misma ranura.
	if mode == Mode.SAVE and not info.empty and _confirm_slot != slot:
		_confirm_slot = slot
		show_status("La ranura %d ya tiene una partida.\nToca otra vez para reemplazarla." % (slot + 1))
		return
	_confirm_slot = -1
	slot_chosen.emit(slot)


func _center() -> void:
	reset_size()
	position = (get_viewport_rect().size - size) * 0.5
