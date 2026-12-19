extends SceneTree
## Pruebas sin interfaz (y sin red) de la búsqueda de actualizaciones.
## Ejecutar: godot --headless --path . -s res://tests/test_updater.gd

var _failures := 0


func _initialize() -> void:
	_test_compare_versions()
	_test_parse_release()
	_test_bad_responses()
	print("RESULTADO: %s" % ("OK" if _failures == 0 else "%d FALLOS" % _failures))
	quit(1 if _failures > 0 else 0)


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   ", msg)
	else:
		_failures += 1
		printerr("  FALLO ", msg)


func _test_compare_versions() -> void:
	print("Comparar versiones")
	_check(Updater.compare_versions("0.2.0", "0.1.0") == 1, "0.2.0 es más nueva que 0.1.0")
	_check(Updater.compare_versions("0.1.0", "0.2.0") == -1, "0.1.0 es más vieja que 0.2.0")
	_check(Updater.compare_versions("v0.2.0", "0.2.0") == 0, "ignora la v del tag")
	_check(Updater.compare_versions("0.10.0", "0.9.0") == 1, "compara números, no texto")
	_check(Updater.compare_versions("1.0", "1.0.0") == 0, "partes faltantes valen 0")
	_check(Updater.compare_versions("0.3.0-beta", "0.2.9") == 1, "ignora sufijos")
	_check(Updater.current_version() != "", "conoce la versión instalada (%s)" % Updater.current_version())


func _test_parse_release() -> void:
	print("Leer el último release")
	var body := JSON.stringify({
		"tag_name": "v0.3.0",
		"html_url": "https://github.com/DanielTCc/RAVENS-REGION/releases/tag/v0.3.0",
		"body": "Novedades\n\n**Qué trae**\n- Algo `nuevo`.",
		"assets": [
			{"name": "RavensRegion-v0.3.0-windows.exe", "browser_download_url": "https://x/exe", "size": 100},
			{"name": "RavensRegion-v0.3.0-android.apk", "browser_download_url": "https://x/apk", "size": 2097152},
		],
	})
	var r := Updater.parse_release(body)
	_check(r.ok, "la respuesta se entiende")
	_check(r.version == "0.3.0", "versión sin la v (%s)" % r.version)
	_check(r.apk_url == "https://x/apk" and r.apk_size == 2097152, "encuentra el APK entre los archivos")
	_check(Updater.short_notes(r.notes) == "Novedades\nQué trae\n- Algo nuevo.", "notas cortas sin marcas")
	var no_apk := Updater.parse_release(JSON.stringify({"tag_name": "v0.3.0", "assets": []}))
	_check(no_apk.ok and no_apk.apk_url == "", "sin APK no falla (abre la página)")


func _test_bad_responses() -> void:
	print("Respuestas inválidas")
	_check(not Updater.parse_release("no es json").ok, "texto que no es JSON")
	_check(not Updater.parse_release(JSON.stringify({"message": "Not Found"})).ok, "error de la API")
