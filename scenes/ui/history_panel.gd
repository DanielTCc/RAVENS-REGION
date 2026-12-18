extends PanelContainer
## Panel con la historia de vida de un cuervo: resumen y acontecimientos,
## del más reciente al más antiguo. Solo lee el estado; no lo modifica.

signal closed

const MAX_LINES := 300

var view: Node2D
var crow: CrowState
var important_only := true

var _title: Label
var _summary: Label
var _list: RichTextLabel
var _filter: CheckBox
var _last_count := -1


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
	_filter = CheckBox.new()
	_filter.text = "Solo lo importante"
	_filter.button_pressed = important_only
	_filter.focus_mode = Control.FOCUS_NONE
	_filter.add_theme_font_size_override("font_size", UiTheme.fs(9))
	_filter.toggled.connect(func(on): important_only = on; refresh(true))
	header.add_child(_filter)
	var close := Button.new()
	close.name = "Cerrar"
	close.text = "X"
	close.tooltip_text = "Cerrar"
	close.focus_mode = Control.FOCUS_NONE
	close.custom_minimum_size = Vector2.ONE * (UiTheme.icon_button_size() if UiTheme.touch() else 18)
	close.pressed.connect(func(): hide(); closed.emit())
	header.add_child(close)
	_summary = Label.new()
	_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_summary.add_theme_font_size_override("font_size", UiTheme.fs(9))
	_summary.add_theme_color_override("font_color", Color(0.85, 0.85, 0.75))
	_summary.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	box.add_child(_summary)
	_list = RichTextLabel.new()
	_list.bbcode_enabled = true
	_list.scroll_active = true
	_list.custom_minimum_size = Vector2(0, 60)
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.add_theme_font_size_override("normal_font_size", UiTheme.fs(9))
	box.add_child(_list)


static func _short_time(tick: int) -> String:
	return "Día %d · %02d:%02d" % [SimTime.day(tick) + 1, SimTime.hour(tick), SimTime.minute(tick)]


func set_close_icon(icon: Texture2D) -> void:
	if icon == null:
		return
	var b: Button = find_child("Cerrar", true, false)
	b.text = ""
	b.icon = icon
	b.expand_icon = UiTheme.touch()


func show_for(target: CrowState) -> void:
	crow = target
	show()
	refresh(true)


## Reconstruye la lista si hubo eventos nuevos (o si [param force]).
func refresh(force := false) -> void:
	if not visible or crow == null or view == null or view.ecosystem == null:
		return
	var eco: EcosystemState = view.ecosystem
	if not force and eco.events.size() == _last_count:
		_summary.text = HistoryText.summary(crow)
		return
	_last_count = eco.events.size()
	_title.text = "Historia de %s" % crow.name
	_summary.text = HistoryText.summary(crow)
	var events := HistoryText.events_for(eco, crow.id, important_only)
	var lines: PackedStringArray = []
	for i in range(events.size() - 1, maxi(-1, events.size() - 1 - MAX_LINES), -1):
		var e: Dictionary = events[i]
		var text := HistoryText.describe(e, eco)
		if text == "":
			continue
		var color := "#e0c070" if e.type in ["crow_born", "crow_died"] else ("#a8c8e8" if e.type == "decision" else "#ffffff")
		lines.append("[color=#8a8a80]%s[/color]  [color=%s]%s[/color]" % [_short_time(int(e.tick)), color, text.replace("[", "[lb]")])
	if lines.is_empty():
		lines.append("Todavía no pasó nada.")
	_list.text = "\n".join(lines)
