extends RefCounted
class_name GeoDatabase

## GeoDatabase: costas, fronteras y ciudades reales (Natural Earth, dominio público).
## Los datos se generan con tools/build_geo_data.py y se cargan una única vez bajo demanda.
## Todas las coordenadas se guardan como Vector2(longitud, latitud) en grados.
## Cada ciudad conserva además su código de país (ADM0_A3) para agrupar invasiones.

const DATA_PATH = "res://assets/data/geo.json"

static var _land: Array[PackedVector2Array] = []
static var _land_bounds: Array[Rect2] = []
static var _borders: Array[PackedVector2Array] = []
static var _border_bounds: Array[Rect2] = []
static var _cities: Dictionary = {}
static var _cities_by_pop: Array[Dictionary] = []
static var _loaded := false

static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	if not FileAccess.file_exists(DATA_PATH):
		push_warning("Geography data missing or invalid: " + DATA_PATH)
		return
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	if not parsed is Dictionary:
		push_warning("Geography data missing or invalid: " + DATA_PATH)
		return
	var data: Dictionary = parsed
	for flat in data.get("land", []):
		var poly := _to_points(flat)
		_land.append(poly)
		_land_bounds.append(bounds_of(poly))
	for flat in data.get("borders", []):
		var line := _to_points(flat)
		_borders.append(line)
		_border_bounds.append(bounds_of(line))
	for row in data.get("cities", []):
		var city := {
			"key": row[0], "name_es": row[1], "name_en": row[2],
			"lonlat": Vector2(row[3], row[4]), "population": int(row[5]),
			"country": str(row[6]) if row.size() > 6 else "",
			"names": row[7] if row.size() > 7 and row[7] is Dictionary else {}
		}
		_cities[city["key"]] = city
		_cities_by_pop.append(city)

static func _to_points(flat: Array) -> PackedVector2Array:
	var pts := PackedVector2Array()
	pts.resize(flat.size() / 2)
	for i in pts.size():
		pts[i] = Vector2(flat[i * 2], flat[i * 2 + 1])
	return pts

## Rectángulo que envuelve los puntos
static func bounds_of(pts: PackedVector2Array) -> Rect2:
	if pts.is_empty():
		return Rect2()
	var r := Rect2(pts[0], Vector2.ZERO)
	for p in pts:
		r = r.expand(p)
	return r

static func has_city(key: String) -> bool:
	_ensure_loaded()
	return _cities.has(key)

## {key, name_es, name_en, names, lonlat, population} o {} si no existe
static func get_city(key: String) -> Dictionary:
	_ensure_loaded()
	return _cities.get(key, {})

## Nombre de la ciudad en el idioma actual, con inglés como respaldo.
static func city_name(city: Dictionary) -> String:
	var names: Dictionary = city.get("names", {})
	var key := str(names.get(LocaleStrings.lang, ""))
	if key == "":
		var base := LocaleStrings.lang.get_slice("_", 0)
		key = str(names.get(base, ""))
	if key == "":
		key = str(city.get("name_en", city.get("name_es", "?")))
	return key

## ponytail: cajas lon/lat aproximadas; bastan para agrupar el atlas (algún puerto del
## Mediterráneo puede caer en el continente vecino). Guardar el continente en geo.json si hace falta exactitud.
static func continent_of(lonlat: Vector2) -> String:
	var lon := lonlat.x
	var lat := lonlat.y
	if lon < -25.0:
		return "north_america" if lat > 7.5 else "south_america"
	if lon > 165.0 or (lon > 110.0 and lat < -10.0):
		return "oceania"
	var maghreb := lat < 37.2 and lon > -1.5 and lon < 11.5
	if (lat < 35.8 or maghreb) and lon < 60.0 and not (lon > 32.0 and lat > 12.0):
		return "africa"
	if lon < 50.0 and lat >= 35.8:
		return "europe"
	return "asia"

## Ciudades ordenadas de mayor a menor población
static func get_cities() -> Array[Dictionary]:
	_ensure_loaded()
	return _cities_by_pop

static func get_land() -> Array[PackedVector2Array]:
	_ensure_loaded()
	return _land

static func get_land_bounds() -> Array[Rect2]:
	_ensure_loaded()
	return _land_bounds

static func get_borders() -> Array[PackedVector2Array]:
	_ensure_loaded()
	return _borders

static func get_border_bounds() -> Array[Rect2]:
	_ensure_loaded()
	return _border_bounds
