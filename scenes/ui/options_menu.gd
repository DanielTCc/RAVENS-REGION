extends PanelContainer
## Menú de opciones (se usa en la pantalla de inicio y en la pausa).

signal closed

const SPEED_NAMES := ["En pausa", "x1", "x2", "x5", "x20", "x50"]


func _init() -> void:
	theme = UiTheme.get_theme()
	add_theme_stylebox_override("panel", UiTheme.menu_panel_style())
	mouse_filter = Control.MOUSE_FILTER_STOP
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	add_child(box)
	var title := UiTheme.plain_label("Opciones", 14)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	if not OS.has_feature("mobile"):
		box.add_child(_check("Pantalla completa", "fullscreen"))
	box.add_child(_check("Mostrar visión, caminos y recuerdos", "show_debug"))
	box.add_child(_check("La cámara sigue al cuervo seleccionado", "camera_follow"))
	box.add_child(_check("Mostrar sugerencias de herramientas", "show_hints"))
	var row := HBoxContainer.new()
	row.add_child(UiTheme.plain_label("Velocidad al empezar", 10))
	var speed := OptionButton.new()
	speed.focus_mode = Control.FOCUS_NONE
	speed.add_theme_font_size_override("font_size", 10)
	for i in SPEED_NAMES.size():
		speed.add_item(SPEED_NAMES[i], i)
	speed.select(Settings.start_speed)
	speed.item_selected.connect(func(i): Settings.set_option("start_speed", i))
	speed.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(speed)
	box.add_child(row)
	var back := UiTheme.menu_button("Volver")
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back.pressed.connect(func(): hide(); closed.emit())
	box.add_child(back)


func _check(text: String, key: String) -> CheckBox:
	var c := CheckBox.new()
	c.text = text
	c.focus_mode = Control.FOCUS_NONE
	c.add_theme_font_size_override("font_size", 10)
	c.button_pressed = Settings.get(key)
	c.toggled.connect(func(on): Settings.set_option(key, on))
	return c


func open() -> void:
	show()
	_center()


func _center() -> void:
	reset_size()
	position = (get_viewport_rect().size - size) * 0.5
