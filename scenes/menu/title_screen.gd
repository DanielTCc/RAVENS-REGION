extends Control
## Pantalla de inicio: continuar o cargar una partida, nuevo mundo (con
## semilla opcional), opciones y salir.

const GAME_SCENE := "res://scenes/main/main.tscn"
const OptionsMenu := preload("res://scenes/ui/options_menu.gd")
const SaveSlotsMenu := preload("res://scenes/ui/save_slots_menu.gd")
const UpdateMenu := preload("res://scenes/ui/update_menu.gd")

var _seed_edit: LineEdit
var _menu: VBoxContainer
var _options: PanelContainer
var _slots: PanelContainer
var _updates: PanelContainer
var _update_btn: Button
var _bg: TextureRect
var _bg_landscape: Texture2D
var _bg_portrait: Texture2D


func _ready() -> void:
	theme = UiTheme.get_theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	Simulation.clock.paused = true
	_build()
	Audio.set_music_context(&"menu")


func _build() -> void:
	_bg = TextureRect.new()
	_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	add_child(_bg)
	_bg_landscape = UiTheme.load_ui("title_background.png")
	_bg_portrait = UiTheme.load_ui("title_background_portrait.png")
	_update_background()
	resized.connect(_update_background)

	# Todo va en una columna centrada: se acomoda sola en horizontal y en vertical.
	var column := VBoxContainer.new()
	column.set_anchors_preset(Control.PRESET_FULL_RECT)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 6)
	add_child(column)
	var logo_tex := UiTheme.load_ui("title_logo.png")
	if logo_tex != null:
		var logo := TextureRect.new()
		logo.texture = logo_tex
		# Escala entera x2 para que tenga presencia sin perder el pixel art.
		logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		logo.custom_minimum_size = logo_tex.get_size() * 2.0
		logo.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		column.add_child(logo)
	else:
		var title := UiTheme.plain_label("Ravens Region", 28)
		title.add_theme_color_override("font_outline_color", Color.BLACK)
		title.add_theme_constant_override("outline_size", 6)
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.add_child(title)
	var subtitle := UiTheme.plain_label("Simulación de un ecosistema", 11)
	subtitle.add_theme_color_override("font_outline_color", Color.BLACK)
	subtitle.add_theme_constant_override("outline_size", 4)
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(subtitle)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 8)
	column.add_child(gap)

	_menu = VBoxContainer.new()
	_menu.add_theme_constant_override("separation", 5)
	_menu.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(_menu)
	var latest := SaveGame.latest_slot()
	if latest != -1:
		var cont := UiTheme.menu_button("Continuar")
		cont.tooltip_text = "Retoma la partida guardada más reciente."
		cont.pressed.connect(_load_slot.bind(latest))
		_menu.add_child(cont)
	var load_btn := UiTheme.menu_button("Cargar partida")
	load_btn.disabled = latest == -1
	load_btn.pressed.connect(_show_slots)
	_menu.add_child(load_btn)
	var play := UiTheme.menu_button("Nuevo mundo")
	play.pressed.connect(_start)
	_menu.add_child(play)
	var row := HBoxContainer.new()
	row.add_child(UiTheme.plain_label("Semilla", 10))
	_seed_edit = LineEdit.new()
	_seed_edit.placeholder_text = "al azar"
	_seed_edit.add_theme_font_size_override("font_size", UiTheme.fs(10))
	_seed_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_seed_edit.tooltip_text = "Mismo número, mismo mundo. Vacío = uno nuevo al azar."
	_seed_edit.text_submitted.connect(func(_t): _start())
	row.add_child(_seed_edit)
	_menu.add_child(row)
	var opts := UiTheme.menu_button("Opciones")
	opts.pressed.connect(_show_options)
	_menu.add_child(opts)
	_update_btn = UiTheme.menu_button("Buscar actualizaciones")
	_update_btn.tooltip_text = "Busca una versión nueva del juego y la descarga."
	_update_btn.pressed.connect(_show_updates)
	_menu.add_child(_update_btn)
	var quit := UiTheme.menu_button("Salir")
	quit.pressed.connect(func(): Audio.quit_game())
	_menu.add_child(quit)

	var version := UiTheme.plain_label("Versión %s · Godot %d.%d" % [Updater.current_version(), Engine.get_version_info().major, Engine.get_version_info().minor], 8)
	version.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 4)
	add_child(version)

	_options = OptionsMenu.new()
	_options.hide()
	_options.closed.connect(func(): _menu.get_parent().show())
	add_child(_options)

	_slots = SaveSlotsMenu.new()
	_slots.hide()
	_slots.closed.connect(func(): _menu.get_parent().show())
	_slots.slot_chosen.connect(_load_slot)
	add_child(_slots)

	_updates = UpdateMenu.new()
	_updates.hide()
	_updates.closed.connect(func(): _menu.get_parent().show())
	_updates.checked.connect(_on_update_checked)
	add_child(_updates)
	# Una búsqueda silenciosa al abrir: si hay versión nueva, el botón lo avisa.
	_updates.check(true)


func _show_updates() -> void:
	_menu.get_parent().hide()
	_updates.open()


func _on_update_checked(newer: bool, version: String) -> void:
	_update_btn.text = "Actualizar a la %s" % version if newer else "Buscar actualizaciones"


## Fondo vertical en pantallas verticales (si existe) y horizontal en el resto.
func _update_background() -> void:
	var portrait := size.y > size.x
	var tex := _bg_portrait if portrait and _bg_portrait != null else _bg_landscape
	_bg.texture = tex
	if tex == null:
		_bg.hide()


func _show_slots() -> void:
	_menu.get_parent().hide()
	_slots.open(SaveSlotsMenu.Mode.LOAD)


func _load_slot(slot: int) -> void:
	var r := SaveGame.read_slot(slot)
	if not r.ok:
		Audio.play_ui(&"ui_error")
		if not _slots.visible:
			_show_slots()
		_slots.show_status("No se pudo cargar.\n%s" % r.error)
		return
	Simulation.load_game(r.data)
	get_tree().change_scene_to_file(GAME_SCENE)


func _show_options() -> void:
	_menu.get_parent().hide()
	_options.open()


func _start() -> void:
	var text := _seed_edit.text.strip_edges()
	var seed_value := text.to_int() if text.is_valid_int() else (hash(text) if text != "" else randi())
	Simulation.start(seed_value)
	get_tree().change_scene_to_file(GAME_SCENE)
