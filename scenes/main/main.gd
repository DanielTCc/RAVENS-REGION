extends Node2D
## Escena principal: reloj, controles de velocidad, cámara y herramientas
## del jugador (estilo "caja de arena"). La simulación vive en EcosystemView;
## aquí solo se traduce la entrada (mouse, teclado o táctil) a órdenes.

enum Tool { INSPECT, BUSH, WATER, ERASE, CROW }

## Velocidades disponibles (0 = pausa). Teclas 1..6 o los botones.
const SPEEDS := [0.0, 1.0, 2.0, 5.0, 20.0, 50.0]
const SPEED_LABELS := ["||", "x1", "x2", "x5", "x20", "x50"]
const TOOL_LABELS := {
	Tool.INSPECT: "Ver",
	Tool.BUSH: "Arbusto",
	Tool.WATER: "Agua",
	Tool.ERASE: "Borrar",
	Tool.CROW: "Cuervo",
}
const TOOL_HINTS := {
	Tool.INSPECT: "Tocá un cuervo o una fuente para ver su estado. Arrastrá para mover la cámara.",
	Tool.BUSH: "Tocá una celda libre para plantar un arbusto.",
	Tool.WATER: "Tocá una celda libre para crear una charca.",
	Tool.ERASE: "Tocá una fuente para quitarla.",
	Tool.CROW: "Tocá una celda transitable para soltar un cuervo nuevo.",
}
const UI_DIR := "res://assets/sprites/ui/"
const ICON_SIZE := 12
const HistoryPanel := preload("res://scenes/ui/history_panel.gd")
const MIN_ZOOM := 1.0
const MAX_ZOOM := 4.0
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
var follow_selected := true
var _speed_icons: Texture2D
var _tool_icons: Texture2D
var _hud_icons: Texture2D
var _history: PanelContainer


func _ready() -> void:
	add_child(_camera)
	_camera.make_current()
	_reset_camera()
	Simulation.world_started.connect(func(_s): _reset_camera())
	_build_ui()
	_set_speed(1)
	_set_tool(Tool.INSPECT)
	Simulation.ticked.connect(_on_ticked)
	_on_ticked(Simulation.get_tick())


# --- Interfaz --------------------------------------------------------------

## Tema con los fondos de assets/sprites/ui/ (si existen). Botón: 3 estados
## de 16x16 en 9-slice de 4 px; presionado corre el contenido 1 px.
func _build_theme() -> void:
	_theme = Theme.new()
	_theme.default_font_size = 10
	var button_tex := _load_ui("button.png")
	if button_tex != null:
		var states := {"normal": 0, "hover": 1, "pressed": 2, "hover_pressed": 2, "focus": -1}
		for state in states:
			if states[state] < 0:
				_theme.set_stylebox(state, "Button", StyleBoxEmpty.new())
				continue
			var sb := StyleBoxTexture.new()
			sb.texture = button_tex
			sb.region_rect = Rect2(states[state] * 16, 0, 16, 16)
			sb.set_texture_margin_all(4)
			sb.set_content_margin_all(3)
			if states[state] == 2:
				sb.content_margin_left = 4
				sb.content_margin_top = 4
				sb.content_margin_right = 2
				sb.content_margin_bottom = 2
			_theme.set_stylebox(state, "Button", sb)
	var panel_tex := _load_ui("panel.png")
	if panel_tex != null:
		var pb := StyleBoxTexture.new()
		pb.texture = panel_tex
		pb.set_texture_margin_all(4)
		pb.content_margin_left = 5
		pb.content_margin_right = 5
		pb.content_margin_top = 3
		pb.content_margin_bottom = 3
		_theme.set_stylebox("normal", "Label", pb)
	_speed_icons = _load_ui("speed_icons.png")
	_tool_icons = _load_ui("tool_icons.png")
	_hud_icons = _load_ui("hud_icons.png")


static func _load_ui(file: String) -> Texture2D:
	var path := UI_DIR + file
	return load(path) if ResourceLoader.exists(path) else null


static func _icon(atlas: Texture2D, index: int) -> Texture2D:
	if atlas == null:
		return null
	var t := AtlasTexture.new()
	t.atlas = atlas
	t.region = Rect2(index * ICON_SIZE, 0, ICON_SIZE, ICON_SIZE)
	return t


func _build_ui() -> void:
	_build_theme()
	if _theme.has_stylebox("normal", "Label"):
		_theme.set_stylebox("panel", "PanelContainer", _theme.get_stylebox("normal", "Label"))
	for label in [_label, $HUD/CrowLabel]:
		if _theme.has_stylebox("normal", "Label"):
			label.add_theme_stylebox_override("normal", _theme.get_stylebox("normal", "Label"))
	var speed_box := HBoxContainer.new()
	speed_box.add_theme_constant_override("separation", 1)
	speed_box.anchor_left = 1.0
	speed_box.anchor_right = 1.0
	speed_box.offset_left = -140
	speed_box.offset_right = -4
	speed_box.offset_top = 2
	speed_box.alignment = BoxContainer.ALIGNMENT_END
	_hud.add_child(speed_box)
	var speed_group := ButtonGroup.new()
	for i in SPEEDS.size():
		var b := _make_button(SPEED_LABELS[i], speed_group, _icon(_speed_icons, i))
		b.tooltip_text = "Pausa (Espacio)" if i == 0 else "Velocidad %s (tecla %d)" % [SPEED_LABELS[i], i + 1]
		b.pressed.connect(_set_speed.bind(i))
		speed_box.add_child(b)
		_speed_buttons.append(b)

	var tool_box := VBoxContainer.new()
	tool_box.add_theme_constant_override("separation", 1)
	tool_box.anchor_left = 1.0
	tool_box.anchor_right = 1.0
	tool_box.offset_left = -26 if _tool_icons != null else -56
	tool_box.offset_right = -4
	tool_box.offset_top = 24
	_hud.add_child(tool_box)
	var tool_group := ButtonGroup.new()
	for t in TOOL_LABELS:
		var b := _make_button(TOOL_LABELS[t], tool_group, _icon(_tool_icons, t))
		b.tooltip_text = TOOL_LABELS[t]
		b.pressed.connect(_set_tool.bind(t))
		tool_box.add_child(b)
		_tool_buttons[t] = b

	# Botón de historial debajo de las herramientas.
	var hist_btn := _make_button("Historia", null, _icon(_hud_icons, 1))
	hist_btn.toggle_mode = false
	hist_btn.tooltip_text = "Historia del cuervo (H)"
	hist_btn.pressed.connect(toggle_history)
	tool_box.add_child(HSeparator.new())
	tool_box.add_child(hist_btn)

	_history = HistoryPanel.new()
	_history.theme = _theme
	_history.view = _view
	_history.position = Vector2(4, 52)
	_history.size = Vector2(300, 250)
	_history.hide()
	_history.set_close_icon(_icon(_hud_icons, 3))
	_hud.add_child(_history)

	_hint = Label.new()
	_hint.add_theme_font_size_override("font_size", 9)
	_hint.add_theme_color_override("font_outline_color", Color.BLACK)
	_hint.add_theme_constant_override("outline_size", 4)
	_hint.position = Vector2(4, 40)
	_hud.add_child(_hint)


func toggle_history() -> void:
	if _history.visible:
		_history.hide()
		return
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
	b.custom_minimum_size = Vector2(20, 20) if icon != null else Vector2(26, 18)
	b.add_theme_font_size_override("font_size", 10)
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
	_hint.text = TOOL_HINTS[t]
	_view.preview_pos = Vector2.INF


func _process(delta: float) -> void:
	_follow_crow(delta)


## Con zoom, la cámara sigue suavemente al cuervo seleccionado. Arrastrar la
## cámara deja de seguirlo; volver a tocar un cuervo lo retoma.
func _follow_crow(delta: float) -> void:
	var crow: CrowState = _view.selected_crow
	if not follow_selected or crow == null or _camera.zoom.x <= MIN_ZOOM + 0.001:
		return
	var target: Vector2 = _view.draw_position(crow)
	_camera.position = _camera.position.lerp(target, minf(1.0, delta * 6.0))
	_clamp_camera()


# --- Entrada ---------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_SPACE:
			_set_speed(0 if _speed_index != 0 else 1)
		elif event.keycode >= KEY_1 and event.keycode <= KEY_6:
			_set_speed(event.keycode - KEY_1)
		elif event.keycode == KEY_ESCAPE:
			_set_tool(Tool.INSPECT)
		elif event.keycode == KEY_H:
			toggle_history()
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
		Tool.BUSH:
			_view.place_source(_view.setup.food_def, pos)
		Tool.WATER:
			_view.place_source(_view.setup.water_def, pos)
		Tool.ERASE:
			_view.erase_at(pos)
		Tool.CROW:
			_view.spawn_crow(pos)
	_update_preview(pos)


func _update_preview(pos: Vector2) -> void:
	if tool == Tool.INSPECT or tool == Tool.ERASE or _view.ecosystem == null:
		_view.preview_pos = Vector2.INF
		return
	var eco: EcosystemState = _view.ecosystem
	var p := eco.snap_to_cell(pos)
	_view.preview_pos = p
	if tool == Tool.CROW:
		_view.preview_ok = eco.grid == null or eco.grid.is_passable(eco.grid.world_to_cell(p))
	else:
		_view.preview_ok = eco.can_place_source(p)


# --- Cámara ----------------------------------------------------------------

func _to_world(screen_pos: Vector2) -> Vector2:
	return get_canvas_transform().affine_inverse() * screen_pos


func _zoom_at(screen_pos: Vector2, factor: float) -> void:
	var before := _to_world(screen_pos)
	var z := clampf(_camera.zoom.x * factor, MIN_ZOOM, MAX_ZOOM)
	_camera.zoom = Vector2(z, z)
	_camera.force_update_scroll()
	_camera.position += before - _to_world(screen_pos)
	_clamp_camera()


func _reset_camera() -> void:
	_camera.zoom = Vector2.ONE
	_camera.position = _view.world_rect().get_center()
	_clamp_camera()


func _clamp_camera() -> void:
	var rect: Rect2 = _view.world_rect()
	var half := get_viewport_rect().size * 0.5 / _camera.zoom
	var lo := rect.position + half
	var hi := rect.end - half
	_camera.position.x = rect.get_center().x if lo.x > hi.x else clampf(_camera.position.x, lo.x, hi.x)
	_camera.position.y = rect.get_center().y if lo.y > hi.y else clampf(_camera.position.y, lo.y, hi.y)
	_camera.force_update_scroll()


func _on_ticked(tick: int) -> void:
	if _history != null:
		_history.refresh()
	_label.text = "%s\n%s · semilla %d" % [
		SimTime.format(tick),
		"En pausa" if Simulation.clock.paused else "Velocidad x%d" % int(Simulation.clock.time_scale),
		Simulation.random.world_seed,
	]
	_label.size = Vector2.ZERO  # el panel se ajusta al texto
