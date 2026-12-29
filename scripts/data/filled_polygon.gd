extends RefCounted
class_name FilledPolygon

## FilledPolygon: polígono triangulado una sola vez para dibujarlo en cada redibujado sin coste.
## draw_colored_polygon triangula en cada llamada y falla con costas complejas o con vértices
## que se tocan; aquí se triangula al cargar y, si falla, se limpia el polígono antes.

const CLEAN_OFFSET := 0.5
## Ear-clipping in Geometry2D.triangulate_polygon is O(n²); bisecting very large
## landmasses (e.g. Eurasia) before triangulating cuts build time in half with the same draw call.
const LARGE_POLY_THRESHOLD := 500

var points: PackedVector2Array
var indices: PackedInt32Array
var _color_buf := PackedColorArray([Color.WHITE])

func _init(p_points: PackedVector2Array, p_indices: PackedInt32Array) -> void:
	points = p_points
	indices = p_indices

## Godot triangula mejor cerca del origen. A escala de mapa, trasladar evita que
## un borde casi colineal se considere degenerado por precisión de coma flotante.
static func _localized(poly: PackedVector2Array) -> PackedVector2Array:
	var origin := poly[0]
	var local := PackedVector2Array()
	local.resize(poly.size())
	for i in poly.size():
		local[i] = poly[i] - origin
	return local

static func _build_split(poly: PackedVector2Array) -> Array[FilledPolygon]:
	var out: Array[FilledPolygon] = []
	var b := GeoDatabase.bounds_of(poly)
	var pad := 1.0
	var boxes: Array[PackedVector2Array]
	if b.size.x >= b.size.y:
		var mx := b.position.x + b.size.x * 0.5
		boxes = [
			PackedVector2Array([Vector2(b.position.x - pad, b.position.y - pad), Vector2(mx, b.position.y - pad), Vector2(mx, b.end.y + pad), Vector2(b.position.x - pad, b.end.y + pad)]),
			PackedVector2Array([Vector2(mx, b.position.y - pad), Vector2(b.end.x + pad, b.position.y - pad), Vector2(b.end.x + pad, b.end.y + pad), Vector2(mx, b.end.y + pad)]),
		]
	else:
		var my := b.position.y + b.size.y * 0.5
		boxes = [
			PackedVector2Array([Vector2(b.position.x - pad, b.position.y - pad), Vector2(b.end.x + pad, b.position.y - pad), Vector2(b.end.x + pad, my), Vector2(b.position.x - pad, my)]),
			PackedVector2Array([Vector2(b.position.x - pad, my), Vector2(b.end.x + pad, my), Vector2(b.end.x + pad, b.end.y + pad), Vector2(b.position.x - pad, b.end.y + pad)]),
		]
	for box in boxes:
		for piece in Geometry2D.intersect_polygons(box, poly):
			if piece.size() < 3:
				continue
			var pidx := Geometry2D.triangulate_polygon(piece)
			if pidx.is_empty():
				return []
			out.append(FilledPolygon.new(piece, pidx))
	return out

## Una o varias piezas listas para dibujar (vacío si el polígono es degenerado)
static func build(poly: PackedVector2Array) -> Array[FilledPolygon]:
	var out: Array[FilledPolygon] = []
	if poly.size() < 3:
		return out
	if poly.size() == 3:
		var cross := (poly[1] - poly[0]).cross(poly[2] - poly[0])
		if absf(cross) > 0.0:
			var tri := PackedInt32Array([0, 1, 2] if cross > 0.0 else [0, 2, 1])
			out.append(FilledPolygon.new(poly, tri))
			return out
	if poly.size() >= LARGE_POLY_THRESHOLD:
		var split := _build_split(poly)
		if not split.is_empty():
			return split
	# Los polígonos mayores conservan el camino original para no cambiar su topología.
	var idx := Geometry2D.triangulate_polygon(poly)
	if not idx.is_empty():
		out.append(FilledPolygon.new(poly, idx))
		return out
	# Autointersecciones o vértices duplicados: Clipper los resuelve al desplazar el contorno
	for piece in Geometry2D.offset_polygon(poly, CLEAN_OFFSET):
		if piece.size() < 3:
			continue
		idx = Geometry2D.triangulate_polygon(_localized(piece))
		if not idx.is_empty():
			out.append(FilledPolygon.new(piece, idx))
	return out

static func build_all(polys: Array) -> Array[FilledPolygon]:
	var out: Array[FilledPolygon] = []
	for poly in polys:
		out.append_array(build(poly))
	if out.size() > 1:
		var total_pts := 0
		var total_idx := 0
		for fill in out:
			total_pts += fill.points.size()
			total_idx += fill.indices.size()
		var points := PackedVector2Array()
		var indices := PackedInt32Array()
		points.resize(total_pts)
		indices.resize(total_idx)
		var pt_offset := 0
		var idx_offset := 0
		for fill in out:
			var fpts := fill.points
			var fidx := fill.indices
			for i in fpts.size():
				points[pt_offset + i] = fpts[i]
			for i in fidx.size():
				indices[idx_offset + i] = fidx[i] + pt_offset
			pt_offset += fpts.size()
			idx_offset += fidx.size()
		out.assign([FilledPolygon.new(points, indices)])
	return out

## Builds a single triangulated stroke mesh for an array of polylines (miter-clamped joins).
static func build_stroke_batch(lines: Array, width: float) -> FilledPolygon:
	var pair := _build_stroke_batches(lines, width, 0.0, false)
	return pair[0] if not pair.is_empty() else null

## Builds two triangulated stroke meshes sharing identical polyline topology, normals, and indices.
static func build_stroke_batch_pair(lines: Array, width_a: float, width_b: float) -> Array[FilledPolygon]:
	return _build_stroke_batches(lines, width_a, width_b, true)

static func _build_stroke_batches(lines: Array, width_a: float, width_b: float, dual: bool) -> Array[FilledPolygon]:
	var half_a := width_a * 0.5
	var half_b := width_b * 0.5
	if half_a <= 0.0 and (not dual or half_b <= 0.0):
		return []
	var total_pts := 0
	var total_idx := 0
	for line in lines:
		if line is PackedVector2Array and line.size() >= 2:
			var n: int = line.size()
			total_pts += n * 2
			total_idx += (n - 1) * 6
	if total_idx == 0:
		return []
	var pts_a := PackedVector2Array()
	var pts_b := PackedVector2Array()
	var idx := PackedInt32Array()
	if half_a > 0.0:
		pts_a.resize(total_pts)
	if dual and half_b > 0.0:
		pts_b.resize(total_pts)
	idx.resize(total_idx)
	var emit_a := half_a > 0.0
	var emit_b := dual and half_b > 0.0
	var p_off := 0
	var i_off := 0
	for line in lines:
		if not (line is PackedVector2Array) or line.size() < 2:
			continue
		var line_pts: PackedVector2Array = line
		var n: int = line_pts.size()
		var closed: bool = n >= 3 and line_pts[0].distance_squared_to(line_pts[n - 1]) <= 0.01
		var n_prev := Vector2.ZERO
		if closed:
			var d0 := line_pts[0] - line_pts[n - 2]
			var l0 := d0.length()
			if l0 > 1e-4:
				n_prev = Vector2(-d0.y, d0.x) / l0
		for i in n:
			var cur: Vector2 = line_pts[i]
			var n_next := Vector2.ZERO
			if i < n - 1 or closed:
				var next_pt: Vector2 = line_pts[i + 1] if i < n - 1 else line_pts[1]
				var d := next_pt - cur
				var l := d.length()
				if l > 1e-4:
					n_next = Vector2(-d.y, d.x) / l
			var unit_offset := Vector2.ZERO
			if n_prev != Vector2.ZERO and n_next != Vector2.ZERO:
				var bisector := n_prev + n_next
				var bl := bisector.length()
				if bl > 1e-3:
					bisector /= bl
					var denom := maxf(0.5, bisector.dot(n_prev))
					unit_offset = bisector * minf(2.0, 1.0 / denom)
				else:
					unit_offset = n_prev
			elif n_next != Vector2.ZERO:
				unit_offset = n_next
			else:
				unit_offset = n_prev
			var p_idx := p_off + i * 2
			if emit_a:
				var off_a := unit_offset * half_a
				pts_a[p_idx] = cur + off_a
				pts_a[p_idx + 1] = cur - off_a
			if emit_b:
				var off_b := unit_offset * half_b
				pts_b[p_idx] = cur + off_b
				pts_b[p_idx + 1] = cur - off_b
			n_prev = n_next
		for i in n - 1:
			var a := p_off + i * 2
			var b := a + 1
			var c := a + 2
			var d := a + 3
			idx[i_off] = a
			idx[i_off + 1] = c
			idx[i_off + 2] = b
			idx[i_off + 3] = c
			idx[i_off + 4] = d
			idx[i_off + 5] = b
			i_off += 6
		p_off += n * 2
	var out: Array[FilledPolygon] = [FilledPolygon.new(pts_a, idx) if emit_a else null]
	if dual:
		out.append(FilledPolygon.new(pts_b, idx) if emit_b else null)
	return out

func draw(canvas: CanvasItem, color: Color) -> void:
	_color_buf[0] = color
	RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(), indices, points, _color_buf)
