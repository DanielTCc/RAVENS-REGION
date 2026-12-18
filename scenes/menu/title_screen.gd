extends Control
## Pantalla de inicio: continuar o cargar una partida, nuevo mundo (con
## semilla opcional), opciones y salir.

const GAME_SCENE := "res://scenes/main/main.tscn"
const OptionsMenu := preload("res://scenes/ui/options_menu.gd")
const SaveSlotsMenu := preload("res://scenes/ui/save_slots_menu.gd")

var _seed_edit: LineEdit
var _menu: VBoxContainer
var _options: PanelContainer
var _slots: PanelContainer


func _ready() -> void:
	theme = UiTheme.get_theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	Simulation.clock.paused = true
	_build()


func _build() -> void:
	var bg_tex := UiTheme.load_ui("title_background.png")
	if bg_tex != null:
		var bg := TextureRect.new()
		bg.texture = bg_tex
		bg.set_anchors_preset(Control.PRESET_FULL_RECT)
		bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		add_child(bg)
	else:
		var bg := ColorRect.new()
		bg.color = Color("1f2433")
		bg.set_anchors_preset(Control.PRESET_FULL_RECT)
		add_child(bg)

	var logo_tex := UiTheme.load_ui("title_logo.png")
	if logo_tex != null:
		var logo := TextureRect.new()
		logo.texture = logo_tex
		# Escala entera x2 para que tenga presencia sin perder el pixel art.
		logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		logo.size = logo_tex.get_size() * 2.0
		logo.position = Vector2((640 - logo.size.x) / 2.0, 60 - logo.size.y / 2.0)
		add_child(logo)
	else:
		var title := UiTheme.plain_label("Ravens Region", 28)
		title.add_theme_color_override("font_outline_color", Color.BLACK)
		title.add_theme_constant_override("outline_size", 6)
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		title.set_anchors_preset(Control.PRESET_TOP_WIDE)
		title.offset_top = 48
		add_child(title)
	var subtitle := UiTheme.plain_label("Simulación de un ecosistema", 11)
	subtitle.add_theme_color_override("font_outline_color", Color.BLACK)
	subtitle.add_theme_constant_override("outline_size", 4)
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.set_anchors_preset(Control.PRESET_TOP_WIDE)
	subtitle.offset_top = 112
	add_child(subtitle)

	_menu = VBoxContainer.new()
	_menu.add_theme_constant_override("separation", 5)
	_menu.position = Vector2(245, 150)
	add_child(_menu)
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
	_seed_edit.add_theme_font_size_override("font_size", 10)
	_seed_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_seed_edit.tooltip_text = "Mismo número, mismo mundo. Vacío = uno nuevo al azar."
	_seed_edit.text_submitted.connect(func(_t): _start())
	row.add_child(_seed_edit)
	_menu.add_child(row)
	var opts := UiTheme.menu_button("Opciones")
	opts.pressed.connect(_show_options)
	_menu.add_child(opts)
	var quit := UiTheme.menu_button("Salir")
	quit.pressed.connect(func(): get_tree().quit())
	_menu.add_child(quit)

	var version := UiTheme.plain_label("Prototipo · Godot %d.%d" % [Engine.get_version_info().major, Engine.get_version_info().minor], 8)
	version.position = Vector2(4, 346)
	add_child(version)

	_options = OptionsMenu.new()
	_options.hide()
	_options.closed.connect(func(): _menu.show())
	add_child(_options)

	_slots = SaveSlotsMenu.new()
	_slots.hide()
	_slots.closed.connect(func(): _menu.show())
	_slots.slot_chosen.connect(_load_slot)
	add_child(_slots)


func _show_slots() -> void:
	_menu.hide()
	_slots.open(SaveSlotsMenu.Mode.LOAD)


func _load_slot(slot: int) -> void:
	var r := SaveGame.read_slot(slot)
	if not r.ok:
		if not _slots.visible:
			_show_slots()
		_slots.show_status("No se pudo cargar.\n%s" % r.error)
		return
	Simulation.load_game(r.data)
	get_tree().change_scene_to_file(GAME_SCENE)


func _show_options() -> void:
	_menu.hide()
	_options.open()


func _start() -> void:
	var text := _seed_edit.text.strip_edges()
	var seed_value := text.to_int() if text.is_valid_int() else (hash(text) if text != "" else randi())
	Simulation.start(seed_value)
	get_tree().change_scene_to_file(GAME_SCENE)
