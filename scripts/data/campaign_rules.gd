extends RefCounted
class_name CampaignRules

## Reglas de continente sobre una copia del nivel construido. La campaña usa la de su
## continente (salvo los tutoriales) y el desafío diario rota por las seis según el día,
## para que cada día tenga una particularidad. Las expediciones también rotan esas reglas.
static func apply(level: Dictionary) -> void:
	var id: String = level.get("id", "")
	var mode := LevelDatabase.mode_of(id)
	if level.has("invasion_region"):
		_apply_invasion(level, str(level["invasion_region"]))
		return
	var continent := ""
	if mode == "daily":
		var continents := LevelDatabase.get_continents()
		continent = continents[posmod(DailyRewards.challenge_day(id), continents.size())]["id"]
	elif mode == "conquest":
		var continents := LevelDatabase.get_continents()
		var index := LevelGenerator.conquest_index(id)
		continent = continents[posmod(LevelGenerator.expedition_step(index) - 1 + LevelGenerator.expedition_of(index) - 1, continents.size())]["id"]
	elif LevelDatabase.get_level_ids().has(id) and id not in ["europe_1", "europe_2", "europe_3"]:
		continent = LevelDatabase.get_continent_of(id)
	if continent == "":
		return
	level["rule_key"] = "rule_" + continent
	apply_continent(level, continent, id)
	var bases: Array = level["bases"]
	if mode == "daily":
		if continent in ["europe", "africa"]:
			level["objective"] = "hold_capital"
			level["hold_seconds"] = 12.0
		elif continent == "north_america":
			level["objective"] = "hold_factories"
			level["hold_seconds"] = 8.0
		elif continent == "asia":
			level["objective"] = "hold_fortresses"
			level["hold_seconds"] = 8.0
	if LevelDatabase.get_level_ids().has(id) and LevelDatabase.get_level_number(id) == LevelDatabase.LEVELS_PER_CONTINENT:
		for base in bases:
			if base["faction"] == GameManager.Faction.ENEMY_1:
				base.merge({"boss": true, "type": "fortress", "tier": 3}, true)
				level["target_time"] += 25
				break
	if bases.any(func(base): return base.get("boss", false)):
		var balance := LevelDatabase.get_balance(id)
		level["boss_interval"] = balance["boss_interval"]
		level["boss_reinforcement"] = balance["boss_reinforcement"]

## The tactical rule of one continent applied to a built level (also used to stack a second rule)
static func apply_continent(level: Dictionary, continent: String, id: String) -> void:
	var bases: Array = level["bases"]
	if bases.is_empty():
		return
	match continent:
		"europe", "africa":
			var is_campaign := LevelDatabase.get_level_ids().has(id)
			var fallback_idx := mini(1 if continent == "europe" else 2, bases.size() - 1)
			var capital: Dictionary = {}
			if is_campaign and continent == "europe":
				capital = bases[fallback_idx]
			elif is_campaign and continent == "africa":
				for base in bases:
					if base["faction"] == GameManager.Faction.NEUTRAL:
						capital = base
						break
			else:
				capital = _first_neutral_without_type(bases)
				if capital.is_empty():
					for base in bases:
						if base["faction"] == GameManager.Faction.NEUTRAL:
							capital = base
							break
			if capital.is_empty():
				capital = bases[fallback_idx]
			capital["capital"] = true
			capital["production_bonus"] = 1.5 if continent == "europe" else 1.75
		"north_america", "asia":
			var is_campaign := LevelDatabase.get_level_ids().has(id)
			var target: Dictionary = {}
			if is_campaign:
				for base in bases:
					if base["faction"] == GameManager.Faction.NEUTRAL:
						target = base
						break
			else:
				target = _first_neutral_without_type(bases)
				if target.is_empty():
					for base in bases:
						if base["faction"] == GameManager.Faction.NEUTRAL:
							target = base
							break
			if not target.is_empty():
				target["type"] = "factory" if continent == "north_america" else "fortress"
				if continent == "asia" and is_campaign:
					target["troops"] = mini(int(target["troops"]), 14)
		"south_america":
			level["travel_multiplier"] = 0.8
		"oceania":
			level["sea_lanes"] = sea_lanes(bases, level.get("_route_positions", []))

## Regla de una región: no depende del continente ni del índice de campaña.
static func _apply_invasion(level: Dictionary, region_id: String) -> void:
	var region := InvasionDatabase.get_region(region_id)
	if region.is_empty():
		return
	var rule := str(region.get("rule", ""))
	level["rule_key"] = InvasionDatabase.rule_key(rule)
	var bases: Array = level["bases"]
	match rule:
		"capital", "oasis":
			var target := _base_at_city(bases, str(region.get("capital", "")))
			if not target.is_empty():
				target["capital"] = true
				target["production_bonus"] = 1.5 if rule == "capital" else 1.75
		"factory", "fortress":
			if not bases.any(func(base): return base.get("type", "") == rule):
				var special := _first_neutral_without_type(bases)
				if not special.is_empty():
					special["type"] = rule
					if rule == "fortress":
						special["troops"] = mini(int(special["troops"]), 14)
		"jungle":
			level["travel_multiplier"] = 0.8
		"sea_lanes":
			level["sea_lanes"] = sea_lanes(bases, level.get("_route_positions", []))
	if bases.any(func(base): return base.get("boss", false)):
		var balance := LevelDatabase.get_balance(str(level.get("id", "")))
		level["boss_interval"] = balance["boss_interval"]
		level["boss_reinforcement"] = balance["boss_reinforcement"]

static func _base_at_city(bases: Array, city_key: String) -> Dictionary:
	for base in bases:
		if str(base.get("city", "")) == city_key:
			return base
	return {}

static func _first_neutral_without_type(bases: Array) -> Dictionary:
	for base in bases:
		if base["faction"] == GameManager.Faction.NEUTRAL and not base.has("type"):
			return base
	return {}

## ponytail: árbol de rutas O(n³), n≤16; Prim con heap si se añaden mapas masivos.
## Siempre conectado: ninguna isla ni facción queda aislada.
static func sea_lanes(bases: Array, route_positions: Array = []) -> Array[Vector2i]:
	var routes: Array[Vector2i] = []
	if bases.is_empty():
		return routes
	if route_positions.size() != bases.size():
		route_positions = bases.map(func(base): return base["pos"])
	var reached := [0]
	while reached.size() < bases.size():
		var best := Vector2i(-1, -1)
		var distance := INF
		for i in reached:
			for j in bases.size():
				if reached.has(j):
					continue
				var d: float = route_positions[i].distance_squared_to(route_positions[j])
				if d < distance:
					distance = d
					best = Vector2i(i, j)
		routes.append(best)
		reached.append(best.y)
	return routes

static func description(level: Dictionary) -> String:
	var parts: PackedStringArray = []
	if level.has("rule_key"):
		parts.append(LocaleStrings.text(level["rule_key"]))
	if level.has("rule_key_2"):
		parts.append(LocaleStrings.text(level["rule_key_2"]))
	if level.get("bases", []).any(func(base): return base.get("boss", false)):
		parts.append(LocaleStrings.text("boss_rule") % [level.get("boss_reinforcement", 10), roundi(level.get("boss_interval", 18.0))])
	return "\n".join(parts)
