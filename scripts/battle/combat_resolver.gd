extends RefCounted
class_name CombatResolver

## CombatResolver: resolución determinista de choques entre hileras en marcha y
## estimación de llegada/defensa sobre un objetivo.

const HEAD_ON_RANGE: float = Troop.PACKET_RADIUS * 2.0
const CLASH_FLASH_TIME := 0.3

# Scratch buffers reused across ticks to avoid per-frame allocations inside resolve_all.
# _live_troops is always cleared before returning so no Node references stay retained.
static var _live_troops: Array[Troop] = []
static var _factions := PackedInt32Array()
static var _starts := PackedVector2Array()
static var _segs := PackedVector2Array()
static var _dirs := PackedVector2Array()
static var _path_lens := PackedFloat64Array()
static var _min_x := PackedFloat64Array()
static var _max_x := PackedFloat64Array()
static var _min_y := PackedFloat64Array()
static var _max_y := PackedFloat64Array()

## Resuelve todos los choques entre pares de órdenes hostiles activas.
static func resolve_all(active_troops: Array, clash_flashes: Array[Dictionary]) -> void:
	if active_troops.size() < 2:
		return
	_live_troops.clear()
	_factions.clear()
	_starts.clear()
	_segs.clear()
	_dirs.clear()
	_path_lens.clear()
	_min_x.clear()
	_max_x.clear()
	_min_y.clear()
	_max_y.clear()
	for t in active_troops:
		if not BattleController._is_alive(t) or t.packets.is_empty():
			continue
		if t.faction == GameManager.Faction.NEUTRAL:
			continue
		var troop: Troop = t
		var start := troop.start_pos
		var dir := troop.move_dir
		var path_len := troop.path_length
		var seg := dir * path_len
		var end_x := start.x + seg.x
		var end_y := start.y + seg.y
		_live_troops.append(troop)
		_factions.append(troop.faction)
		_starts.append(start)
		_segs.append(seg)
		_dirs.append(dir)
		_path_lens.append(path_len)
		_min_x.append(minf(start.x, end_x))
		_max_x.append(maxf(start.x, end_x))
		_min_y.append(minf(start.y, end_y))
		_max_y.append(maxf(start.y, end_y))
	var live_count := _live_troops.size()
	for i in live_count:
		var t1: Troop = _live_troops[i]
		if t1.count <= 0:
			continue
		var fac1 := _factions[i]
		var s1 := _starts[i]
		var r := _segs[i]
		var d1 := _dirs[i]
		var len1 := _path_lens[i]
		var min1_x := _min_x[i] - 0.01
		var max1_x := _max_x[i] + 0.01
		var min1_y := _min_y[i] - 0.01
		var max1_y := _max_y[i] + 0.01
		var o1 := t1.origin_base
		var dest1 := t1.target_base
		for j in range(i + 1, live_count):
			if fac1 == _factions[j]:
				continue
			var t2: Troop = _live_troops[j]
			if t2.count <= 0:
				continue
			if o1 == t2.target_base and dest1 == t2.origin_base:
				resolve_head_on(t1, t2, clash_flashes)
			else:
				var d2 := _dirs[j]
				if max1_x < _min_x[j] or _max_x[j] < min1_x or max1_y < _min_y[j] or _max_y[j] < min1_y:
					if d1.dot(d2) >= -0.999:
						continue
				var s := _segs[j]
				var denom := r.cross(s)
				if absf(denom) < 0.0001:
					if d1.dot(d2) < -0.999 and absf((_starts[j] - s1).cross(d1)) < 1.0:
						resolve_head_on(t1, t2, clash_flashes)
				else:
					var qp := _starts[j] - s1
					var k1 := qp.cross(s) / denom
					if k1 < 0.0 or k1 > 1.0:
						continue
					var k2 := qp.cross(r) / denom
					if k2 < 0.0 or k2 > 1.0:
						continue
					var near1 := t1.packets_near(k1 * len1)
					if near1.is_empty():
						continue
					var near2 := t2.packets_near(k2 * _path_lens[j])
					_clash_packet_lists(t1, near1, t2, near2, clash_flashes)
			if t1.count <= 0:
				break
	_live_troops.clear()

## Dos hileras opuestas en la misma recta: solo chocan si se solapan o se cruzaron en este paso.
static func resolve_head_on(t1: Troop, t2: Troop, clash_flashes: Array[Dictionary]) -> void:
	var f1 := t1.front_index()
	var f2 := t2.front_index()
	if f1 < 0 or f2 < 0:
		return
	var d1_front := t1.packet_dist(f1)
	var d2_front := t2.packet_dist(f2)
	var span := (t2.start_pos - t1.start_pos).dot(t1.move_dir)
	if d1_front < 0.0 or d2_front < 0.0 or span - d1_front - d2_front > HEAD_ON_RANGE:
		return
	var sweep := t1.last_advance + t2.last_advance
	var n1 := t1.packets.size()
	var n2 := t2.packets.size()
	for i1 in range(f1, n1):
		if t1.packets[i1] <= 0:
			continue
		var d1 := t1.packet_dist(i1)
		if d1 < 0.0:
			break
		var first_live_i2 := true
		for i2 in range(f2, n2):
			if t2.packets[i2] <= 0:
				continue
			var d2 := t2.packet_dist(i2)
			if d2 < 0.0:
				break
			var gap := span - d1 - d2
			if gap > HEAD_ON_RANGE:
				if first_live_i2:
					return
				break
			first_live_i2 = false
			if gap + sweep >= -HEAD_ON_RANGE:
				clash(t1, i1, t2, i2, clash_flashes)
				if t1.packets[i1] <= 0:
					break

## Dos rutas que se cruzan: intersección de segmentos + choque entre paquetes que pasan cerca.
static func resolve_crossing(t1: Troop, t2: Troop, clash_flashes: Array[Dictionary]) -> void:
	var r := t1.move_dir * t1.path_length
	var s := t2.move_dir * t2.path_length
	var denom := r.cross(s)
	if absf(denom) < 0.0001:
		if t1.move_dir.dot(t2.move_dir) < -0.999 and absf((t2.start_pos - t1.start_pos).cross(t1.move_dir)) < 1.0:
			resolve_head_on(t1, t2, clash_flashes)
		return
	var qp := t2.start_pos - t1.start_pos
	var k1 := qp.cross(s) / denom
	if k1 < 0.0 or k1 > 1.0:
		return
	var k2 := qp.cross(r) / denom
	if k2 < 0.0 or k2 > 1.0:
		return
	var near1 := t1.packets_near(k1 * t1.path_length)
	if near1.is_empty():
		return
	var near2 := t2.packets_near(k2 * t2.path_length)
	_clash_packet_lists(t1, near1, t2, near2, clash_flashes)

static func _clash_packet_lists(t1: Troop, near1: PackedInt32Array, t2: Troop, near2: PackedInt32Array, clash_flashes: Array[Dictionary]) -> void:
	var a := 0
	var b := 0
	while a < near1.size() and b < near2.size():
		clash(t1, near1[a], t2, near2[b], clash_flashes)
		if t1.packets[near1[a]] <= 0:
			a += 1
		if t2.packets[near2[b]] <= 0:
			b += 1

static func clash(t1: Troop, i1: int, t2: Troop, i2: int, clash_flashes: Array[Dictionary]) -> void:
	var dmg := mini(t1.packets[i1], t2.packets[i2])
	clash_flashes.append({"pos": (t1.packet_position(i1) + t2.packet_position(i2)) * 0.5, "timer": CLASH_FLASH_TIME})
	t1.damage_packet(i1, dmg)
	t2.damage_packet(i2, dmg)
	AudioManager.play_troop_absorb(false)

## Segundos hasta que el grueso del ataque llega al objetivo desde la base más lejana seleccionada.
static func estimate_arrival_seconds(battle: BattleController, target: BaseNode) -> float:
	var seconds := 0.0
	var travel_mult := float(battle.level_data.get("travel_multiplier", 1.0))
	var speed := Troop.BASE_SPEED * travel_mult * GameManager.get_troop_speed_multiplier()
	for src in battle.selected_sources:
		if not is_instance_valid(src) or src.faction != GameManager.Faction.PLAYER or not battle.can_dispatch(src, target):
			continue
		seconds = maxf(seconds, Troop.arrival_seconds(src.global_position.distance_to(target.global_position), target.radius, src.troops - 1, speed))
	return seconds

## Defensa estimada al llegar: producción futura + tropas en camino que llegan antes del ataque.
static func estimate_target_defense(battle: BattleController, target: BaseNode) -> float:
	var seconds := estimate_arrival_seconds(battle, target)
	var defense := target.defense_after(seconds)
	var m := target.get_defense_multiplier()
	for t in battle.active_troops:
		if BattleController._is_alive(t) and t.target_base == target and t.remaining_seconds() <= seconds:
			defense += t.count * m if t.faction == target.faction else -t.count
	return maxf(0.0, defense)
