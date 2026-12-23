extends Node

## AchievementManager: convierte eventos en estadísticas, misiones, XP y logros.
## Sólo lógica: el estado se guarda en GameManager y los avisos los muestra Toasts.
## Los logros se comprueban en cuanto cambia una estadística (el aviso espera al resultado),
## pero las estadísticas sólo se escriben en disco al terminar la batalla o al desbloquear.

var _lost_base_this_battle: bool = false

func _ready() -> void:
	EventBus.battle_started.connect(_on_battle_started)
	EventBus.base_captured.connect(_on_base_captured)
	EventBus.battle_won.connect(_on_battle_won)
	EventBus.battle_lost.connect(_on_battle_lost)
	EventBus.troops_dispatched.connect(_on_troops_dispatched)
	EventBus.troops_retreated.connect(_on_troops_retreated)
	EventBus.player_assault.connect(_on_player_assault)
	EventBus.upgrade_purchased.connect(_on_upgrade_purchased)
	EventBus.daily_reward_claimed.connect(_on_daily_reward_claimed)

func _on_upgrade_purchased(_id: String, _level: int) -> void:
	check_all("max_upgrade_level")

func _on_daily_reward_claimed(_streak: int, _reward: int) -> void:
	check_all("daily_streak")

func _is_active_battle() -> bool:
	var scene := get_tree().current_scene if is_inside_tree() else null
	return scene is BattleController and not scene.is_game_over

## Valor actual de la estadística de un logro (guardada o derivada del progreso)
func get_stat(stat: String) -> int:
	match stat:
		"three_star_levels":
			return GameManager.completed_levels.values().count(3)
		"levels_completed":
			return GameManager.completed_levels.size()
		"continents_completed":
			var done := 0
			for c in LevelDatabase.get_continents():
				if GameManager.is_continent_complete(c["id"]):
					done += 1
			return done
		"invasion_regions":
			return GameManager.completed_invasion_regions()
		"invasion_mastery":
			return GameManager.mastered_invasion_regions()
		"ascension_tiers":
			return GameManager.ascension_tiers_completed()
		"perfect_ascension_tiers":
			return GameManager.perfect_ascension_tiers()
		"medals":
			return GameManager.medals.size()
		"max_upgrade_level":
			return GameManager.upgrades.values().max()
	return GameManager.get_stat(stat)

## Progreso de un logro en [0, 1]
func get_progress(achievement: Dictionary) -> float:
	return clampf(float(get_stat(achievement["stat"])) / achievement["goal"], 0.0, 1.0)

## Desbloquea los logros cumplidos; devuelve los ids recién desbloqueados
func check_all(only_stat: String = "") -> Array[String]:
	var defer_save := _is_active_battle()
	if not defer_save:
		GameManager.begin_save_batch()
	var unlocked: Array[String] = []
	var values := {}
	for a in AchievementDatabase.get_all():
		if only_stat != "" and a["stat"] != only_stat:
			continue
		if GameManager.is_achievement_unlocked(a["id"]):
			continue
		var stat: String = a["stat"]
		if not values.has(stat):
			values[stat] = get_stat(stat)
		if values[stat] >= a["goal"]:
			GameManager.unlock_achievement(a["id"], defer_save)
			unlocked.append(a["id"])
			EventBus.achievement_unlocked.emit(a["id"])
	if not defer_save:
		GameManager.end_save_batch()
	return unlocked

func _on_battle_started(_level_id: String) -> void:
	_lost_base_this_battle = false

func _on_base_captured(base: Node, previous_faction: int, new_faction: int) -> void:
	if new_faction == GameManager.Faction.PLAYER:
		GameManager.add_stat("bases_captured")
		GameManager.advance_mission("captures")
		if base is BaseNode and base.perk_text() != "":
			GameManager.advance_mission("special")
		check_all("bases_captured")
	elif previous_faction == GameManager.Faction.PLAYER:
		_lost_base_this_battle = true

func _on_battle_won(battle_stats: Dictionary) -> void:
	GameManager.begin_save_batch()
	GameManager.record_battle_result(battle_stats, not _lost_base_this_battle)
	GameManager.add_stat("victories")
	if battle_stats.get("time", INF) < AchievementDatabase.BLITZ_SECONDS:
		GameManager.add_stat("fast_victories")
	if not _lost_base_this_battle:
		GameManager.add_stat("flawless_victories")
		if LevelDatabase.mode_of(battle_stats.get("level_id", "")) == "ascension":
			GameManager.add_stat("flawless_ascensions")
	if battle_stats.get("last_stand", false):
		GameManager.add_stat("last_stand_wins")
	check_all()
	GameManager.save_game()
	GameManager.end_save_batch()

func _on_battle_lost() -> void:
	GameManager.experience += GameManager.DEFEAT_XP
	GameManager.save_game()

func _on_troops_dispatched(_from: Node, _to: Node, count: int, faction: int) -> void:
	if faction == GameManager.Faction.PLAYER:
		GameManager.record_stat_max("biggest_stream", count)
		check_all("biggest_stream")

func _on_player_assault(source_count: int) -> void:
	GameManager.record_stat_max("chain_max", source_count)
	if source_count >= 2:
		GameManager.advance_mission("chain")
	check_all("chain_max")

func _on_troops_retreated(faction: int) -> void:
	if faction == GameManager.Faction.PLAYER:
		GameManager.add_stat("retreats")
		GameManager.advance_mission("retreat")
		check_all("retreats")
