extends RefCounted
class_name BattleOverlayRenderer

## BattleOverlayRenderer: dibujo de la capa táctica sobre el campo de batalla
## (flechas elásticas Bézier, vista previa de objetivo, estelas de corte, choques, ficha de base y rutas marítimas).

const SLICE_WIDTH := 6.5
const CUT_FLASH_TIME := 0.35
const CLASH_FLASH_TIME := 0.3
const ARROW_MAX_BEND := 50.0
const ARROW_BEND_RATIO := 0.2

static var _arrow_indices_cache: Dictionary = {}
var _color_buf := PackedColorArray([Color.WHITE])
var _info_box := UIThemeHelper.box(Color(0.06, 0.09, 0.14, 0.92), 20, 0)

static func get_bezier_control_point(p0: Vector2, p2: Vector2, vel: Vector2, marching_dots_phase: float) -> Vector2:
	var mid := (p0 + p2) * 0.5
	var diff := p2 - p0
	var dist := diff.length()
	if dist < 2.0:
		return mid
	var normal := Vector2(-diff.y, diff.x) / dist
	var vel_offset := clampf(vel.dot(normal) * 0.12, -ARROW_MAX_BEND, ARROW_MAX_BEND)
	var bow_amount := sin(marching_dots_phase * TAU) * 2.5
	var max_bend := minf(ARROW_MAX_BEND, dist * ARROW_BEND_RATIO)
	return mid + normal * clampf(vel_offset + bow_amount, -max_bend, max_bend)

static func evaluate_quadratic_bezier(p0: Vector2, p1: Vector2, p2: Vector2, t: float) -> Vector2:
	var u := 1.0 - t
	return u * u * p0 + 2.0 * u * t * p1 + t * t * p2

static func sample_bezier_points(p0: Vector2, p1: Vector2, p2: Vector2, segments: int = 24) -> PackedVector2Array:
	var pts := PackedVector2Array()
	pts.resize(segments + 1)
	for i in range(segments + 1):
		pts[i] = evaluate_quadratic_bezier(p0, p1, p2, float(i) / float(segments))
	return pts

static func build_arrow_ribbon(curve_pts: PackedVector2Array, start_width: float, end_width: float) -> PackedVector2Array:
	var n := curve_pts.size()
	var polygon := PackedVector2Array()
	polygon.resize(n * 2)
	for i in n:
		var t := float(i) / float(n - 1)
		var pt := curve_pts[i]
		var tangent := ((curve_pts[i + 1] - pt) if i < n - 1 else (pt - curve_pts[i - 1])).normalized()
		var normal := Vector2(-tangent.y, tangent.x)
		var half_width := lerpf(start_width, end_width, t) * 0.5
		polygon[i] = pt + normal * half_width
		polygon[n * 2 - 1 - i] = pt - normal * half_width
	return polygon

static func arrow_strip_indices(n: int) -> PackedInt32Array:
	if _arrow_indices_cache.has(n):
		return _arrow_indices_cache[n]
	var indices := PackedInt32Array()
	if n < 2:
		return indices
	indices.resize((n - 1) * 6)
	var k := 0
	var last := n * 2 - 1
	for i in n - 1:
		var l0 := i
		var l1 := i + 1
		var r0 := last - i
		var r1 := last - i - 1
		indices[k] = l0
		indices[k + 1] = l1
		indices[k + 2] = r0
		indices[k + 3] = l1
		indices[k + 4] = r1
		indices[k + 5] = r0
		k += 6
	_arrow_indices_cache[n] = indices
	return indices

func draw_overlay(battle: BattleController, canvas: Node2D) -> void:
	_draw_marching_routes(battle, canvas)
	_draw_slice_overlay(battle, canvas)
	_draw_base_info(battle, canvas)

	if not battle.is_dragging or battle.selected_sources.is_empty():
		return

	var player_color := GameManager.faction_color(GameManager.Faction.PLAYER)
	var end_global := battle.hovered_target.global_position if battle.hovered_target else battle.drag_current_pos
	var end_pt: Vector2 = canvas.to_local(end_global)

	for src in battle.selected_sources:
		if not is_instance_valid(src) or src.faction != GameManager.Faction.PLAYER:
			continue
		if battle.hovered_target and not battle.can_dispatch(src, battle.hovered_target):
			continue
		draw_arrow(battle, canvas, canvas.to_local(src.global_position), end_pt, player_color)

	if battle.hovered_target:
		_draw_target_preview(battle, canvas, battle.hovered_target)

func draw_arrow(battle: BattleController, canvas: CanvasItem, start_pt: Vector2, end_pt: Vector2, player_color: Color) -> void:
	var dist := start_pt.distance_to(end_pt)
	if dist < 10.0:
		return
	var p1 := get_bezier_control_point(start_pt, end_pt, battle.drag_velocity, battle.marching_dots_phase)
	var curve_pts := sample_bezier_points(start_pt, p1, end_pt, clampi(int(dist / 14.0), 16, 36))

	var glow_poly := build_arrow_ribbon(curve_pts, 20.0, 6.5)
	var core_poly := build_arrow_ribbon(curve_pts, 13.0, 3.5)
	var indices := arrow_strip_indices(curve_pts.size())
	var ci := canvas.get_canvas_item()
	_color_buf[0] = Color(1.0, 1.0, 1.0, 0.28)
	RenderingServer.canvas_item_add_triangle_array(ci, indices, glow_poly, _color_buf)
	_color_buf[0] = Color(player_color, 0.92)
	RenderingServer.canvas_item_add_triangle_array(ci, indices, core_poly, _color_buf)

	var num_dots := clampi(int(dist / 38.0), 6, 14)
	for d in num_dots:
		var t_dot := fmod(battle.marching_dots_phase + float(d) / float(num_dots), 1.0)
		if t_dot < 0.05 or t_dot > 0.93:
			continue
		var dot_pos := evaluate_quadratic_bezier(start_pt, p1, end_pt, t_dot)
		var dot_r := lerpf(4.5, 2.4, t_dot)
		Icons.draw_disc(canvas, dot_pos, dot_r + 1.5, Color(1.0, 1.0, 1.0, 0.35))
		Icons.draw_disc(canvas, dot_pos, dot_r, Color.WHITE)

	if dist > 20.0:
		var arrow_dir := (end_pt - evaluate_quadratic_bezier(start_pt, p1, end_pt, 0.92)).normalized()
		if arrow_dir.length_squared() < 0.01:
			arrow_dir = (end_pt - start_pt).normalized()
		var arrow_normal := Vector2(-arrow_dir.y, arrow_dir.x)
		var size := 22.0
		var p_wing1 := end_pt - arrow_dir * size + arrow_normal * (size * 0.52)
		var p_notch := end_pt - arrow_dir * (size * 0.72)
		var p_wing2 := end_pt - arrow_dir * size - arrow_normal * (size * 0.52)
		canvas.draw_polyline(PackedVector2Array([end_pt, p_wing1, p_notch, p_wing2, end_pt]), Color.WHITE, 2.0, true)
		canvas.draw_colored_polygon(PackedVector2Array([end_pt, p_wing1, p_notch, p_wing2]), Color(player_color, 0.98))
		canvas.draw_colored_polygon(PackedVector2Array([end_pt, p_wing1, p_notch]), Color(1.0, 1.0, 1.0, 0.3))

func _draw_slice_overlay(battle: BattleController, canvas: Node2D) -> void:
	for seg in battle.slice_trail_segments:
		var alpha := clampf(seg["alpha"], 0.0, 1.0)
		var p1: Vector2 = canvas.to_local(seg["p1"])
		var p2: Vector2 = canvas.to_local(seg["p2"])
		canvas.draw_line(p1, p2, Color(0.2, 0.85, 1.0, alpha * 0.4), SLICE_WIDTH * 1.8, true)
		canvas.draw_line(p1, p2, Color(1.0, 1.0, 1.0, alpha * 0.95), SLICE_WIDTH, true)

	for flash in battle.slice_cut_flash_effects:
		var f_pos: Vector2 = canvas.to_local(flash["pos"])
		var ratio: float = flash["timer"] / CUT_FLASH_TIME
		var f_r := 22.0 * (1.0 - ratio) + 6.0
		canvas.draw_circle(f_pos, f_r, Color(1.0, 1.0, 1.0, ratio * 0.6))
		canvas.draw_circle(f_pos, f_r * 0.5, Color(0.2, 0.85, 1.0, ratio * 0.9))
		canvas.draw_line(f_pos - Vector2(f_r * 1.3, 0), f_pos + Vector2(f_r * 1.3, 0), Color.WHITE, 2.0, true)
		canvas.draw_line(f_pos - Vector2(0, f_r * 1.3), f_pos + Vector2(0, f_r * 1.3), Color.WHITE, 2.0, true)

	for clash in battle.clash_flashes:
		var c_pos: Vector2 = canvas.to_local(clash["pos"])
		var k: float = 1.0 - clash["timer"] / CLASH_FLASH_TIME
		canvas.draw_arc(c_pos, 10.0 + k * 26.0, 0, TAU, 24, Color(1.0, 0.9, 0.6, 1.0 - k), 3.0, true)
		for s in 6:
			var dir := Vector2.from_angle(s * TAU / 6.0 + 0.4)
			canvas.draw_line(c_pos + dir * (6.0 + k * 18.0), c_pos + dir * (14.0 + k * 26.0), Color(1, 1, 1, 1.0 - k), 3.0, true)

func _draw_target_preview(battle: BattleController, canvas: Node2D, target: BaseNode) -> void:
	var map_colors: Dictionary = UIThemeHelper.PALETTES.light if battle._map_is_light else UIThemeHelper.PALETTES.dark
	var h_pos: Vector2 = canvas.to_local(target.global_position)
	var ring_r: float = target.radius + 16.0
	if not GameManager.settings["reduced_motion"]:
		ring_r *= 1.0 + sin(battle.marching_dots_phase * TAU * 2.0) * 0.04
	var attack := battle.get_pending_attack_count(target)
	var ring_color: Color
	var text: String
	var has_route := false
	for source in battle.selected_sources:
		if battle.can_dispatch(source, target):
			has_route = true
			break
	if not has_route:
		ring_color = map_colors.neutral
		text = LocaleStrings.text("no_route")
	elif target.faction == GameManager.Faction.PLAYER:
		ring_color = Color(0.55, 0.85, 1.0)
		text = "+%d" % attack
	else:
		var defense := battle.estimate_target_defense(target)
		var margin := attack - ceili(defense)
		if attack <= defense:
			ring_color = map_colors.danger
			text = LocaleStrings.text("troops_missing") % maxi(1, -margin)
		elif margin < maxi(3, ceili(defense * 0.15)):
			ring_color = map_colors.gold
			text = LocaleStrings.text("attack_tight") % maxi(1, margin)
		else:
			ring_color = map_colors.success
			text = LocaleStrings.text("attack_estimated") % margin
	canvas.draw_circle(h_pos, ring_r, Color(ring_color, 0.10))
	canvas.draw_arc(h_pos, ring_r, 0, TAU, 48, Color(ring_color, 0.95), 4.0, true)
	draw_map_text(canvas, h_pos + Vector2(0, -ring_r - 16.0), text, 34, ring_color)

static func draw_map_text(canvas: CanvasItem, center: Vector2, text: String, size: int, color: Color) -> void:
	var font := UIThemeHelper.bold_font()
	size = UIThemeHelper.scaled_font_size(size)
	var width := 400.0 * UIThemeHelper.font_scale()
	var pos := center - Vector2(width * 0.5, 0.0)
	canvas.draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, width, size, 8, Color(0, 0, 0, 0.75))
	canvas.draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, width, size, color)

func _draw_base_info(battle: BattleController, canvas: Node2D) -> void:
	if battle._info_timer <= 0.0 or not is_instance_valid(battle._info_base):
		return
	var b := battle._info_base
	var alpha := clampf(battle._info_timer / 0.3, 0.0, 1.0)
	var lines: PackedStringArray = [b.base_name, LocaleStrings.text("info_troops") % [b.troops, b.max_capacity]]
	if b.faction != GameManager.Faction.NEUTRAL:
		lines[1] += "  ·  " + (LocaleStrings.text("info_full") if b.is_full() else LocaleStrings.text("info_rate") % b.get_production_rate())
	var perk := b.perk_text()
	if perk != "":
		lines.append(perk)
	var font := UIThemeHelper.bold_font()
	var font_size := UIThemeHelper.scaled_font_size(28)
	var line_height := UIThemeHelper.scaled_font_size(38)
	var width := 0.0
	for line in lines:
		width = maxf(width, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x)
	var size := Vector2(width + 48.0, 20.0 + lines.size() * line_height)
	var top := b.global_position + Vector2(-size.x * 0.5, -b.radius - 40.0 - size.y)
	if top.y < 260.0:
		top.y = b.global_position.y + b.radius + 40.0
	top.x = clampf(top.x, battle.map_rect.position.x + 16.0, battle.map_rect.end.x - 16.0 - size.x)
	var rect := Rect2(canvas.to_local(top), size)
	_info_box.bg_color.a = 0.92 * alpha
	canvas.draw_style_box(_info_box, rect)
	for i in lines.size():
		var color := BaseNode.MARKER_GOLD if i == 2 else Color(1, 1, 1, 1.0 if i == 0 else 0.8)
		canvas.draw_string(font, rect.position + Vector2(24.0, 44.0 + i * line_height), lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(color, alpha))

func _draw_marching_routes(battle: BattleController, canvas: Node2D) -> void:
	if not battle.is_slicing:
		return
	var color := Color(GameManager.faction_color(GameManager.Faction.PLAYER), 0.35)
	for t in battle.active_troops:
		if BattleController._is_alive(t) and t.faction == GameManager.Faction.PLAYER and not t.is_retreating:
			canvas.draw_dashed_line(canvas.to_local(t.global_position), canvas.to_local(t.start_pos + t.move_dir * t.path_length), color, 3.0, 10.0, true)

static func draw_sea_lanes(battle: BattleController) -> void:
	var lane_color := Color("0a6685") if battle._map_is_light else Color("62cbf2")
	for route in battle.level_data.get("sea_lanes", []):
		battle.draw_dashed_line(battle.bases[route.x].position, battle.bases[route.y].position, Color(lane_color, 0.9), 3.0, 12.0, true)
