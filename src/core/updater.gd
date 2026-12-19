class_name Updater
extends RefCounted
## Búsqueda de versiones nuevas en los releases de GitHub.
##
## Lógica pura (sin red): interpreta la respuesta de la API y compara
## versiones. La descarga la hace el menú de actualizaciones con un
## HTTPRequest; la instalación del APK la hace Android al abrir el enlace.

const REPO := "DanielTCc/RAVENS-REGION"
const LATEST_URL := "https://api.github.com/repos/%s/releases/latest" % REPO
const RELEASES_PAGE := "https://github.com/%s/releases/latest" % REPO


## Versión instalada (application/config/version del proyecto).
static func current_version() -> String:
	return String(ProjectSettings.get_setting("application/config/version", "0.0.0"))


## Compara versiones "1.2.3" (acepta una "v" delante y partes faltantes).
## Devuelve -1 si a < b, 0 si son iguales, 1 si a > b.
static func compare_versions(a: String, b: String) -> int:
	var pa := _parts(a)
	var pb := _parts(b)
	for i in maxi(pa.size(), pb.size()):
		var x: int = pa[i] if i < pa.size() else 0
		var y: int = pb[i] if i < pb.size() else 0
		if x != y:
			return -1 if x < y else 1
	return 0


## Datos útiles de la respuesta de /releases/latest:
## {"ok", "version", "apk_url", "apk_size", "page_url", "notes", "error"}.
static func parse_release(body: String) -> Dictionary:
	var json := JSON.new()
	if json.parse(body) != OK:
		return {"ok": false, "error": "La respuesta del servidor no es válida."}
	var data = json.data
	if not (data is Dictionary) or not data.has("tag_name"):
		return {"ok": false, "error": "La respuesta del servidor no es válida."}
	var apk_url := ""
	var apk_size := 0
	for asset in data.get("assets", []):
		var name := String(asset.get("name", ""))
		if name.to_lower().ends_with(".apk"):
			apk_url = String(asset.get("browser_download_url", ""))
			apk_size = int(asset.get("size", 0))
			break
	return {
		"ok": true,
		"version": String(data.tag_name).trim_prefix("v").trim_prefix("V"),
		"apk_url": apk_url,
		"apk_size": apk_size,
		"page_url": String(data.get("html_url", RELEASES_PAGE)),
		"notes": String(data.get("body", "")),
		"error": "",
	}


## Primeras líneas de las notas, sin marcas de Markdown, para mostrar en el menú.
## Las líneas largas se cortan para que entren en la pantalla vertical del teléfono.
static func short_notes(notes: String, max_lines: int = 5, max_chars: int = 44) -> String:
	var out: PackedStringArray = []
	for line in notes.replace("\r", "").split("\n"):
		var l := line.strip_edges().replace("**", "").replace("`", "")
		if l == "":
			continue
		out.append(l if l.length() <= max_chars else l.left(max_chars - 1).strip_edges() + "…")
		if out.size() >= max_lines:
			break
	return "\n".join(out)


static func _parts(v: String) -> Array[int]:
	var out: Array[int] = []
	var clean := v.strip_edges().trim_prefix("v").trim_prefix("V")
	clean = clean.split("-")[0]  # sin sufijos como "-beta"
	for p in clean.split("."):
		out.append(p.to_int() if p.is_valid_int() else 0)
	return out
