class_name UiTheme
extends RefCounted
## Tema común de la interfaz, armado con los PNG de assets/sprites/ui/.
## Si falta algún PNG, se usa un estilo plano de respaldo.

const UI_DIR := "res://assets/sprites/ui/"
const ICON_SIZE := 12
## Índices de hud_icons.png.
enum HudIcon { MENU, HISTORY, FOLLOW, CLOSE }

static var _cached: Theme
## -1: automático (táctil en Android); 0 o 1 lo fuerza (pruebas y capturas).
static var force_touch := -1


## Interfaz táctil: botones y letras más grandes para tocar con el dedo.
static func touch() -> bool:
	return OS.has_feature("mobile") if force_touch < 0 else force_touch == 1


## Tamaño de letra ajustado a la interfaz táctil.
static func fs(size: int) -> int:
	return size + 2 if touch() else size


## Lado de los botones de ícono (en táctil el ícono de 12 px se dibuja a x2).
static func icon_button_size() -> int:
	return 30 if touch() else 20


static func load_ui(file: String) -> Texture2D:
	var path := UI_DIR + file
	return load(path) if ResourceLoader.exists(path) else null


## Ícono [param index] de un atlas en fila de 12x12, o null si no hay atlas.
static func icon(atlas: Texture2D, index: int) -> Texture2D:
	if atlas == null:
		return null
	var t := AtlasTexture.new()
	t.atlas = atlas
	t.region = Rect2(index * ICON_SIZE, 0, ICON_SIZE, ICON_SIZE)
	return t


static func hud_icon(index: HudIcon) -> Texture2D:
	return icon(load_ui("hud_icons.png"), index)


static func get_theme() -> Theme:
	if _cached == null:
		_cached = _build()
	return _cached


static func _build() -> Theme:
	var theme := Theme.new()
	theme.default_font_size = fs(10)
	var button_tex := load_ui("button.png")
	var states := {"normal": 0, "hover": 1, "pressed": 2, "hover_pressed": 2}
	for state in states:
		var sb: StyleBox
		if button_tex != null:
			var st := StyleBoxTexture.new()
			st.texture = button_tex
			st.region_rect = Rect2(states[state] * 16, 0, 16, 16)
			st.set_texture_margin_all(4)
			sb = st
		else:
			var flat := StyleBoxFlat.new()
			flat.bg_color = [Color("4a3a2a"), Color("6a5236"), Color("2e241a")][states[state]]
			flat.set_border_width_all(1)
			flat.border_color = Color("1b1b24")
			sb = flat
		sb.set_content_margin_all(3)
		if states[state] == 2:
			sb.content_margin_left = 4
			sb.content_margin_top = 4
			sb.content_margin_right = 2
			sb.content_margin_bottom = 2
		theme.set_stylebox(state, "Button", sb)
	theme.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	for state in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		theme.set_stylebox(state, "CheckBox", StyleBoxEmpty.new())
	theme.set_stylebox("disabled", "Button", theme.get_stylebox("normal", "Button"))
	var pb := _nine("panel.png", 4, Color(0.08, 0.08, 0.1, 0.78))
	pb.content_margin_left = 5
	pb.content_margin_right = 5
	pb.content_margin_top = 3
	pb.content_margin_bottom = 3
	theme.set_stylebox("normal", "Label", pb)
	theme.set_stylebox("panel", "PanelContainer", pb)
	return theme


## Estilo de los menús (menu_panel.png 24x24, 9-slice de 6; si no, panel.png).
static func menu_panel_style() -> StyleBox:
	var sb: StyleBox
	if load_ui("menu_panel.png") != null:
		sb = _nine("menu_panel.png", 6, Color.BLACK)
	else:
		sb = _nine("panel.png", 4, Color(0.08, 0.08, 0.1, 0.92))
	sb.set_content_margin_all(10)
	return sb


static func _nine(file: String, margin: int, fallback: Color) -> StyleBox:
	var tex := load_ui(file)
	if tex == null:
		var flat := StyleBoxFlat.new()
		flat.bg_color = fallback
		flat.set_corner_radius_all(2)
		return flat
	var sb := StyleBoxTexture.new()
	sb.texture = tex
	sb.set_texture_margin_all(margin)
	return sb


## Botón de texto para menús.
static func menu_button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(180, 30) if touch() else Vector2(150, 22)
	b.add_theme_font_size_override("font_size", fs(12))
	return b


## Etiqueta sin fondo de panel.
static func plain_label(text: String, size := 10) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", fs(size))
	l.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	return l


## Pone [param panel] en el centro de la vista ahora y cada vez que cambie su tamaño
## (rotar el teléfono o cambiar el tamaño de la ventana).
static func keep_centered(panel: Control) -> void:
	var center := func():
		if panel.is_inside_tree() and panel.visible:
			panel.reset_size()
			panel.position = ((panel.get_viewport_rect().size - panel.size) * 0.5).floor()
	if panel.is_inside_tree() and not panel.get_meta("centered", false):
		panel.set_meta("centered", true)
		var viewport := panel.get_viewport()
		viewport.size_changed.connect(center)
		# Al salir del árbol (cambio de escena) se desconecta: si no, la vista
		# seguiría llamando a un panel ya liberado.
		panel.tree_exiting.connect(func():
			if viewport.size_changed.is_connected(center):
				viewport.size_changed.disconnect(center)
			panel.set_meta("centered", false), CONNECT_ONE_SHOT)
	center.call()
