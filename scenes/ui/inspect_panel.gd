extends PanelContainer
## Ficha del cuervo o animal seleccionado: estadísticas, necesidades, lo que
## piensa hacer y lo que sabe del mundo. Se actualiza en cada tick.

signal closed

var view: Node2D
var organism: CrowState

var _title: Label
var _body: RichTextLabel


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	add_child(box)
	var header := HBoxContainer.new()
	box.add_child(header)
	_title = Label.new()
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.add_theme_font_size_override("font_size", UiTheme.fs(11))
	_title.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	header.add_child(_title)
	var close := Button.new()
	close.name = "Cerrar"
	close.text = "X"
	close.tooltip_text = "Cerrar"
	close.focus_mode = Control.FOCUS_NONE
	close.custom_minimum_size = Vector2.ONE * (UiTheme.icon_button_size() if UiTheme.touch() else 18)
	close.pressed.connect(func(): hide(); closed.emit())
	header.add_child(close)
	_body = RichTextLabel.new()
	_body.bbcode_enabled = true
	_body.scroll_active = true
	_body.custom_minimum_size = Vector2(0, 60)
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.add_theme_font_size_override("normal_font_size", UiTheme.fs(9))
	_body.add_theme_font_size_override("bold_font_size", UiTheme.fs(10))
	box.add_child(_body)


func set_close_icon(icon: Texture2D) -> void:
	if icon == null:
		return
	var b: Button = find_child("Cerrar", true, false)
	b.text = ""
	b.icon = icon
	b.expand_icon = UiTheme.touch()


func show_for(target: CrowState) -> void:
	organism = target
	show()
	refresh()


func refresh() -> void:
	if not visible or organism == null or view == null or view.ecosystem == null:
		return
	if organism.remains_gone:
		_title.text = organism.name
		_body.text = "Su cuerpo ya se descompuso: no queda nada que mirar."
		return
	_title.text = "Ficha de %s" % OrganismSheet.title(organism)
	var label: String = view.action_label(organism) if organism.alive else ""
	var scroll := _body.get_v_scroll_bar().value
	_body.text = OrganismSheet.text(organism, view.ecosystem, label)
	_body.get_v_scroll_bar().value = scroll
