extends Node2D
## Escena principal: reloj, controles de velocidad, cámara y herramientas
## del jugador (estilo "caja de arena"). La simulación vive en EcosystemView;
## aquí solo se traduce la entrada (mouse, teclado o táctil) a órdenes.

enum Tool { INSPECT, BUSH, WATER, ERASE, CROW, LIGHTNING }

## Velocidades disponibles (0 = pausa). Teclas 1..6 o los botones.
const SPEEDS := [0.0, 1.0, 2.0, 5.0, 20.0, 50.0]
const SPEED_LABELS := ["||", "x1", "x2", "x5", "x20", "x50"]
const TOOL_LABELS := {
	Tool.INSPECT: "Ver",
	Tool.BUSH: "Arbusto",
	Tool.WATER: "Agua",
	Tool.ERASE: "Borrar",
	Tool.CROW: "Criaturas",
	Tool.LIGHTNING: "Rayo",
}
const TOOL_HINTS := {
	Tool.INSPECT: "Toca un cuervo, un animal o una fuente para ver su estado. Arrastra para mover la cámara.",
	Tool.BUSH: "Toca una celda libre para plantar un arbusto.",
	Tool.WATER: "Toca una celda libre para crear una charca.",
	Tool.ERASE: "Toca una fuente para quitarla.",
	Tool.CROW: "Elige una criatura y toca el mapa para soltarla.",
	Tool.LIGHTNING: "Toca un animal o un cuervo para fulminarlo con un rayo del cielo.",
}
const PauseMenu := preload("res://scenes/ui/pause_menu.gd")
const TITLE_SCENE := "res://scenes/menu/title_screen.tscn"
const HistoryPanel := preload("res://scenes/ui/history_panel.gd")
const InspectPanel := preload("res://scenes/ui/inspect_panel.gd")
## Índice del ícono de la ficha en hud_icons.png.
const HUD_ICON_SHEET := 4
const MAX_ZOOM := 4.0
## Líneas reservadas para el estado del cuervo en vertical.
const PORTRAIT_STATUS_LINES := 4
const DRAG_THRESHOLD := 4.0

@onready var _label: Label = $HUD/TimeLabel
@onready var _view: Node2D = $EcosystemView
@onready var _hud: CanvasLayer = $HUD

var tool: Tool = Tool.INSPECT
var _camera := Camera2D.new()
var _speed_buttons: Array[Button] = []
var _tool_buttons := {}
var _hint: Label
var _speed_index := 1
var _press_pos := Vector2.INF
var _dragging := false
var _touches := {}  # índice -> posición en pantalla (para pellizcar)
var _theme: Theme
## Si es true y hay un cuervo seleccionado, la cámara lo sigue (con zoom).
var follow_selected := true:
	set(value):
		follow_selected = value
		if _follow_btn != null:
			_follow_btn.set_pressed_no_signal(value)
var _speed_icons: Texture2D
var _tool_icons: Texture2D
var _hud_icons: Texture2D
var _weather_icons: Texture2D
var _season_icons: Texture2D
## Íconos de estación y clima junto a la fecha.
var _climate_icons: HBoxContainer
var _season_rect: TextureRect
var _weather_rect: TextureRect
var _history: PanelContainer
## Ficha del organismo seleccionado (estadísticas y lo que sabe).
var _sheet: PanelContainer
var _pause_menu: Control
var _follow_btn: Button
var _speed_before_menu := 1
var _top_box: HBoxContainer
var _speed_box: HBoxContainer
var _tool_box: BoxContainer
var _top_bar: Panel
var _bottom_bar: Panel
## Paleta de criaturas (estilo "dios"): aparece junto a la herramienta Criaturas.
var _species_box: BoxContainer
var _species_buttons := {}  # especie -> Button
## Especie que suelta la herramienta Criaturas.
var spawn_species: StringName = &"crow"
## Franjas de pantalla tapadas por la interfaz (arriba, abajo): el mapa se
## encuadra en el espacio libre entre ellas.
var _insets := Vector2.ZERO
var _min_zoom := 1.0
var _max_zoom := MAX_ZOOM
var _portrait := false
var _last_label_h := -1.0


func _ready() -> void:
	add_child(_camera)
	_camera.make_current()
	Simulation.world_started.connect(func(_s): _reset_camera())
	_build_ui()
	_reset_camera()
	get_viewport().size_changed.connect(_layout)
	_view.status_updated.connect(_place_status)
	Settings.changed.connect(_apply_settings)
	_apply_settings()
	follow_selected = Settings.camera_follow
	_set_speed(Settings.start_speed)
	_set_tool(Tool.INSPECT)
	Simulation.ticked.connect(_on_ticked)
	_on_ticked(Simulation.get_tick())
	Audio.set_music_context(&"game")


# --- Interfaz --------------------------------------------------------------

func _load_atlases() -> void:
	_theme = UiTheme.get_theme()
	_speed_icons = UiTheme.load_ui("speed_icons.png")
	_tool_icons = UiTheme.load_ui("tool_icons.png")
	_hud_icons = UiTheme.load_ui("hud_icons.png")
	_weather_icons = UiTheme.load_ui("weather_icons.png")
	_season_icons = UiTheme.load_ui("season_icons.png")


static func _icon(atlas: Texture2D, index: int) -> Texture2D:
	return UiTheme.icon(atlas, index)


func _build_ui() -> void:
	_load_atlases()
	for label in [_label, $HUD/CrowLabel]:
		label.add_theme_stylebox_override("normal", _theme.get_stylebox("normal", "Label"))
	_build_climate_icons()
	var crow_label: Label = $HUD/CrowLabel
	for label: Label in [_label, crow_label]:
		label.add_theme_font_size_override("font_size", UiTheme.fs(10))
	# Fondos de las franjas de arriba y abajo (solo en vertical).
	_top_bar = _make_bar()
	_bottom_bar = _make_bar()

	_top_box = HBoxContainer.new()
	_top_box.add_theme_constant_override("separation", 1)
	_hud.add_child(_top_box)
	var menu_btn := _make_button("Menú", null, UiTheme.hud_icon(UiTheme.HudIcon.MENU))
	menu_btn.toggle_mode = false
	menu_btn.tooltip_text = "Menú (Esc)"
	menu_btn.pressed.connect(open_pause_menu)
	_top_box.add_child(menu_btn)
	_follow_btn = _make_button("Seguir", null, UiTheme.hud_icon(UiTheme.HudIcon.FOLLOW))
	_follow_btn.tooltip_text = "La cámara sigue al cuervo o animal seleccionado (F)"
	_follow_btn.toggled.connect(func(on): follow_selected = on)
	_top_box.add_child(_follow_btn)

	_speed_box = HBoxContainer.new()
	_speed_box.add_theme_constant_override("separation", 1)
	_hud.add_child(_speed_box)
	var speed_group := ButtonGroup.new()
	for i in SPEEDS.size():
		var b := _make_button(SPEED_LABELS[i], speed_group, _icon(_speed_icons, i))
		b.tooltip_text = "Pausa (Espacio)" if i == 0 else "Velocidad %s (tecla %d)" % [SPEED_LABELS[i], i + 1]
		b.pressed.connect(_set_speed.bind(i))
		_speed_box.add_child(b)
		_speed_buttons.append(b)

	_tool_box = BoxContainer.new()
	_tool_box.add_theme_constant_override("separation", 1)
	_hud.add_child(_tool_box)
	var tool_group := ButtonGroup.new()
	for t in TOOL_LABELS:
		var b := _make_button(TOOL_LABELS[t], tool_group, _atlas_icon(_tool_icons, t))
		b.tooltip_text = TOOL_LABELS[t]
		b.pressed.connect(_set_tool.bind(t))
		_tool_box.add_child(b)
		_tool_buttons[t] = b

	_build_species_palette()

	# Botón de historial después de las herramientas, con un espacio.
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(4, 4)
	_tool_box.add_child(gap)
	var hist_btn := _make_button("Historia", null, _icon(_hud_icons, 1))
	hist_btn.toggle_mode = false
	hist_btn.tooltip_text = "Historia del cuervo (H)"
	hist_btn.pressed.connect(toggle_history)
	_tool_box.add_child(hist_btn)
	var sheet_btn := _make_button("Ficha", null, _atlas_icon(_hud_icons, HUD_ICON_SHEET))
	sheet_btn.toggle_mode = false
	sheet_btn.tooltip_text = "Ficha: estadísticas y lo que sabe (I)"
	sheet_btn.pressed.connect(toggle_sheet)
	_tool_box.add_child(sheet_btn)

	_history = HistoryPanel.new()
	_history.theme = _theme
	_history.view = _view
	_history.hide()
	_history.set_close_icon(_icon(_hud_icons, 3))
	_hud.add_child(_history)

	_sheet = InspectPanel.new()
	_sheet.theme = _theme
	_sheet.view = _view
	_sheet.hide()
	_sheet.set_close_icon(_icon(_hud_icons, 3))
	_hud.add_child(_sheet)

	_pause_menu = PauseMenu.new()
	_pause_menu.hide()
	_pause_menu.resume_requested.connect(close_pause_menu)
	_pause_menu.new_world_requested.connect(func():
		Simulation.start(randi())
		close_pause_menu())
	_pause_menu.main_menu_requested.connect(func(): get_tree().change_scene_to_file(TITLE_SCENE))
	_pause_menu.save_requested.connect(save_to_slot)
	_pause_menu.load_requested.connect(load_from_slot)

	_hint = Label.new()
	_hint.add_theme_font_size_override("font_size", UiTheme.fs(9))
	_hint.add_theme_color_override("font_outline_color", Color.BLACK)
	_hint.add_theme_constant_override("outline_size", 4)
	_hud.add_child(_hint)
	_hud.add_child(_pause_menu)  # encima de todo
	_layout()


func _make_bar() -> Panel:
	var bar := Panel.new()
	bar.add_theme_stylebox_override("panel", _theme.get_stylebox("panel", "PanelContainer"))
	bar.mouse_filter = Control.MOUSE_FILTER_STOP
	bar.hide()
	_hud.add_child(bar)
	_hud.move_child(bar, 0)  # detrás de todo lo demás
	return bar


# --- Diseño adaptable --------------------------------------------------------

## Acomoda la interfaz al tamaño y la orientación de la pantalla. En horizontal
## los controles flotan sobre el mapa; en vertical (teléfono) van en una franja
## arriba y otra abajo, y el mapa ocupa el espacio entre las dos.
func _layout() -> void:
	if _tool_box == null:
		return
	var vs := get_viewport_rect().size
	_portrait = vs.y > vs.x
	var bs := float(UiTheme.icon_button_size())
	_label.size = Vector2.ZERO
	_label.position = Vector2(4, 2)
	var label_h := _label.get_combined_minimum_size().y
	_last_label_h = label_h
	_top_box.reset_size()
	_top_box.position = Vector2(vs.x - 4 - _top_box.size.x, 2)
	_speed_box.reset_size()
	_hint.visible = Settings.show_hints
	var hint_h := 0.0
	if _portrait:
		_tool_box.vertical = false
		_tool_box.reset_size()
		var tools_y := vs.y - 4 - bs
		_tool_box.position = Vector2(floorf((vs.x - _tool_box.size.x) * 0.5), tools_y)
		var speed_y := tools_y - 3 - bs
		_speed_box.position = Vector2(floorf((vs.x - _speed_box.size.x) * 0.5), speed_y)
		# El texto de ayuda reserva dos líneas para que el mapa no salte al
		# cambiar de herramienta.
		_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_hint.position = Vector2(6, label_h + 4)
		_hint.size = Vector2(vs.x - 12, 0)
		if _hint.visible:
			hint_h = _hint.get_line_height() * 2 + 2
		var top := label_h + 6 + hint_h
		var crow_label: Label = $HUD/CrowLabel
		var status_h := crow_label.get_line_height() * PORTRAIT_STATUS_LINES + 8
		var bottom := vs.y - (speed_y - 4 - status_h) + 2
		_insets = Vector2(top, bottom)
		_top_bar.position = Vector2.ZERO
		_top_bar.size = Vector2(vs.x, top)
		_bottom_bar.position = Vector2(0, vs.y - bottom)
		_bottom_bar.size = Vector2(vs.x, bottom)
		_history.position = Vector2(4, top + 2)
		_history.size = Vector2(vs.x - 8, vs.y - top - bottom - 4)
	else:
		_tool_box.vertical = true
		_tool_box.reset_size()
		_tool_box.position = Vector2(vs.x - 4 - _tool_box.size.x, 2 + bs + 4)
		_speed_box.position = Vector2(_top_box.position.x - 6 - _speed_box.size.x, 2)
		_hint.autowrap_mode = TextServer.AUTOWRAP_OFF
		_hint.size = Vector2.ZERO
		_hint.position = Vector2(4, label_h + 2)
		_insets = Vector2.ZERO
		var hist_top := label_h + 14
		_history.position = Vector2(4, hist_top)
		_history.size = Vector2(minf(320, _tool_box.position.x - 12), vs.y - hist_top - 44)
	_top_bar.visible = _portrait
	_bottom_bar.visible = _portrait
	_sheet.position = _history.position
	_sheet.size = _history.size
	if _portrait:
		# En vertical la ficha deja ver el mapa debajo para seguir al animal.
		_sheet.size.y = floorf(_history.size.y * 0.55)
	_place_species_palette()
	_place_status()
	_update_zoom_limits()
	_clamp_camera()


## Coloca el estado del cuervo (su alto cambia con el texto).
func _place_status() -> void:
	var crow_label: Label = $HUD/CrowLabel
	var vs := get_viewport_rect().size
	if _portrait:
		crow_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		crow_label.clip_text = true
		var h := crow_label.get_line_height() * PORTRAIT_STATUS_LINES + 8
		crow_label.position = Vector2(4, vs.y - _insets.y + 2)
		crow_label.size = Vector2(vs.x - 8, h)
	else:
		crow_label.autowrap_mode = TextServer.AUTOWRAP_OFF
		crow_label.clip_text = false
		crow_label.size = Vector2.ZERO
		crow_label.position = Vector2(4, vs.y - crow_label.get_combined_minimum_size().y - 2)


func _apply_settings() -> void:
	_view.debug_overlay = Settings.show_debug
	if _hint != null:
		_layout()


func open_pause_menu() -> void:
	if _pause_menu.visible:
		return
	_speed_before_menu = _speed_index if _speed_index != 0 else 1
	_set_speed(0)
	_pause_menu.open()
	Audio.play_ui(&"ui_open")


func close_pause_menu() -> void:
	if _pause_menu.visible:
		Audio.play_ui(&"ui_close")
	_pause_menu.hide()
	_set_speed(_speed_before_menu)
	_on_ticked(Simulation.get_tick())


func _notification(what: int) -> void:
	# Botón "atrás" de Android: abre o cierra el menú en vez de salir.
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if _pause_menu.visible:
			close_pause_menu()
		else:
			open_pause_menu()


## Guarda el mundo actual en la ranura y muestra el resultado en el menú.
func save_to_slot(slot: int) -> void:
	var err := SaveGame.write_slot(slot, _view.capture_save())
	_pause_menu.slots.refresh()
	Audio.play_ui(&"ui_save" if err == OK else &"ui_error")
	if err == OK:
		_pause_menu.slots.show_status("Partida guardada en la ranura %d." % (slot + 1))
	else:
		_pause_menu.slots.show_status("No se pudo guardar (%s)." % error_string(err))


## Carga la partida de la ranura y vuelve al juego (en pausa).
func load_from_slot(slot: int) -> void:
	var r := SaveGame.read_slot(slot)
	if not r.ok:
		Audio.play_ui(&"ui_error")
		_pause_menu.slots.show_status("No se pudo cargar.\n%s" % r.error)
		return
	Audio.play_ui(&"ui_load")
	_history.hide()
	_sheet.hide()
	Simulation.load_game(r.data)
	_speed_before_menu = 0
	close_pause_menu()


## Ícono [param index] de una tira, o null si la tira todavía no lo tiene
## (el botón muestra texto mientras tanto).
static func _atlas_icon(atlas: Texture2D, index: int) -> Texture2D:
	if atlas == null or (index + 1) * UiTheme.ICON_SIZE > atlas.get_width():
		return null
	return _icon(atlas, index)


func _selected_or_first() -> CrowState:
	var crow: CrowState = _view.selected_crow
	if crow == null:
		var living: Array[CrowState] = _view.ecosystem.living_crows()
		crow = living[0] if not living.is_empty() else (_view.ecosystem.crows[0] if not _view.ecosystem.crows.is_empty() else null)
		_view.selected_crow = crow
	return crow


func toggle_sheet() -> void:
	if _sheet.visible:
		_sheet.hide()
		return
	var o := _selected_or_first()
	if o != null:
		_history.hide()
		_sheet.show_for(o)


func toggle_history() -> void:
	if _history.visible:
		_history.hide()
		return
	_sheet.hide()
	var crow: CrowState = _view.selected_crow
	if crow == null:
		var living: Array[CrowState] = _view.ecosystem.living_crows()
		crow = living[0] if not living.is_empty() else (_view.ecosystem.crows[0] if not _view.ecosystem.crows.is_empty() else null)
		_view.selected_crow = crow
	if crow != null:
		_history.show_for(crow)


func _make_button(text: String, group: ButtonGroup, icon: Texture2D = null) -> Button:
	var b := Button.new()
	b.theme = _theme
	if icon != null:
		b.icon = icon
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	else:
		b.text = text
	b.toggle_mode = true
	b.button_group = group
	b.focus_mode = Control.FOCUS_NONE
	var bs := UiTheme.icon_button_size()
	b.custom_minimum_size = Vector2(bs, bs) if icon != null else Vector2(bs + 6, bs - 2)
	# En táctil el ícono de 12 px llena el botón de 30 (24 px, escala x2 exacta).
	b.expand_icon = icon != null and UiTheme.touch()
	b.add_theme_font_size_override("font_size", UiTheme.fs(10))
	return b


func _set_speed(index: int) -> void:
	_speed_index = index
	if index == 0:
		Simulation.clock.paused = true
	else:
		Simulation.clock.paused = false
		Simulation.clock.time_scale = SPEEDS[index]
	_speed_buttons[index].set_pressed_no_signal(true)
	_on_ticked(Simulation.get_tick())


func _set_tool(t: Tool) -> void:
	tool = t
	_tool_buttons[t].set_pressed_no_signal(true)
	_hint.text = TOOL_HINTS[t] if t != Tool.CROW else _spawn_hint()
	_view.preview_pos = Vector2.INF
	if _species_box != null:
		_species_box.visible = t == Tool.CROW
		_place_species_palette()


# --- Criaturas ----------------------------------------------------------------

## Especies que se pueden soltar: el cuervo y las del mundo, en ese orden.
## Cada una: {"id", "name", "def", "icon"}.
func spawnable_species() -> Array[Dictionary]:
	var out: Array[Dictionary] = [{"id": &"crow", "name": "Cuervo", "def": _view.setup.crow_def,
			"icon": _icon(_tool_icons, Tool.CROW)}]
	for spawn in _view.setup.animal_spawns:
		if spawn == null or spawn.def == null:
			continue
		var d: AnimalDef = spawn.def
		out.append({"id": d.species_id, "name": d.display_name, "def": d, "icon": _species_icon(d)})
	return out


## Primer cuadro (quieto) de la hoja del animal como ícono, o null si no existe.
static func _species_icon(d: AnimalDef) -> Texture2D:
	if d.sprite_sheet == "" or not ResourceLoader.exists(d.sprite_sheet):
		return null
	var at := AtlasTexture.new()
	at.atlas = load(d.sprite_sheet)
	at.region = Rect2(Vector2.ZERO, Vector2(d.frame_size))
	return at


func _build_species_palette() -> void:
	_species_box = BoxContainer.new()
	_species_box.vertical = true
	_species_box.add_theme_constant_override("separation", 1)
	_species_box.hide()
	_hud.add_child(_species_box)
	var group := ButtonGroup.new()
	for sp in spawnable_species():
		var b := _make_button(sp.name, group, sp.icon)
		b.expand_icon = true
		b.tooltip_text = "Soltar: %s" % sp.name
		b.pressed.connect(set_spawn_species.bind(sp.id))
		_species_box.add_child(b)
		_species_buttons[sp.id] = b
	set_spawn_species(spawn_species)


func set_spawn_species(id: StringName) -> void:
	if not _species_buttons.has(id):
		return
	spawn_species = id
	_species_buttons[id].set_pressed_no_signal(true)
	if tool == Tool.CROW and _hint != null:
		_hint.text = _spawn_hint()


func _spawn_hint() -> String:
	for sp in spawnable_species():
		if sp.id == spawn_species:
			var where := "una celda transitable" if sp.id == &"crow" else "tierra firme"
			return "Toca %s para soltar: %s. Elige otra criatura en la paleta." % [where, sp.name.to_lower()]
	return TOOL_HINTS[Tool.CROW]


## La paleta va a la izquierda de la columna de herramientas, alineada con el botón Criaturas.
func _place_species_palette() -> void:
	if _species_box == null or _tool_box == null or not _tool_buttons.has(Tool.CROW):
		return
	var vs := get_viewport_rect().size
	if _portrait:
		# En vertical va en fila, al pie del mapa (sobre el estado).
		_species_box.vertical = false
		_species_box.reset_size()
		_species_box.position = Vector2(floorf((vs.x - _species_box.size.x) * 0.5),
				vs.y - _insets.y - 4 - _species_box.size.y)
		return
	_species_box.vertical = true
	_species_box.reset_size()
	var btn: Button = _tool_buttons[Tool.CROW]
	var y := minf(_tool_box.position.y + btn.position.y, vs.y - _species_box.size.y - 4)
	_species_box.position = Vector2(_tool_box.position.x - 3 - _species_box.size.x, maxf(2.0, y))


func _process(delta: float) -> void:
	_follow_crow(delta)


## Con zoom, la cámara sigue suavemente al cuervo seleccionado. Arrastrar la
## cámara deja de seguirlo; volver a tocar un cuervo lo retoma.
func _follow_crow(delta: float) -> void:
	var crow: CrowState = _view.selected_crow
	if not follow_selected or crow == null or _camera.zoom.x <= _min_zoom + 0.001:
		return
	var target: Vector2 = _view.draw_position(crow) + _focus_delta()
	_camera.position = _camera.position.lerp(target, minf(1.0, delta * 6.0))
	_clamp_camera()


# --- Entrada ---------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if _pause_menu.visible and not (event is InputEventKey):
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_SPACE:
			_set_speed(0 if _speed_index != 0 else 1)
		elif event.keycode >= KEY_1 and event.keycode <= KEY_6:
			_set_speed(event.keycode - KEY_1)
		elif event.keycode == KEY_ESCAPE:
			if _pause_menu.visible:
				close_pause_menu()
			elif tool != Tool.INSPECT:
				_set_tool(Tool.INSPECT)
			else:
				open_pause_menu()
		elif event.keycode == KEY_F:
			follow_selected = not follow_selected
		elif event.keycode == KEY_H:
			toggle_history()
		elif event.keycode == KEY_I:
			toggle_sheet()
		return
	if event is InputEventMouseButton:
		_on_mouse_button(event)
	elif event is InputEventMouseMotion:
		_on_mouse_motion(event)
	elif event is InputEventScreenTouch:
		if event.pressed:
			_touches[event.index] = event.position
		else:
			_touches.erase(event.index)
	elif event is InputEventScreenDrag:
		_on_touch_drag(event)
	elif event is InputEventMagnifyGesture:
		_zoom_at(event.position, event.factor)


func _on_mouse_button(event: InputEventMouseButton) -> void:
	match event.button_index:
		MOUSE_BUTTON_WHEEL_UP:
			if event.pressed:
				_zoom_at(event.position, 1.15)
		MOUSE_BUTTON_WHEEL_DOWN:
			if event.pressed:
				_zoom_at(event.position, 1.0 / 1.15)
		MOUSE_BUTTON_LEFT:
			if event.pressed:
				_press_pos = event.position
				_dragging = false
			else:
				if not _dragging and _press_pos != Vector2.INF and _touches.size() <= 1:
					_apply_tool(_to_world(event.position))
				_press_pos = Vector2.INF
				_dragging = false


func _on_mouse_motion(event: InputEventMouseMotion) -> void:
	var panning := event.button_mask & (MOUSE_BUTTON_MASK_RIGHT | MOUSE_BUTTON_MASK_MIDDLE) != 0
	if event.button_mask & MOUSE_BUTTON_MASK_LEFT and _press_pos != Vector2.INF and _touches.size() <= 1:
		if _dragging or event.position.distance_to(_press_pos) > DRAG_THRESHOLD:
			_dragging = true
			panning = true
	if panning:
		follow_selected = false
		_camera.position -= event.relative / _camera.zoom
		_clamp_camera()
	_update_preview(_to_world(event.position))


func _on_touch_drag(event: InputEventScreenDrag) -> void:
	if _touches.size() < 2:
		_touches[event.index] = event.position
		return
	# Pellizco con dos dedos: zoom según el cambio de distancia.
	var keys := _touches.keys()
	var other: Vector2 = _touches[keys[0] if keys[0] != event.index else keys[1]]
	var before: Vector2 = _touches[event.index]
	var d0 := before.distance_to(other)
	var d1 := event.position.distance_to(other)
	_touches[event.index] = event.position
	_dragging = true
	if d0 > 1.0:
		_zoom_at((event.position + other) * 0.5, d1 / d0)


func _apply_tool(pos: Vector2) -> void:
	match tool:
		Tool.INSPECT:
			_view.select_at(pos)
			if _view.selected_crow != null:
				follow_selected = true
				if _history.visible:
					_history.show_for(_view.selected_crow)
				else:
					_history.hide()
					_sheet.show_for(_view.selected_crow)
		Tool.BUSH:
			_tool_feedback(_view.place_source(_view.setup.food_def, pos))
		Tool.WATER:
			_tool_feedback(_view.place_source(_view.setup.water_def, pos))
		Tool.ERASE:
			_tool_feedback(_view.erase_at(pos))
		Tool.CROW:
			_tool_feedback(_spawn_selected(pos))
		Tool.LIGHTNING:
			_view.strike(pos)
	_update_preview(pos)


func _spawn_def() -> CrowDef:
	for sp in spawnable_species():
		if sp.id == spawn_species:
			return sp.def
	return _view.setup.crow_def


func _spawn_selected(pos: Vector2) -> bool:
	var def := _spawn_def()
	if def is AnimalDef:
		return _view.spawn_animal(def, pos)
	return _view.spawn_crow(pos)


## Si la herramienta no pudo actuar, un sonido de error (el acierto suena
## por el evento que registra la simulación).
func _tool_feedback(ok: bool) -> void:
	if not ok:
		Audio.play_ui(&"ui_error")


func _update_preview(pos: Vector2) -> void:
	if tool == Tool.INSPECT or tool == Tool.ERASE or _view.ecosystem == null:
		_view.preview_pos = Vector2.INF
		return
	var eco: EcosystemState = _view.ecosystem
	var p := eco.snap_to_cell(pos)
	_view.preview_pos = p
	if tool == Tool.LIGHTNING:
		_view.preview_pos = pos
		_view.preview_ok = _view.ecosystem.organism_at(pos, EcosystemState.LIGHTNING_RADIUS) != null
	elif tool == Tool.CROW:
		_view.preview_ok = _view.can_spawn(_spawn_def(), p)
	else:
		_view.preview_ok = eco.can_place_source(p)


# --- Cámara ----------------------------------------------------------------

func _to_world(screen_pos: Vector2) -> Vector2:
	return get_canvas_transform().affine_inverse() * screen_pos


func _zoom_at(screen_pos: Vector2, factor: float) -> void:
	var before := _to_world(screen_pos)
	var z := clampf(_camera.zoom.x * factor, _min_zoom, _max_zoom)
	_camera.zoom = Vector2(z, z)
	_camera.force_update_scroll()
	_camera.position += before - _to_world(screen_pos)
	_clamp_camera()


func _reset_camera() -> void:
	_update_zoom_limits()
	_camera.zoom = Vector2(_min_zoom, _min_zoom)
	_camera.position = _view.world_rect().get_center() + _focus_delta()
	_clamp_camera()


## Parte de la pantalla donde se ve el mapa (sin las franjas de la interfaz).
func _free_rect() -> Rect2:
	var vs := get_viewport_rect().size
	return Rect2(0, _insets.x, vs.x, maxf(1.0, vs.y - _insets.x - _insets.y))


## Desde el centro de la pantalla hasta el centro del espacio libre, en
## unidades del mundo: la cámara se corre eso para encuadrar el mapa.
func _focus_delta() -> Vector2:
	return (get_viewport_rect().size * 0.5 - _free_rect().get_center()) / _camera.zoom.x


## El zoom mínimo hace que el mapa cubra todo el espacio libre (sin bordes
## vacíos) en cualquier relación de aspecto.
func _update_zoom_limits() -> void:
	var rect: Rect2 = _view.world_rect()
	var free := _free_rect().size
	_min_zoom = maxf(free.x / rect.size.x, free.y / rect.size.y)
	_max_zoom = maxf(MAX_ZOOM, _min_zoom * 2.5)
	var z := clampf(_camera.zoom.x, _min_zoom, _max_zoom)
	if not is_equal_approx(z, _camera.zoom.x):
		var focus := _camera.position - _focus_delta()
		_camera.zoom = Vector2(z, z)
		_camera.position = focus + _focus_delta()


func _clamp_camera() -> void:
	var rect: Rect2 = _view.world_rect()
	var delta := _focus_delta()
	var focus := _camera.position - delta
	var half := _free_rect().size * 0.5 / _camera.zoom
	var lo := rect.position + half
	var hi := rect.end - half
	focus.x = rect.get_center().x if lo.x > hi.x else clampf(focus.x, lo.x, hi.x)
	focus.y = rect.get_center().y if lo.y > hi.y else clampf(focus.y, lo.y, hi.y)
	_camera.position = focus + delta
	_camera.force_update_scroll()


func _on_ticked(tick: int) -> void:
	if _history != null:
		_history.refresh()
	if _sheet != null:
		_sheet.refresh()
	var climate_line := ""
	var eco: EcosystemState = _view.ecosystem
	if eco != null and eco.climate != null:
		var w := eco.climate.weather_def()
		climate_line = "\n%s · %d °C" % [w.display_name if w else "", roundi(eco.climate.temperature(tick))]
	_label.text = "%s%s\n%s · semilla %d" % [
		SimTime.format(tick),
		climate_line,
		"En pausa" if Simulation.clock.paused else "Velocidad x%d" % int(Simulation.clock.time_scale),
		Simulation.random.world_seed,
	]
	_label.size = Vector2.ZERO  # el panel se ajusta al texto
	_update_climate_icons(tick, eco)
	if _hint != null and not is_equal_approx(_label.get_combined_minimum_size().y, _last_label_h):
		_layout()


func _build_climate_icons() -> void:
	if _weather_icons == null and _season_icons == null:
		return
	_climate_icons = HBoxContainer.new()
	_climate_icons.add_theme_constant_override("separation", 2)
	_climate_icons.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_season_rect = TextureRect.new()
	_weather_rect = TextureRect.new()
	for r: TextureRect in [_season_rect, _weather_rect]:
		r.custom_minimum_size = Vector2(12, 12)
		r.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_climate_icons.add_child(r)
	_label.get_parent().add_child(_climate_icons)


func _update_climate_icons(tick: int, eco: EcosystemState) -> void:
	if _climate_icons == null:
		return
	_season_rect.texture = _icon(_season_icons, SimTime.season(tick))
	var w: WeatherDef = eco.climate.weather_def() if eco != null and eco.climate != null else null
	_weather_rect.texture = _icon(_weather_icons, w.icon_index) if w != null else null
	_weather_rect.visible = _weather_rect.texture != null
	_climate_icons.position = Vector2(_label.position.x + _label.get_combined_minimum_size().x + 2,
			_label.position.y + 2)
