extends Node2D
class_name TerritoryMap2D

## TerritoryMap2D: Sistema de partición territorial Voronoi y mapa político de estados (Estética State.io)
## Divide el área de juego en polígonos territoriales de influencia por cada base,
## dibuja fronteras nítidas y realiza transiciones suaves de color al ser conquistadas las bases.
## Con geografía (costas y fronteras reales de LevelGenerator) cada territorio se recorta a tierra
## firme y el mar queda sin dueño; sin ella, las celdas cubren todo el rectángulo del mapa.

class TerritoryCell extends RefCounted:
	var base_node: BaseNode = null
	var capital_pos: Vector2 = Vector2.ZERO
	## Celda Voronoi convexa completa (lógica de juego y búsqueda por punto)
	var polygon: PackedVector2Array = PackedVector2Array()
	## Partes visibles: la celda recortada a tierra firme (o la celda entera sin geografía)
	var pieces: Array[PackedVector2Array] = []
	var outlines: Array[PackedVector2Array] = []
	## Las mismas partes trianguladas una vez para rellenarlas sin coste en cada redibujado
	var fills: Array[FilledPolygon] = []

	# Colores para interpolación suave
	var current_color: Color = Color.WHITE
	var target_color: Color = Color.WHITE
	var start_color: Color = Color.WHITE

	# Transición y feedback de conquista
	var transition_progress: float = 1.0 # 0.0 (inicio) a 1.0 (finalizado)
	var flash_intensity: float = 0.0

@export var map_bounds: Rect2 = Rect2(0, 0, 1080, 1920)
@export var territory_alpha: float = 0.30
@export var neutral_alpha: float = 0.14
@export var border_color: Color = Color(1.0, 1.0, 1.0, 0.40)
@export var border_width: float = 3.5
@export var transition_duration: float = 0.65
@export var land_color: Color = Color(0.19, 0.22, 0.26)
@export var coast_color: Color = Color(0.45, 0.62, 0.75, 0.35)
@export var country_border_color: Color = Color(1.0, 1.0, 1.0, 0.10)

var cells: Array[TerritoryCell] = []
## Radio del islote que se dibuja bajo una capital sin tierra propia (en radios de la base)
const ISLET_RADIUS_FACTOR := 1.9
var land: Array[PackedVector2Array] = []
var country_borders: Array[PackedVector2Array] = []
var _land_bounds: Array[Rect2] = []
var _land_fills: Array[FilledPolygon] = []
var _land_outlines: Array[PackedVector2Array] = []
var _border_stroke: FilledPolygon = null
var _coast_stroke: FilledPolygon = null
var _cell_shadow_stroke: FilledPolygon = null
var _cell_border_stroke: FilledPolygon = null
var _stroke_border_width := -1.0

func _ready() -> void:
	EventBus.base_captured.connect(func(base, _prev, new_faction): on_base_conquered(base, new_faction))
	set_process(false)
	queue_redraw()

## `geo` = {"land": [polígonos], "borders": [polilíneas]} en coordenadas del mapa (opcional)
func generate_map(bases: Array, bounds: Rect2 = Rect2(), geo: Dictionary = {}) -> void:
	if bounds.size.x > 0 and bounds.size.y > 0:
		map_bounds = bounds
	land.assign(geo.get("land", []))
	country_borders.assign(geo.get("borders", []))
	if not geo.has("land_bounds"):
		var lb: Array[Rect2] = []
		for poly in land:
			lb.append(GeoDatabase.bounds_of(poly))
		geo["land_bounds"] = lb
	_land_bounds = geo["land_bounds"]
	if not geo.has("fills"):
		geo["fills"] = FilledPolygon.build_all(land)
	_land_fills = geo["fills"]
	if not geo.has("outlines"):
		var outlines: Array[PackedVector2Array] = []
		for poly in land:
			if not poly.is_empty():
				outlines.append(_closed(poly))
		geo["outlines"] = outlines
	_land_outlines = geo["outlines"]
	if not geo.has("border_stroke_10"):
		geo["border_stroke_10"] = FilledPolygon.build_stroke_batch(country_borders, 1.0)
	_border_stroke = geo["border_stroke_10"]
	if not geo.has("coast_stroke_18"):
		geo["coast_stroke_18"] = FilledPolygon.build_stroke_batch(_land_outlines, 1.8)
	_coast_stroke = geo["coast_stroke_18"]

	cells.clear()
	var valid_bases: Array[BaseNode] = []
	for b in bases:
		if is_instance_valid(b):
			valid_bases.append(b)

	# Generación de teselado Voronoi acotado mediante recorte de semiplanos convexos
	for i in range(valid_bases.size()):
		var base_i = valid_bases[i]
		var pos_i = base_i.global_position

		# Iniciar con el polígono rectangular delimitador del mapa
		var current_poly = _get_initial_bounding_polygon(map_bounds)

		for j in range(valid_bases.size()):
			if i == j:
				continue
			var base_j = valid_bases[j]
			var pos_j = base_j.global_position

			if pos_i.distance_squared_to(pos_j) < 0.01:
				continue

			# La mediatriz equidistante entre base_i y base_j
			var midpoint = (pos_i + pos_j) * 0.5
			var normal = (pos_j - pos_i).normalized()

			# Recortar polígono con el semiplano donde (X - midpoint) . normal <= 0
			current_poly = clip_polygon_halfplane(current_poly, midpoint, normal)
			if current_poly.size() < 3:
				break

		var cell = TerritoryCell.new()
		cell.base_node = base_i
		cell.capital_pos = pos_i
		cell.polygon = current_poly
		var init_col = get_faction_territory_color(base_i.faction)
		cell.current_color = init_col
		cell.target_color = init_col
		cell.start_color = init_col
		cells.append(cell)

	_build_pieces()
	for cell in cells:
		for piece in cell.pieces:
			cell.outlines.append(_closed(piece))
	_stroke_border_width = -1.0
	_rebuild_cell_strokes()
	set_process(false)
	queue_redraw()

func _rebuild_cell_strokes() -> void:
	_stroke_border_width = border_width
	var all_outlines: Array = []
	for cell in cells:
		all_outlines.append_array(cell.outlines)
	var pair := FilledPolygon.build_stroke_batch_pair(all_outlines, border_width + 1.2, border_width)
	_cell_shadow_stroke = pair[0] if pair.size() > 0 else null
	_cell_border_stroke = pair[1] if pair.size() > 1 else null

## Recorta cada celda a la tierra firme (o la deja entera si el nivel no tiene geografía)
func _build_pieces() -> void:
	for cell in cells:
		cell.pieces.clear()
		if cell.polygon.size() < 3:
			continue
		if land.is_empty():
			cell.pieces.append(cell.polygon)
			cell.fills = FilledPolygon.build_all(cell.pieces)
			continue
		var cell_bounds := GeoDatabase.bounds_of(cell.polygon)
		for i in land.size():
			var lb := _land_bounds[i]
			if not cell_bounds.intersects(lb):
				continue
			# Celda convexa: si las 4 esquinas del rectángulo están dentro, el polígono cabe entero sin Clipper
			if cell_bounds.encloses(lb) and _rect_in_convex(lb, cell.polygon):
				if land[i].size() >= 3:
					cell.pieces.append(land[i])
				continue
			for piece in Geometry2D.intersect_polygons(cell.polygon, land[i]):
				if piece.size() >= 3:
					cell.pieces.append(piece)
		# Capital en una isla diminuta o en el mar: un islote alrededor mantiene visible su dueño
		var has_capital := false
		for p in cell.pieces:
			if Geometry2D.is_point_in_polygon(cell.capital_pos, p):
				has_capital = true
				break
		if not has_capital:
			var r = cell.base_node.radius * ISLET_RADIUS_FACTOR
			for piece in Geometry2D.intersect_polygons(_circle(cell.capital_pos, r), cell.polygon):
				cell.pieces.append(piece)
		cell.fills = FilledPolygon.build_all(cell.pieces)

static func _rect_in_convex(rect: Rect2, poly: PackedVector2Array) -> bool:
	return Geometry2D.is_point_in_polygon(rect.position, poly) \
		and Geometry2D.is_point_in_polygon(Vector2(rect.end.x, rect.position.y), poly) \
		and Geometry2D.is_point_in_polygon(rect.end, poly) \
		and Geometry2D.is_point_in_polygon(Vector2(rect.position.x, rect.end.y), poly)

static func _circle(center: Vector2, r: float, segments: int = 32) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in segments:
		pts.append(center + Vector2.from_angle(TAU * i / segments) * r)
	return pts

func _process(delta: float) -> void:
	var has_active_animation = false

	for cell in cells:
		if cell.transition_progress < 1.0:
			cell.transition_progress = minf(1.0, cell.transition_progress + (delta / transition_duration))
			var t = smoothstep(0.0, 1.0, cell.transition_progress)
			cell.current_color = cell.start_color.lerp(cell.target_color, t)
			has_active_animation = true

		if cell.flash_intensity > 0.0:
			cell.flash_intensity = maxf(0.0, cell.flash_intensity - delta * 2.2)
			has_active_animation = true

	if has_active_animation:
		queue_redraw()
	else:
		set_process(false)

func on_base_conquered(base: BaseNode, new_faction: int) -> void:
	var cell = get_cell_for_base(base)
	if cell:
		cell.start_color = cell.current_color
		cell.target_color = get_faction_territory_color(new_faction)
		cell.transition_progress = 1.0 if GameManager.settings["reduced_motion"] else 0.0
		cell.flash_intensity = 0.0 if GameManager.settings["reduced_motion"] else 0.45
		if GameManager.settings["reduced_motion"]:
			cell.current_color = cell.target_color
		else:
			set_process(true)
		queue_redraw()

func get_cell_for_base(base: BaseNode) -> TerritoryCell:
	for cell in cells:
		if cell.base_node == base:
			return cell
	return null

func get_faction_territory_color(faction: int) -> Color:
	var base_col = GameManager.faction_color(faction)
	var alpha = neutral_alpha if faction == GameManager.Faction.NEUTRAL else territory_alpha
	return Color(base_col, alpha)

func _draw() -> void:
	if cells.is_empty() and land.is_empty():
		return
	if not is_equal_approx(_stroke_border_width, border_width):
		_rebuild_cell_strokes()

	# 1. Tierra firme sin dueño (también fuera del mapa, para pantallas más altas o anchas)
	for fill in _land_fills:
		fill.draw(self, land_color)

	# 2. Relleno territorial con destello de conquista
	for cell in cells:
		var fill_col = cell.current_color
		if cell.flash_intensity > 0.0:
			fill_col = fill_col.lerp(Color.WHITE, cell.flash_intensity * 0.65)
			fill_col.a = clampf(fill_col.a + cell.flash_intensity * 0.25, 0.05, 0.6)
		for fill in cell.fills:
			fill.draw(self, fill_col)

	# 3. Fronteras reales entre países y línea de costa (referencia cartográfica sutil)
	if _border_stroke != null:
		_border_stroke.draw(self, country_border_color)
	if _coast_stroke != null:
		_coast_stroke.draw(self, coast_color)

	# 4. Fronteras territoriales: sombra y trazo en un solo lote triangulado cada una.
	if _cell_shadow_stroke != null:
		_cell_shadow_stroke.draw(self, Color(0.02, 0.05, 0.08, 0.28))
	if _cell_border_stroke != null:
		_cell_border_stroke.draw(self, border_color)

	# 5. Marco perimetral (sólo en el mapa abstracto sin geografía)
	if land.is_empty():
		draw_rect(map_bounds, Color(1.0, 1.0, 1.0, 0.15), false, 2.5)

static func _closed(pts: PackedVector2Array) -> PackedVector2Array:
	var closed := pts.duplicate()
	closed.append(pts[0])
	return closed

# =========================================================================
# Utilidades Geométricas (Voronoi & Polygons)
# =========================================================================

static func _get_initial_bounding_polygon(bounds: Rect2) -> PackedVector2Array:
	return PackedVector2Array([
		Vector2(bounds.position.x, bounds.position.y),
		Vector2(bounds.end.x, bounds.position.y),
		Vector2(bounds.end.x, bounds.end.y),
		Vector2(bounds.position.x, bounds.end.y)
	])

## Recorte de polígono convexo contra semiplano (Sutherland-Hodgman)
## Conserva los puntos X tales que (X - plane_point) . plane_normal <= 0
static func clip_polygon_halfplane(polygon: PackedVector2Array, plane_point: Vector2, plane_normal: Vector2) -> PackedVector2Array:
	var n = polygon.size()
	if n < 3:
		return PackedVector2Array()

	var clipped = PackedVector2Array()
	for i in range(n):
		var a = polygon[i]
		var b = polygon[(i + 1) % n]

		var dist_a = (a - plane_point).dot(plane_normal)
		var dist_b = (b - plane_point).dot(plane_normal)

		var in_a = dist_a <= 0.0001
		var in_b = dist_b <= 0.0001

		# Arista que cruza el plano: añadir el punto de corte
		if in_a != in_b and absf(dist_a - dist_b) > 0.00001:
			clipped.append(a + (b - a) * clampf(dist_a / (dist_a - dist_b), 0.0, 1.0))
		if in_b:
			clipped.append(b)

	return _clean_polygon(clipped)

static func _clean_polygon(poly: PackedVector2Array) -> PackedVector2Array:
	if poly.size() < 3:
		return PackedVector2Array()
	var res = PackedVector2Array()
	var count = poly.size()
	for i in range(count):
		var pt = poly[i]
		if res.is_empty():
			res.append(pt)
		elif res[res.size() - 1].distance_squared_to(pt) > 0.04:
			res.append(pt)
	if res.size() > 1 and res[0].distance_squared_to(res[res.size() - 1]) <= 0.04:
		res.remove_at(res.size() - 1)
	if res.size() < 3:
		return PackedVector2Array()
	return res
