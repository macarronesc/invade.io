extends RefCounted
class_name FilledPolygon

## FilledPolygon: polígono triangulado una sola vez para dibujarlo en cada redibujado sin coste.
## draw_colored_polygon triangula en cada llamada y falla con costas complejas o con vértices
## que se tocan; aquí se triangula al cargar y, si falla, se limpia el polígono antes.

const CLEAN_OFFSET := 0.5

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

## Una o varias piezas listas para dibujar (vacío si el polígono es degenerado)
static func build(poly: PackedVector2Array) -> Array[FilledPolygon]:
	var out: Array[FilledPolygon] = []
	if poly.size() < 3:
		return out
	# Los triángulos de borde pierden precisión con coordenadas de mapa. Los
	# polígonos mayores conservan el camino original para no cambiar su topología.
	var idx := Geometry2D.triangulate_polygon(_localized(poly) if poly.size() == 3 else poly)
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

## Flattens an array of polylines into pairs of endpoints for a single draw_multiline() call.
static func polylines_to_segments(lines: Array) -> PackedVector2Array:
	var seg_count := 0
	for line in lines:
		if line is PackedVector2Array and line.size() >= 2:
			seg_count += line.size() - 1
	var out := PackedVector2Array()
	if seg_count == 0:
		return out
	out.resize(seg_count * 2)
	var k := 0
	for line in lines:
		if not (line is PackedVector2Array) or line.size() < 2:
			continue
		for i in line.size() - 1:
			out[k] = line[i]
			out[k + 1] = line[i + 1]
			k += 2
	return out

## Builds a single triangulated stroke mesh for an array of polylines (miter-clamped joins).
static func build_stroke_batch(lines: Array, width: float) -> FilledPolygon:
	var half_w := width * 0.5
	if half_w <= 0.0:
		return null
	var total_pts := 0
	var total_idx := 0
	for line in lines:
		if line is PackedVector2Array and line.size() >= 2:
			var n: int = line.size()
			total_pts += n * 2
			total_idx += (n - 1) * 6
	if total_idx == 0:
		return null
	var pts := PackedVector2Array()
	var idx := PackedInt32Array()
	pts.resize(total_pts)
	idx.resize(total_idx)
	var p_off := 0
	var i_off := 0
	var miter_limit := half_w * 2.0
	for line in lines:
		if not (line is PackedVector2Array) or line.size() < 2:
			continue
		var line_pts: PackedVector2Array = line
		var n: int = line_pts.size()
		var closed: bool = n >= 3 and line_pts[0].distance_squared_to(line_pts[n - 1]) <= 0.01
		for i in n:
			var cur: Vector2 = line_pts[i]
			var has_prev: bool = i > 0 or closed
			var has_next: bool = i < n - 1 or closed
			var n_prev := Vector2.ZERO
			var n_next := Vector2.ZERO
			if has_prev:
				var prev_pt: Vector2 = line_pts[i - 1] if i > 0 else line_pts[n - 2]
				var d := cur - prev_pt
				var l := d.length()
				if l > 1e-4:
					n_prev = Vector2(-d.y, d.x) / l
			if has_next:
				var next_pt: Vector2 = line_pts[i + 1] if i < n - 1 else line_pts[1]
				var d := next_pt - cur
				var l := d.length()
				if l > 1e-4:
					n_next = Vector2(-d.y, d.x) / l
			var offset_vec := Vector2.ZERO
			if n_prev != Vector2.ZERO and n_next != Vector2.ZERO:
				var bisector := n_prev + n_next
				var bl := bisector.length()
				if bl > 1e-3:
					bisector /= bl
					var denom := maxf(0.5, bisector.dot(n_prev))
					offset_vec = bisector * minf(miter_limit, half_w / denom)
				else:
					offset_vec = n_prev * half_w
			elif n_next != Vector2.ZERO:
				offset_vec = n_next * half_w
			else:
				offset_vec = n_prev * half_w
			pts[p_off + i * 2] = cur + offset_vec
			pts[p_off + i * 2 + 1] = cur - offset_vec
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
	return FilledPolygon.new(pts, idx)

func draw(canvas: CanvasItem, color: Color) -> void:
	_color_buf[0] = color
	RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(), indices, points, _color_buf)
