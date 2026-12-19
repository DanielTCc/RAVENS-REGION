extends PanelContainer
## Menú "Buscar actualizaciones": consulta el último release en GitHub y, si
## hay una versión nueva, abre la descarga del APK. Android pide confirmar la
## instalación al terminar de bajarlo (la primera vez, también permiso para
## instalar desde el navegador).

signal closed
## Se emite al terminar una búsqueda: si hay una versión más nueva y cuál.
signal checked(newer: bool, version: String)

var _status: Label
var _notes: Label
var _download: Button
var _retry: Button
var _http: HTTPRequest
var _release: Dictionary = {}
var _busy := false
## Búsqueda en segundo plano (al abrir la pantalla de inicio): sin sonidos de error.
var _silent := false


func _init() -> void:
	theme = UiTheme.get_theme()
	add_theme_stylebox_override("panel", UiTheme.menu_panel_style())
	mouse_filter = Control.MOUSE_FILTER_STOP
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 5)
	add_child(box)
	var title := UiTheme.plain_label("Actualizaciones", 14)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	_status = UiTheme.plain_label("", 10)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_status)
	_notes = UiTheme.plain_label("", 9)
	_notes.modulate = Color(1, 1, 1, 0.85)
	box.add_child(_notes)
	_download = UiTheme.menu_button("Descargar e instalar")
	_download.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_download.pressed.connect(_open_download)
	box.add_child(_download)
	_retry = UiTheme.menu_button("Buscar de nuevo")
	_retry.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_retry.pressed.connect(check.bind(false))
	box.add_child(_retry)
	var back := UiTheme.menu_button("Volver")
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back.pressed.connect(func(): hide(); closed.emit())
	box.add_child(back)
	_http = HTTPRequest.new()
	_http.timeout = 15.0
	_http.request_completed.connect(_on_completed)
	add_child(_http)


## Muestra el menú y busca. Si ya hay un resultado de esta sesión, lo reusa.
func open() -> void:
	show()
	_silent = false
	if _release.is_empty() and not _busy:
		check()
	else:
		_show_result()


## Consulta GitHub. Con [param silent] no suena nada si falla (búsqueda al iniciar).
func check(silent: bool = false) -> void:
	if _busy:
		return
	_busy = true
	_silent = silent
	_release = {}
	_set_status("Buscando actualizaciones…\nVersión instalada: %s" % Updater.current_version(), "")
	_download.hide()
	_retry.hide()
	var headers := ["Accept: application/vnd.github+json", "User-Agent: RavensRegion/%s" % Updater.current_version()]
	var err := _http.request(Updater.LATEST_URL, headers)
	if err != OK:
		_busy = false
		_fail("No se pudo iniciar la búsqueda (%s)." % error_string(err))


func _on_completed(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	_busy = false
	if result != HTTPRequest.RESULT_SUCCESS:
		_fail("Sin conexión con GitHub. Revisa tu internet.")
		return
	if code == 404:
		_fail("Todavía no hay versiones publicadas.")
		return
	if code != 200:
		_fail("GitHub respondió con un error (%d)." % code)
		return
	var r := Updater.parse_release(body.get_string_from_utf8())
	if not r.ok:
		_fail(r.error)
		return
	_release = r
	_show_result()
	checked.emit(is_newer(), String(r.version))


## True si el último resultado es una versión más nueva que la instalada.
func is_newer() -> bool:
	return not _release.is_empty() and Updater.compare_versions(_release.version, Updater.current_version()) > 0


func _show_result() -> void:
	if _busy:
		return
	if _release.is_empty():
		return
	_retry.show()
	if is_newer():
		var size_txt := " (%.1f MB)" % (_release.apk_size / 1048576.0) if _release.apk_size > 0 else ""
		_set_status("Hay una versión nueva: %s%s\nTienes la %s." % [_release.version, size_txt, Updater.current_version()],
				Updater.short_notes(_release.notes))
		_download.visible = true
		_download.text = "Descargar e instalar" if _release.apk_url != "" else "Ver la versión nueva"
	else:
		_set_status("Tienes la última versión (%s)." % Updater.current_version(), "")
		_download.hide()


func _open_download() -> void:
	var url: String = _release.apk_url if _release.apk_url != "" else _release.page_url
	var err := OS.shell_open(url)
	if err != OK:
		_set_status("No se pudo abrir la descarga (%s).\nBájala desde:\n%s" % [error_string(err), Updater.RELEASES_PAGE], "")
		return
	_set_status("Descargando %s en el navegador…\nCuando termine, toca el archivo para instalarlo.\nTus partidas se conservan." % _release.version, "")


func _fail(msg: String) -> void:
	_set_status(msg, "")
	_download.hide()
	_retry.show()
	if not _silent:
		Audio.play_ui(&"ui_error")


func _set_status(text: String, notes: String) -> void:
	_status.text = text
	_notes.text = notes
	_notes.visible = notes != ""
	_center.call_deferred()


func _center() -> void:
	if not visible:
		return
	reset_size()
	position = (get_viewport_rect().size - size) * 0.5
