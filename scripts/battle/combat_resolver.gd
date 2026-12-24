extends RefCounted
class_name CombatResolver

## CombatResolver: resolución determinista de choques entre hileras en marcha y
## estimación de llegada/defensa sobre un objetivo.

const HEAD_ON_RANGE: float = Troop.PACKET_RADIUS * 2.0
const CLASH_FLASH_TIME := 0.3

## Resuelve todos los choques entre pares de órdenes hostiles activas.
static func resolve_all(active_troops: Array, clash_flashes: Array[Dictionary]) -> void:
	var n := active_troops.size()
	for i in n:
		var t1 = active_troops[i]
		if not BattleController._is_alive(t1) or t1.packets.is_empty():
			continue
		for j in range(i + 1, n):
			var t2 = active_troops[j]
			if not BattleController._is_alive(t2) or t2.packets.is_empty():
				continue
			if t1.faction == t2.faction or t1.faction == GameManager.Faction.NEUTRAL or t2.faction == GameManager.Faction.NEUTRAL:
				continue
			if t1.origin_base == t2.target_base and t1.target_base == t2.origin_base:
				resolve_head_on(t1, t2, clash_flashes)
			else:
				resolve_crossing(t1, t2, clash_flashes)
			if not BattleController._is_alive(t1):
				break

## Dos hileras opuestas en la misma recta: solo chocan si se solapan o se cruzaron en este paso.
static func resolve_head_on(t1: Troop, t2: Troop, clash_flashes: Array[Dictionary]) -> void:
	var f1 := t1.front_index()
	var f2 := t2.front_index()
	if f1 < 0 or f2 < 0:
		return
	var span := (t2.start_pos - t1.start_pos).dot(t1.move_dir)
	var sweep := t1.last_advance + t2.last_advance
	for i1 in range(f1, t1.packets.size()):
		if t1.packets[i1] <= 0:
			continue
		var d1 := t1.packet_dist(i1)
		if d1 < 0.0:
			break
		for i2 in range(f2, t2.packets.size()):
			if t2.packets[i2] <= 0:
				continue
			var d2 := t2.packet_dist(i2)
			if d2 < 0.0:
				break
			var gap := span - d1 - d2
			if gap <= HEAD_ON_RANGE and gap + sweep >= -HEAD_ON_RANGE:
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
	var k2 := qp.cross(r) / denom
	if k1 < 0.0 or k1 > 1.0 or k2 < 0.0 or k2 > 1.0:
		return
	var near1 := t1.packets_near(k1 * t1.path_length)
	var near2 := t2.packets_near(k2 * t2.path_length)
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
