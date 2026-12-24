extends Control
class_name GeoSilhouette

## GeoSilhouette: dibuja una región real (costas y fronteras) como fondo decorativo.
## Sólo se redibuja al cambiar la geografía, así que no cuesta nada en reposo.

var _outlines: Array[PackedVector2Array] = []
var _fills: Array[FilledPolygon] = []
var _borders: Array[PackedVector2Array] = []
var _border_stroke: FilledPolygon = null
var _coast_stroke: FilledPolygon = null
var _color: Color = Color.WHITE

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

## `geo` = {"land": [polígonos], "borders": [polilíneas]} en coordenadas locales del control.
## La triangulación se guarda en el propio diccionario para reutilizarla si se vuelve a mostrar.
func set_geography(geo: Dictionary, color: Color) -> void:
	if not geo.has("fills"):
		geo["fills"] = FilledPolygon.build_all(geo.get("land", []))
	_fills = geo["fills"]
	if not geo.has("outlines"):
		var outlines: Array[PackedVector2Array] = []
		for poly in geo.get("land", []):
			if not poly.is_empty():
				outlines.append(TerritoryMap2D._closed(poly))
		geo["outlines"] = outlines
	_outlines = geo["outlines"]
	_borders.assign(geo.get("borders", []))
	if not geo.has("border_stroke_12"):
		geo["border_stroke_12"] = FilledPolygon.build_stroke_batch(_borders, 1.2)
	_border_stroke = geo["border_stroke_12"]
	if not geo.has("coast_stroke_20"):
		geo["coast_stroke_20"] = FilledPolygon.build_stroke_batch(_outlines, 2.0)
	_coast_stroke = geo["coast_stroke_20"]
	_color = color
	queue_redraw()

func _draw() -> void:
	var fill := Color(_color, 0.10)
	var coast := Color(_color.lightened(0.2), 0.35)
	for f in _fills:
		f.draw(self, fill)
	if _border_stroke != null:
		_border_stroke.draw(self, Color(1, 1, 1, 0.05))
	if _coast_stroke != null:
		_coast_stroke.draw(self, coast)
