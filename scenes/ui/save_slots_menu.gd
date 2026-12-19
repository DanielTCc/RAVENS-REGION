extends PanelContainer
## Lista de ranuras de partida, para guardar o para cargar.
## Se usa en la pantalla de inicio (cargar) y en el menú de pausa (las dos cosas).

signal slot_chosen(slot: int)
signal closed

enum Mode { SAVE, LOAD }
## Columnas de ui/save_icons.png.
enum SaveIcon { SAVE, LOAD, DELETE }

var mode: Mode = Mode.LOAD
var _title: Label
var _list: VBoxContainer
var _status: Label
var _confirm_slot := -1
var _confirm_delete := -1
var _icons: Texture2D


func _init() -> void:
	theme = UiTheme.get_theme()
	_icons = UiTheme.load_ui("save_icons.png")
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
	Audio.play_ui(&"ui_open")
	mode = open_mode
	_title.text = "Guardar partida" if mode == Mode.SAVE else "Cargar partida"
	_confirm_slot = -1
	_confirm_delete = -1
	_status.text = ""
	refresh()
	show()


## Vuelve a leer las ranuras del disco.
func refresh() -> void:
	for child in _list.get_children():
		child.queue_free()
	for i in SaveGame.SLOT_COUNT:
		var info := SaveGame.slot_info(i)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 3)
		_list.add_child(row)
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var bs := UiTheme.icon_button_size()
		b.custom_minimum_size = Vector2(minf(300, get_viewport_rect().size.x - bs - 40), maxf(30, bs))
		b.add_theme_font_size_override("font_size", UiTheme.fs(9))
		b.icon = UiTheme.icon(_icons, SaveIcon.SAVE if mode == Mode.SAVE else SaveIcon.LOAD)
		b.text = "Ranura %d · %s" % [i + 1, info.text]
		b.disabled = mode == Mode.LOAD and not info.ok
		b.pressed.connect(_on_slot_pressed.bind(i, info))
		row.add_child(b)
		var del := Button.new()
		del.focus_mode = Control.FOCUS_NONE
		del.custom_minimum_size = Vector2(bs, maxf(30, bs))
		del.icon = UiTheme.icon(_icons, SaveIcon.DELETE)
		del.expand_icon = UiTheme.touch()
		del.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		if del.icon == null:
			del.text = "X"
		del.tooltip_text = "Borrar"
		del.disabled = info.empty
		del.pressed.connect(_on_delete_pressed.bind(i))
		row.add_child(del)
	_center.call_deferred()


## Mensaje bajo la lista (por ejemplo "Partida guardada").
func show_status(text: String) -> void:
	_status.text = text
	_center.call_deferred()


func _on_slot_pressed(slot: int, info: Dictionary) -> void:
	# Pisar una partida pide un segundo toque en la misma ranura.
	if mode == Mode.SAVE and not info.empty and _confirm_slot != slot:
		_confirm_slot = slot
		_confirm_delete = -1
		show_status("La ranura %d ya tiene una partida.\nToca otra vez para reemplazarla." % (slot + 1))
		return
	_confirm_slot = -1
	_confirm_delete = -1
	slot_chosen.emit(slot)


func _on_delete_pressed(slot: int) -> void:
	# Borrar también pide un segundo toque en la misma ranura.
	_confirm_slot = -1
	if _confirm_delete != slot:
		_confirm_delete = slot
		show_status("Toca otra vez la papelera para borrar la ranura %d." % (slot + 1))
		return
	_confirm_delete = -1
	SaveGame.delete_slot(slot)
	Audio.play_ui(&"ui_delete")
	refresh()
	show_status("Ranura %d borrada." % (slot + 1))


func _center() -> void:
	UiTheme.keep_centered(self)
