extends Node
class_name AIController

## AIController: Manejo de decisiones estratégicas autónomas para facciones enemigas con arquetipos

enum AIArchetype {
	AGGRESSIVE = 0,
	EXPANSIVE = 1,
	OPPORTUNIST = 2
}

## Personalidad de cada facción: Rojo agresivo, Ámbar expansivo, Verde oportunista
const FACTION_ARCHETYPES = {
	GameManager.Faction.ENEMY_1: AIArchetype.AGGRESSIVE,
	GameManager.Faction.ENEMY_2: AIArchetype.EXPANSIVE,
	GameManager.Faction.ENEMY_3: AIArchetype.OPPORTUNIST,
}
## Máximo de bases que participan en un ataque conjunto
const MAX_JOINT_SOURCES := 3
const JOINT_ATTACK_RANGE := 900.0

var battle_controller: BattleController
var faction: int = GameManager.Faction.ENEMY_1
var archetype: AIArchetype = AIArchetype.AGGRESSIVE
var _personality: AIPersonality = AIPersonality.for_archetype(AIArchetype.AGGRESSIVE)
var think_timer: float = 0.0
var think_interval: float = 4.0
## Escala del intervalo de decisión según la dificultad del nivel (<1 = piensa más rápido)
var think_scale: float = 1.0
var _balance: Dictionary = {}
## Tropas en marcha por base objetivo: {BaseNode: {faction: unidades}}
var _incoming: Dictionary = {}
var _grace_period: float = 0.0
var _rng := RandomNumberGenerator.new()

func setup(p_battle_controller: BattleController, p_faction: int) -> void:
	battle_controller = p_battle_controller
	faction = p_faction
	_rng.seed = hash(p_battle_controller.level_id) ^ p_faction
	_balance = LevelDatabase.get_balance(battle_controller.level_id)
	think_scale = float(_balance["cadence"]) / 4.0
	_grace_period = _balance["grace"]
	set_archetype(FACTION_ARCHETYPES.get(faction, AIArchetype.AGGRESSIVE))
	# Desfasar facciones sin acortar la primera espera ni ningún ciclo posterior.
	think_timer += _rng.randf_range(0.0, 0.6)

func set_archetype(p_archetype: AIArchetype) -> void:
	archetype = p_archetype
	_personality = AIPersonality.for_archetype(archetype)
	_configure_timers_for_archetype()

func _configure_timers_for_archetype() -> void:
	think_interval = _rng.randf_range(_personality.think_min, _personality.think_max) * think_scale
	think_timer = think_interval

func _process(delta: float) -> void:
	if battle_controller.is_game_over:
		return
	think_timer -= delta
	if think_timer <= 0.0:
		_configure_timers_for_archetype()
		_evaluate_and_execute()

func _rebuild_incoming() -> void:
	_incoming.clear()
	for t in battle_controller.active_troops:
		if BattleController._is_alive(t) and is_instance_valid(t.target_base):
			_add_incoming(t.target_base, t.faction, t.count)

func _add_incoming(dst: BaseNode, f: int, amount: int) -> void:
	var per_faction: Dictionary = _incoming.get_or_add(dst, {})
	per_faction[f] = per_faction.get(f, 0) + amount

## Atacantes que harían falta al llegar: defensa actual + producción durante el viaje,
## descontando los ataques ya en camino, sumando refuerzos y considerando terceros bandos.
func get_projected_defense(src: BaseNode, dst: BaseNode) -> float:
	var def := float(dst.get_effective_defense())
	var m := dst.get_defense_multiplier()
	if dst.faction != GameManager.Faction.NEUTRAL and dst.faction != faction:
		var speed := Troop.BASE_SPEED * float(battle_controller.level_data.get("travel_multiplier", 1.0))
		var travel_time := Troop.arrival_seconds(src.global_position.distance_to(dst.global_position), dst.radius, src.troops - 1, speed)
		def = ceilf(dst.defense_after(travel_time))
	var per_faction: Dictionary = _incoming.get(dst, {})
	var own_in := float(per_faction.get(faction, 0))
	var defender_in := float(per_faction.get(dst.faction, 0)) if dst.faction != faction else 0.0
	var max_other_rival := 0.0
	var other_rival_sum := 0.0
	for f in per_faction:
		if f != faction and f != dst.faction:
			var amt := float(per_faction[f])
			other_rival_sum += amt
			max_other_rival = maxf(max_other_rival, amt)
	var base_def := def + defender_in * m
	if other_rival_sum > base_def and max_other_rival > 0.0:
		# Un tercer bando conquistará la base antes: estimar su guarnición restante.
		var rival_remaining := maxf(1.0, max_other_rival - base_def) * m
		return rival_remaining - own_in
	return base_def - other_rival_sum - own_in

func _allied_threat(dst: BaseNode) -> float:
	var per_faction: Dictionary = _incoming.get(dst, {})
	if per_faction.is_empty():
		return 0.0
	var hostile := 0.0
	var allied := 0.0
	for f in per_faction:
		if f == faction:
			allied += float(per_faction[f])
		elif f != GameManager.Faction.NEUTRAL:
			hostile += float(per_faction[f])
	if hostile <= 0.0:
		return 0.0
	var current_power := dst.get_defense_power() + allied * dst.get_defense_multiplier()
	return maxf(0.0, hostile - current_power)

func _has_hostile_lane(base: BaseNode) -> bool:
	for other in battle_controller.bases:
		if other != base and other.faction != faction and battle_controller.can_dispatch(base, other):
			return true
	return false

func evaluate_target_utility(src: BaseNode, dst: BaseNode) -> float:
	if not is_instance_valid(src) or not is_instance_valid(dst) or src == dst:
		return -9999.0
	if not battle_controller.can_dispatch(src, dst):
		return -9999.0

	var dist := src.global_position.distance_to(dst.global_position)
	var potential_send := src.troops - 1
	var projected := get_projected_defense(src, dst)
	# Objetivo ya cubierto por nuestras tropas en marcha: no malgastar otro envío
	if dst.faction != faction and projected < -2.0 and _incoming.get(dst, {}).get(faction, 0) > 0:
		return -500.0
	var effective_def := ceili(maxf(projected, 0.0))
	var is_near_cap := src.troops >= (src.max_capacity - 5)
	if dst.faction != faction:
		# Periodo de gracia al inicio de los niveles fáciles antes de atacar al jugador
		if dst.faction == GameManager.Faction.PLAYER and battle_controller.battle_time < _grace_period:
			return -9999.0
		# Sin goteos inútiles: sólo atacar si se puede ganar, salvo que la base esté a punto de llenarse
		if potential_send <= effective_def and not is_near_cap:
			return -100.0

	# Refuerzo defensivo ante asedio enemigo real o reenvío desde retaguardia en rutas marítimas
	if dst.faction == faction:
		if _personality.holds_fortress and src.base_type == BaseNode.BaseType.FORTRESS and src.troops < (src.max_capacity - 5):
			return -80.0
		var threat := _allied_threat(dst)
		if threat > 0.0 and dst.troops < dst.max_capacity and potential_send * dst.get_defense_multiplier() >= threat * 0.5:
			return 175.0 + minf(threat, 30.0) * 3.0 - dist * 0.05
		if battle_controller.level_data.has("sea_lanes") and dst.troops < dst.max_capacity - 4 \
				and (src.troops >= 14 or is_near_cap) and not _has_hostile_lane(src) and _has_hostile_lane(dst):
			return 75.0 + float(src.troops) * 1.5 - dist * 0.04

	var utility: float = 0.0
	match archetype:
		AIArchetype.AGGRESSIVE:
			if dst.faction != faction and dst.faction != GameManager.Faction.NEUTRAL:
				utility = 220.0
				if dst.faction == GameManager.Faction.PLAYER:
					utility += 80.0
				if potential_send > effective_def:
					utility += (potential_send - effective_def) * 6.0
					if dst.troops <= 8:
						utility += 50.0 + (8 - dst.troops) * 4.0
				else:
					var deficit := effective_def - potential_send
					utility -= deficit * 8.5
					if is_near_cap:
						utility += 40.0
				if dst.base_type == BaseNode.BaseType.FACTORY:
					utility += 40.0
				elif dst.base_type == BaseNode.BaseType.FORTRESS and potential_send < effective_def:
					utility -= 60.0
				utility -= dist * 0.10
			elif dst.faction == GameManager.Faction.NEUTRAL:
				utility = 100.0
				if potential_send >= effective_def:
					utility += (potential_send - effective_def) * 3.0
				else:
					utility -= (effective_def - potential_send) * 5.0
				utility -= dist * 0.07
			else:
				if dst.troops >= dst.max_capacity:
					utility = -50.0
				elif dst.troops < 8 and (src.troops > 16 or is_near_cap):
					utility = 60.0 + (8 - dst.troops) * 2.0 - dist * 0.05
				else:
					utility = -50.0

		AIArchetype.EXPANSIVE:
			if dst.faction == GameManager.Faction.NEUTRAL:
				utility = 260.0
				if dst.base_type == BaseNode.BaseType.FACTORY:
					utility += 120.0
				if potential_send >= effective_def:
					utility += (potential_send - effective_def) * 5.0
				else:
					utility -= (effective_def - potential_send) * 4.0
					if is_near_cap:
						utility += 50.0
				utility -= dist * 0.06
			elif dst.faction != faction:
				utility = 150.0
				if dst.base_type == BaseNode.BaseType.FACTORY:
					utility += 110.0
				if potential_send > effective_def:
					utility += (potential_send - effective_def) * 5.0
				else:
					utility -= (effective_def - potential_send) * 7.5
				utility -= dist * 0.07
			else:
				if dst.troops >= dst.max_capacity:
					utility = -40.0
				elif dst.base_type == BaseNode.BaseType.FACTORY and dst.troops < 15:
					utility = 140.0 + (15 - dst.troops) * 4.0 - dist * 0.05
				elif dst.troops < 10 and (src.troops > 16 or is_near_cap):
					utility = 85.0 + (10 - dst.troops) * 3.0 - dist * 0.05
				else:
					utility = -30.0

		AIArchetype.OPPORTUNIST:
			if dst.faction == faction:
				if dst.base_type == BaseNode.BaseType.FORTRESS:
					if dst.troops >= dst.max_capacity:
						utility = -30.0
					elif dst.troops < (dst.max_capacity - 10):
						utility = 240.0 + (dst.max_capacity - dst.troops) * 2.0 - dist * 0.04
					else:
						utility = 20.0
				elif dst.troops < 8 and (src.troops > 15 or is_near_cap):
					utility = 90.0 + (8 - dst.troops) * 3.0 - dist * 0.05
				else:
					utility = -40.0
			elif dst.faction != faction and dst.faction != GameManager.Faction.NEUTRAL:
				utility = 130.0
				if dst.troops <= 4:
					utility += 180.0 + (5 - dst.troops) * 25.0
				if potential_send > effective_def:
					utility += (potential_send - effective_def) * 6.0
				else:
					utility -= (effective_def - potential_send) * 6.0
				if dst.base_type == BaseNode.BaseType.FORTRESS:
					if potential_send > effective_def:
						utility += 90.0
					else:
						utility -= 80.0
				utility -= dist * 0.06
			else:
				if dst.troops <= 5:
					utility = 190.0 + (potential_send - effective_def) * 4.0 - dist * 0.06
					if dst.base_type == BaseNode.BaseType.FORTRESS:
						utility += 80.0
				elif potential_send >= (effective_def + 3):
					utility = 140.0 + (potential_send - effective_def) * 3.0 - dist * 0.06
				else:
					utility = 20.0 - (effective_def - potential_send) * 5.0 - dist * 0.06

	return utility

func _evaluate_and_execute() -> void:
	var all_bases: Array[BaseNode] = battle_controller.bases
	var my_bases: Array[BaseNode] = []
	var other_bases: Array[BaseNode] = []
	for b in all_bases:
		if b.faction == faction:
			my_bases.append(b)
		else:
			other_bases.append(b)
	if my_bases.is_empty():
		return
	_rebuild_incoming()

	# 1. Ataque conjunto: sólo cuando ninguna base individual basta por sí sola
	if int(_balance.get("joint_sources", MAX_JOINT_SOURCES)) >= 2 and my_bases.size() >= 2:
		var best_sources: Array[BaseNode] = []
		var target_candidate: BaseNode = null
		var highest_target_score: float = 30.0
		for dst in other_bases:
			if dst.faction == GameManager.Faction.PLAYER and battle_controller.battle_time < _grace_period:
				continue
			var sources := _joint_sources(my_bases, dst)
			if sources.size() < 2:
				continue
			# Proyectar defensa usando la base más lejana del grupo para cubrir todo el tiempo de llegada.
			var effective_def := get_projected_defense(sources[sources.size() - 1], dst)
			if effective_def < -2.0 and _incoming.get(dst, {}).get(faction, 0) > 0:
				continue
			# Si la base más cercana ya conquista con holgura, dejarlo a la evaluación individual.
			if (sources[0].troops - 1) > get_projected_defense(sources[0], dst) + 3.0:
				continue
			var combined_send := 0
			var avg_dist := 0.0
			for src in sources:
				combined_send += src.troops - 1
				avg_dist += src.global_position.distance_to(dst.global_position)
			avg_dist /= sources.size()
			if combined_send <= effective_def + 3:
				continue
			var score := _personality.score_joint_target(dst, combined_send, effective_def, avg_dist)
			if score > highest_target_score:
				highest_target_score = score
				target_candidate = dst
				best_sources = sources

		if target_candidate:
			for src in best_sources:
				_add_incoming(target_candidate, faction, src.troops - 1)
				battle_controller.dispatch_troops(src, target_candidate)
			return

	# 2. Evaluación táctica individual por base
	var actions_executed := 0
	var max_actions := int(_balance.get("actions", 2))
	for src in my_bases:
		if src.troops < _personality.min_troops_to_act:
			continue
		var best_target: BaseNode = null
		var highest_utility: float = -9999.0
		for dst in all_bases:
			if dst == src:
				continue
			var utility := evaluate_target_utility(src, dst)
			if utility > highest_utility:
				highest_utility = utility
				best_target = dst
		if best_target != null and highest_utility > _personality.action_threshold:
			_add_incoming(best_target, faction, src.troops - 1)
			battle_controller.dispatch_troops(src, best_target)
			actions_executed += 1
			if actions_executed >= max_actions:
				break

## Las bases más cercanas al objetivo con tropas para un ataque conjunto (respetando fortalezas del Oportunista)
func _joint_sources(my_bases: Array[BaseNode], dst: BaseNode) -> Array[BaseNode]:
	var sources: Array[BaseNode] = []
	for src in my_bases:
		if src.troops <= 2 or not battle_controller.can_dispatch(src, dst):
			continue
		if _personality.holds_fortress and src.base_type == BaseNode.BaseType.FORTRESS and src.troops < (src.max_capacity - 5):
			continue
		if src.global_position.distance_to(dst.global_position) < JOINT_ATTACK_RANGE:
			sources.append(src)
	sources.sort_custom(func(a, b):
		return a.global_position.distance_squared_to(dst.global_position) < b.global_position.distance_squared_to(dst.global_position))
	sources.resize(mini(sources.size(), int(_balance.get("joint_sources", MAX_JOINT_SOURCES))))
	return sources
