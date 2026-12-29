extends RefCounted
class_name SaveStorage

## SaveStorage: capa de persistencia atómica para partidas y preferencias de privacidad.
## Gestiona archivos temporales (.tmp), respaldo automático (.previous), cuarentena (.corrupt),
## validación de versión y caché de texto para evitar JSON.parse() redundante en cada guardado.

const MAX_SAVE_BYTES := 2_000_000
const MAX_PRIVACY_BYTES := 4096

var last_saved_text := ""
var last_saved_path := ""

func invalidate_cache() -> void:
	last_saved_text = ""
	last_saved_path = ""

func cache(path: String, text: String) -> void:
	last_saved_path = path
	last_saved_text = text

static func privacy_path_for(save_path: String) -> String:
	return save_path + ".privacy.json"

## Escritura atómica en disco: nunca trunca el destino y limpia .tmp si falla escritura o rename.
static func write_text_atomic(path: String, text: String) -> Error:
	var tmp_path := path + ".tmp"
	var file := FileAccess.open(tmp_path, FileAccess.WRITE)
	if not file:
		return FileAccess.get_open_error()
	file.store_string(text)
	file.flush()
	var error := file.get_error()
	file.close()
	if error != OK:
		DirAccess.remove_absolute(tmp_path)
		return error
	var rename_err := DirAccess.rename_absolute(tmp_path, path)
	if rename_err != OK:
		DirAccess.remove_absolute(tmp_path)
	return rename_err

## Lee y valida un guardado JSON comprobando tamaño y compatibilidad de versión.
static func read_save(path: String, max_version: int) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if not file:
		return {"error": FileAccess.get_open_error()}
	if file.get_length() > MAX_SAVE_BYTES:
		return {"error": ERR_INVALID_DATA}
	var json := JSON.new()
	var text := file.get_as_text()
	if json.parse(text) != OK or not json.data is Dictionary:
		return {"error": ERR_PARSE_ERROR}
	if json.data.has("version"):
		var version: Variant = json.data["version"]
		if not (version is int or version is float) or not is_finite(float(version)) or float(version) < 0.0 or float(version) != floorf(float(version)):
			return {"error": ERR_INVALID_DATA}
		if float(version) > max_version:
			return {"error": ERR_UNAVAILABLE}
	return {"error": OK, "data": json.data, "text": text}

## Apartado seguro de archivos ilegibles sin sobrescribir una cuarentena previa.
static func quarantine_corrupt(path: String) -> Error:
	var corrupt_path := path + ".corrupt"
	if FileAccess.file_exists(corrupt_path):
		corrupt_path += ".%d" % Time.get_ticks_usec()
	return DirAccess.rename_absolute(path, corrupt_path)

## Guarda `text` en `save_path` rotando el contenido previo a `.previous`.
## `writer` permite a pruebas unitarias interceptar escrituras (p. ej. SaveCountingHarness).
func commit_save(save_path: String, text: String, max_version: int, writer: Callable) -> Error:
	if FileAccess.file_exists(save_path):
		var disk_text := FileAccess.get_file_as_string(save_path)
		if last_saved_path == save_path and not last_saved_text.is_empty() and disk_text == last_saved_text:
			if disk_text == text:
				return OK
			var prev_err: Error = writer.call(save_path + ".previous", disk_text)
			if prev_err != OK:
				return prev_err
		else:
			var previous := read_save(save_path, max_version)
			if previous["error"] == ERR_UNAVAILABLE:
				return ERR_UNAVAILABLE
			if previous["error"] == OK:
				if previous["text"] == text:
					cache(save_path, text)
					return OK
				var prev_err: Error = writer.call(save_path + ".previous", previous["text"])
				if prev_err != OK:
					return prev_err
			elif previous["error"] in [ERR_PARSE_ERROR, ERR_INVALID_DATA]:
				var rename_err := quarantine_corrupt(save_path)
				if rename_err != OK:
					return rename_err
			else:
				return previous["error"]
	var write_err: Error = writer.call(save_path, text)
	if write_err == OK:
		cache(save_path, text)
	return write_err

static func write_privacy(save_path: String, settings: Dictionary, writer: Callable) -> Error:
	return writer.call(privacy_path_for(save_path), JSON.stringify({
		"share_analytics": bool(settings["share_analytics"]),
		"share_crashes": bool(settings["share_crashes"]),
	}))

static func apply_privacy_sidecar(save_path: String, settings: Dictionary) -> void:
	var file := FileAccess.open(privacy_path_for(save_path), FileAccess.READ)
	if not file or file.get_length() > MAX_PRIVACY_BYTES:
		return
	var json := JSON.new()
	if json.parse(file.get_as_text()) != OK or not json.data is Dictionary:
		return
	var saved: Dictionary = json.data
	for key in ["share_analytics", "share_crashes"]:
		# Si las dos copias discrepan (p. ej. falló una escritura), gana la opción más privada.
		if saved.get(key) is bool:
			settings[key] = settings[key] and saved[key]
