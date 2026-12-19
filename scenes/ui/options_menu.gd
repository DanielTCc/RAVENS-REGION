extends PanelContainer
## Menú de opciones (se usa en la pantalla de inicio y en la pausa).

signal closed

const SPEED_NAMES := ["En pausa", "x1", "x2", "x5", "x20", "x50"]
const VOLUMES := [
	["Volumen general", "volume_master"],
	["Música", "volume_music"],
	["Ambiente", "volume_ambience"],
	["Efectos", "volume_sfx"],
	["Interfaz", "volume_ui"],
]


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
	box.add_child(_check("La cámara sigue al cuervo o animal seleccionado", "camera_follow"))
	box.add_child(_check("Mostrar sugerencias de herramientas", "show_hints"))
	var row := HBoxContainer.new()
	row.add_child(UiTheme.plain_label("Velocidad al empezar", 10))
	var speed := OptionButton.new()
	speed.focus_mode = Control.FOCUS_NONE
	speed.add_theme_font_size_override("font_size", UiTheme.fs(10))
	for i in SPEED_NAMES.size():
		speed.add_item(SPEED_NAMES[i], i)
	speed.select(Settings.start_speed)
	speed.item_selected.connect(func(i): Settings.set_option("start_speed", i))
	speed.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(speed)
	box.add_child(row)
	box.add_child(HSeparator.new())
	for v in VOLUMES:
		box.add_child(_slider(v[0], v[1]))
	var back := UiTheme.menu_button("Volver")
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back.pressed.connect(func(): hide(); closed.emit())
	box.add_child(back)


func _check(text: String, key: String) -> CheckBox:
	var c := CheckBox.new()
	c.text = text
	c.focus_mode = Control.FOCUS_NONE
	c.add_theme_font_size_override("font_size", UiTheme.fs(10))
	c.button_pressed = Settings.get(key)
	c.toggled.connect(func(on): Settings.set_option(key, on))
	return c


## Fila con nombre, deslizador de 0 a 100 % y el valor.
func _slider(text: String, key: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	var label := UiTheme.plain_label(text, 10)
	label.custom_minimum_size.x = 100
	row.add_child(label)
	var slider := HSlider.new()
	slider.min_value = 0
	slider.max_value = 100
	slider.step = 5
	slider.focus_mode = Control.FOCUS_NONE
	slider.custom_minimum_size = Vector2(110, 16)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.value = roundf(float(Settings.get(key)) * 100.0)
	row.add_child(slider)
	var value := UiTheme.plain_label("%d %%" % int(slider.value), 10)
	value.custom_minimum_size.x = 34
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(value)
	slider.value_changed.connect(func(v: float):
		value.text = "%d %%" % int(v)
		Settings.set_option(key, v / 100.0))
	# Al soltar, un clic de muestra con el volumen nuevo.
	slider.drag_ended.connect(func(_changed: bool): Audio.play_ui(&"ui_click"))
	return row


func open() -> void:
	Audio.play_ui(&"ui_open")
	show()
	UiTheme.keep_centered(self)
