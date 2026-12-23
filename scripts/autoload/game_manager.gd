extends Node

## GameManager: Gestor central de estado, economía, mejoras y persistencia

signal save_status_changed()

enum Faction {
	NEUTRAL = 0,
	PLAYER = 1,
	ENEMY_1 = 2,
	ENEMY_2 = 3,
	ENEMY_3 = 4
}

const FACTION_COLORS = {
	Faction.NEUTRAL: Color(0.47, 0.56, 0.61),    # Gris pizarra
	Faction.PLAYER: Color(0.13, 0.59, 0.95),     # Azul brillante
	Faction.ENEMY_1: Color(0.96, 0.26, 0.21),    # Rojo carmesí
	Faction.ENEMY_2: Color(1.0, 0.76, 0.03),     # Amarillo ámbar
	Faction.ENEMY_3: Color(0.30, 0.69, 0.31)     # Verde esmeralda
}

## Una fila por mejora: coste base, mejora por nivel (tropas o puntos porcentuales) y el nivel de
## Ascensión que la abre (1 = disponible desde el principio). Añadir una mejora es añadir una fila.
const UPGRADES := {
	"starting_troops": {"cost": 50, "step": 5, "tier": 1},
	"production_rate": {"cost": 75, "step": 15, "tier": 1},
	"troop_speed": {"cost": 60, "step": 10, "tier": 1},
	"gold_bonus": {"cost": 100, "step": 10, "tier": 1},
	"fortification": {"cost": 200, "step": 5, "tier": 2},
	"capacity": {"cost": 250, "step": 10, "tier": 3},
	"conscription": {"cost": 300, "step": 2, "tier": 4},
	"breaching": {"cost": 400, "step": 5, "tier": 5},
}
## Mejoras que se recomiendan antes que el resto: reclutar y abrir territorio primero
const CORE_COMBAT_UPGRADES := ["production_rate", "starting_troops", "troop_speed"]
const EXTRA_COMBAT_UPGRADES := ["fortification", "capacity", "conscription", "breaching"]
## Crecimiento del coste por nivel: base × (1 + n + n²/4). Suave para que siempre haya una
## compra a pocas victorias (nivel 9 ≈ 30× la primera, antes 200×)
const UPGRADE_COST_QUADRATIC := 0.25

const MAX_UPGRADE_LEVEL = 10
const DEFAULT_COINS = 150
const FIRST_LEVEL_ID := "europe_1"
const SAVE_VERSION = 8
const DEFAULT_SETTINGS := {"volume": 0.8, "music_volume": 0.8, "vibration": true, "speed": 1.0, "colorblind": false,
	"light_mode": true, "reduced_motion": false, "high_contrast_map": false, "battle_controls_button": false, "text_scale": 0.0, "vibration_intensity": 0.55,
	"share_analytics": true, "share_crashes": true}
const MAX_SAVE_BYTES := 2_000_000
const HAPTIC_INTERVAL_MS := 80
const GAME_SPEEDS := [0.75, 1.0, 1.5, 2.0]
const ACCESSIBLE_FACTION_COLORS := [Color("8796a5"), Color("0072b2"), Color("d55e00"), Color("f0e442"), Color("cc79a7")]
## Cosméticos iniciales: uno gratis por categoría
const DEFAULT_COSMETICS_EQUIPPED := {"army_color": "color_blue", "troop_style": "troop_classic", "base_shape": "base_round", "map_theme": "theme_daylight"}

## Fracción de oro que se concede al repetir un nivel ya superado sin mejorar estrellas
const REPLAY_GOLD_FACTOR = 0.25
const DEFEAT_XP := 10
const MAX_DEFEAT_REWARDS := 2
const FIRST_BOSS_GOLD := 150
## Oro al completar la colección de ciudades de un continente
const COLLECTION_GOLD := 200
## Regiones por expedición en la conquista libre; la última es un jefe con premio doble
const EXPEDITION_SIZE := 5
## Gold per region keeps growing (+15 each) up to this region, so deep expeditions still pay for upgrades
const CONQUEST_GOLD_CAP_INDEX := 60

var coins: int = DEFAULT_COINS
var upgrades: Dictionary = {}
var current_continent: String = LevelDatabase.get_continent_of(FIRST_LEVEL_ID)
var current_level_id: String = FIRST_LEVEL_ID
var completed_levels: Dictionary = {} # level_id: stars (1-3)
var unlocked_levels: Array[String] = [FIRST_LEVEL_ID]
var sound_muted: bool = false
var music_muted: bool = false
var seen_tips: Array[String] = []
## Estadísticas acumuladas para los logros (bases capturadas, victorias...)
var stats: Dictionary = {}
## Estado de cada logro: ACHIEVEMENT_UNLOCKED (recompensa pendiente) o ACHIEVEMENT_CLAIMED
var achievements: Dictionary = {}
## Recompensa diaria y desafío del día (días locales, ver DailyRewards.today)
var daily: Dictionary = {}
## Nivel diario o de conquista en juego; vacío = campaña. No se persiste.
var special_level_id: String = ""
## Nivel de campaña elegido para la batalla; no mueve el marcador si es una repetición.
var battle_level_id: String = ""
## Código canónico del idioma de la interfaz (ver LanguageCatalog).
var language: String:
	get:
		return LocaleStrings.lang
	set(value):
		LocaleStrings.set_locale(value)
## Primer arranque: false hasta que el jugador entra en su primera batalla
var has_started: bool = false
## Siguiente región de expedición por jugar; la dificultad crece hasta su techo.
var conquest_next: int = 0
## Ciudades reales conquistadas en cualquier modo (claves de GeoDatabase)
var conquered_cities: Array[String] = []
## Estética desbloqueada y equipada (ver CosmeticsDatabase)
var cosmetics_owned: Array[String] = []
var cosmetics_equipped: Dictionary = {}
var settings: Dictionary = {}
var experience: int = 0
var missions: Dictionary = {}
var daily_best: Dictionary = {}
## Tiempo de victoria más rápido por nivel de campaña (segundos de simulación).
var campaign_best: Dictionary = {}
## Niveles de campaña ganados sin perder ninguna base (medalla de dominio)
var medals: Array[String] = []
## Invasiones: estrellas por frente ("inv_<región>_<1..3>") y regiones ya premiadas.
## Se guardan aparte de la campaña para no alterar estrellas, logros ni desbloqueos.
var invasion_stars: Dictionary = {}
var invasion_rewards: Array[String] = []
## Ascension: estrellas por nivel ("asc<nivel>_<id de campaña>"). Los desbloqueos se derivan de aquí.
var ascension_stars: Dictionary = {}
## Continentes cuya colección del atlas ya se ha cobrado
var collections_claimed: Array[String] = []
## Intentos con recompensa de consuelo por nivel pendiente (máximo dos).
var defeat_rewards: Dictionary = {}
## Batalla en curso sin mejoras de combate (desafío diario, comparable entre jugadores)
var normalized_battle: bool = false

const ACHIEVEMENT_UNLOCKED := "unlocked"
const ACHIEVEMENT_CLAIMED := "claimed"
const MAX_COINS := 1_000_000_000
const MAX_EXPERIENCE := 1_000_000_000
const MAX_STAT_VALUE := 1_000_000_000
const MAX_CONQUEST_NEXT := 1_000_000
const MAX_SEEN_TIPS := 128
const MAX_TIP_ID_LEN := 64

## Multiplicador de producción de las facciones enemigas en la batalla actual (curva de dificultad)
var enemy_production_multiplier: float = 1.0

var save_path: String = "user://invade_save.json"
var save_error: Error = OK
var save_recovered := false
var application_active := true
var _last_haptic_ms := -HAPTIC_INTERVAL_MS
var _last_haptic_duration := 0
var _save_blocked := false
var _privacy_dirty := false
var _save_batch_depth := 0
var _save_requested := false
var _save_scheduled := false
var _save_timer: Timer
var _last_saved_text := ""
var _last_saved_path := ""
var _conquered_city_set: Dictionary = {}
const SAVE_DELAY := 0.5

func _init() -> void:
	# Autoloads run before the test scene can select its per-suite save file.
	if "\n".join(OS.get_cmdline_args()).replace("\\", "/").contains("scenes/tests/"):
		save_path = "user://automation_startup_save.json"
	_apply_save({})

func _ready() -> void:
	load_game()
	# Consent is stored separately so recovering an older gameplay backup cannot
	# silently re-enable a privacy choice the player already turned off.
	_load_privacy_settings()
	if save_error == OK and not FileAccess.file_exists(save_path):
		save_game()
	elif save_error == OK and not FileAccess.file_exists(privacy_path()):
		_write_privacy_settings()

func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED:
			if application_active:
				application_active = false
				save_game()
		NOTIFICATION_APPLICATION_FOCUS_IN, NOTIFICATION_APPLICATION_RESUMED:
			if not application_active:
				application_active = true
				if save_error != OK:
					save_status_changed.emit()
		NOTIFICATION_WM_CLOSE_REQUEST, NOTIFICATION_WM_GO_BACK_REQUEST:
			save_game()

func get_total_stars() -> int:
	var total := 0
	for lvl in completed_levels:
		total += int(completed_levels[lvl])
	return total

func get_max_possible_stars() -> int:
	return LevelDatabase.get_level_ids().size() * 3

## Bonificación total de una mejora con su nivel actual (tropas o puntos porcentuales)
func get_upgrade_bonus(upgrade_id: String) -> int:
	if normalized_battle and upgrade_id != "gold_bonus":
		return 0
	return upgrades.get(upgrade_id, 0) * UPGRADES[upgrade_id]["step"]

## Defensa extra de tus bases (fracción)
func get_defense_bonus() -> float:
	return get_upgrade_bonus("fortification") / 100.0

func get_capacity_multiplier() -> float:
	return 1.0 + get_upgrade_bonus("capacity") / 100.0

## Tropas que añade cada base que capturas
func get_capture_garrison() -> int:
	return get_upgrade_bonus("conscription")

## Fracción de defensa que pierden las fortalezas ajenas
func get_breach_reduction() -> float:
	return get_upgrade_bonus("breaching") / 100.0

func is_upgrade_unlocked(upgrade_id: String) -> bool:
	return UPGRADES.has(upgrade_id) and (UPGRADES[upgrade_id]["tier"] <= 1 or is_ascension_unlocked(UPGRADES[upgrade_id]["tier"]))

## Mejoras visibles ahora, en el orden de la tabla
func available_upgrades() -> Array[String]:
	var ids: Array[String] = []
	for id in UPGRADES:
		if is_upgrade_unlocked(id):
			ids.append(id)
	return ids

func get_starting_troops_bonus() -> int:
	return get_upgrade_bonus("starting_troops")

func get_production_multiplier() -> float:
	return 1.0 + get_upgrade_bonus("production_rate") / 100.0

func get_troop_speed_multiplier() -> float:
	return 1.0 + get_upgrade_bonus("troop_speed") / 100.0

func get_gold_multiplier() -> float:
	return 1.0 + get_upgrade_bonus("gold_bonus") / 100.0

## Multiplicador de producción aplicable a una facción en la batalla actual
func get_faction_production_multiplier(faction: int) -> float:
	if faction == Faction.PLAYER:
		return get_production_multiplier()
	if faction == Faction.NEUTRAL:
		return 0.0
	return enemy_production_multiplier

func get_upgrade_cost(upgrade_id: String) -> int:
	if not is_upgrade_unlocked(upgrade_id):
		return -1
	var lvl: int = upgrades.get(upgrade_id, 0)
	if lvl >= MAX_UPGRADE_LEVEL:
		return -1
	var base_cost: int = UPGRADES[upgrade_id]["cost"]
	return int(round(base_cost * (1.0 + lvl + lvl * lvl * UPGRADE_COST_QUADRATIC)))

## Primero reclutar y abrir territorio; marcha después. Nunca recomendar oro
## para resolver un combate. El filtro de saldo permite ofrecer una compra real.
func recommended_combat_upgrade(affordable_only: bool = false) -> String:
	for group in [CORE_COMBAT_UPGRADES, EXTRA_COMBAT_UPGRADES]:
		var best := ""
		var best_score := INF
		for id in group:
			var cost := get_upgrade_cost(id)
			if cost < 0 or (affordable_only and cost > coins):
				continue
			var score := float(upgrades.get(id, 0)) + (2.0 if id == "troop_speed" else 0.0)
			if score < best_score:
				best = id
				best_score = score
		if best != "":
			return best
	return ""

func can_suggest_combat_upgrade() -> bool:
	return LevelDatabase.mode_of(get_battle_level_id()) != "daily" and recommended_combat_upgrade(true) != ""

## Primera compra guiada: aún no ha mejorado nada y ya puede permitírselo
func should_suggest_first_upgrade() -> bool:
	return upgrades.values().max() == 0 and can_suggest_combat_upgrade()

func buy_upgrade(upgrade_id: String) -> bool:
	var cost := get_upgrade_cost(upgrade_id)
	if cost < 0 or coins < cost:
		return false
	coins -= cost
	upgrades[upgrade_id] = upgrades.get(upgrade_id, 0) + 1
	save_game()
	EventBus.coins_updated.emit(coins)
	EventBus.upgrade_purchased.emit(upgrade_id, upgrades[upgrade_id])
	return true

func add_coins(amount: int) -> void:
	coins = clampi(coins + amount, 0, MAX_COINS)
	save_game()
	EventBus.coins_updated.emit(coins)

## Oro a conceder por una victoria: completo la primera vez, la mitad si se mejoran estrellas
## y una fracción reducida al repetir (evita el farmeo del primer nivel)
func calculate_victory_gold(level_id: String, stars: int, base_amount: int) -> int:
	var previous := level_stars(level_id)
	var factor := 1.0
	if previous > 0:
		factor = 0.5 if stars > previous else REPLAY_GOLD_FACTOR
	var index := LevelDatabase.get_level_ids().find(Ascension.base_of(level_id))
	if index >= 0:
		base_amount += index * 12
		if previous == 0 and LevelDatabase.get_level_number(level_id) == LevelDatabase.LEVELS_PER_CONTINENT:
			base_amount += FIRST_BOSS_GOLD
	return int(round(base_amount * factor * get_gold_multiplier() * Ascension.gold_scale(Ascension.tier_of(level_id))))

## Apply mode-specific progression and return the existing victory presentation fields.
func victory_rewards(level_id: String, stars: int, player_bases_count: int, flawless: bool) -> Dictionary:
	var mode := LevelDatabase.mode_of(level_id)
	var is_replay: bool
	var total_gold: int
	var new_medal := false
	var new_continent := false
	var boss_gold := 0
	var region_complete := false
	var region_mastered := false
	var region_bonus := 0
	var mastery_bonus := 0
	var continent_reward := ""
	var ascension_unlocked := 0
	match mode:
		"ascension":
			var previous_stars := level_stars(level_id)
			if previous_stars == 0 and LevelDatabase.get_level_number(level_id) == LevelDatabase.LEVELS_PER_CONTINENT:
				boss_gold = roundi(FIRST_BOSS_GOLD * get_gold_multiplier() * Ascension.gold_scale(Ascension.tier_of(level_id)))
			is_replay = previous_stars > 0 and stars <= previous_stars
			total_gold = calculate_victory_gold(level_id, stars, 60 + player_bases_count * 15)
			ascension_unlocked = complete_ascension_level(level_id, stars)
		"daily":
			is_replay = is_daily_challenge_done(DailyRewards.challenge_day(level_id))
			total_gold = complete_daily_challenge(level_id)
		"conquest":
			is_replay = false
			total_gold = complete_conquest(LevelGenerator.conquest_index(level_id))
		"invasion":
			var invasion_result := complete_invasion_level(level_id, stars)
			is_replay = bool(invasion_result.get("is_replay", false))
			total_gold = int(invasion_result.get("gold", 0))
			region_complete = bool(invasion_result.get("region_complete", false))
			region_mastered = bool(invasion_result.get("region_mastered", false))
			region_bonus = int(invasion_result.get("region_bonus", 0))
			mastery_bonus = int(invasion_result.get("mastery_bonus", 0))
			continent_reward = str(invasion_result.get("continent_reward", ""))
		_:
			var continent := LevelDatabase.get_continent_of(level_id)
			new_continent = not is_continent_complete(continent)
			var was_complete := is_campaign_complete()
			var previous_stars: int = int(completed_levels.get(level_id, 0))
			if previous_stars == 0 and LevelDatabase.get_level_number(level_id) == LevelDatabase.LEVELS_PER_CONTINENT:
				boss_gold = roundi(FIRST_BOSS_GOLD * get_gold_multiplier())
			is_replay = previous_stars > 0 and stars <= previous_stars
			total_gold = calculate_victory_gold(level_id, stars, 60 + player_bases_count * 15)
			new_medal = flawless and not medals.has(level_id)
			complete_level(level_id, stars, flawless)
			new_continent = new_continent and is_continent_complete(continent)
			if not was_complete and is_campaign_complete():
				ascension_unlocked = Ascension.MIN_TIER
	add_coins(total_gold)
	return {
		"gold_earned": total_gold,
		"is_continent_conquest": mode == "campaign" and LevelDatabase.get_level_number(level_id) == LevelDatabase.LEVELS_PER_CONTINENT,
		"is_replay": is_replay,
		"is_daily_challenge": mode == "daily",
		"is_conquest": mode == "conquest",
		"is_invasion": mode == "invasion",
		"is_ascension": mode == "ascension",
		"ascension_tier": Ascension.tier_of(level_id),
		"ascension_unlocked": ascension_unlocked,
		"region_id": InvasionDatabase.get_region_of_level(level_id) if mode == "invasion" else "",
		"region_complete": region_complete,
		"region_mastered": region_mastered,
		"region_bonus": region_bonus,
		"mastery_bonus": mastery_bonus,
		"continent_reward": continent_reward,
		"new_medal": new_medal,
		"new_continent": new_continent,
		"invasions_unlocked": LevelDatabase.get_continent_of(level_id) if new_continent else "",
		"boss_gold": boss_gold,
		"expedition_finale": mode == "conquest" and LevelGenerator.is_expedition_finale(LevelGenerator.conquest_index(level_id)),
	}

## No recompensa abandonar, perder enseguida, repetir un nivel ganado ni
## capturar la misma base varias veces. No depende de las mejoras de botín.
func award_defeat_gold(level_id: String, unique_captures: int, seconds: float) -> int:
	if not _is_campaign_level(level_id) or completed_levels.has(level_id) or unique_captures < 1 or seconds < 15.0:
		return 0
	var claims := int(defeat_rewards.get(level_id, 0))
	if claims >= MAX_DEFEAT_REWARDS:
		return 0
	var amount := roundi((60 + LevelDatabase.get_level_ids().find(level_id) * 12) * 0.2)
	defeat_rewards[level_id] = claims + 1
	add_coins(amount)
	return amount

func complete_level(level_id: String, stars: int, medal: bool = false) -> void:
	var clamped_stars := clampi(stars, 1, 3)
	var current_stars: int = int(completed_levels.get(level_id, 0))
	if clamped_stars > current_stars:
		completed_levels[level_id] = clamped_stars
	if medal and not medals.has(level_id):
		medals.append(level_id)

	# Desbloquear siguiente nivel. Repetir un nivel antiguo no mueve el marcador.
	var next_id = get_next_level(level_id)
	if next_id != "":
		if not unlocked_levels.has(next_id):
			unlocked_levels.append(next_id)
		if level_id == current_level_id:
			current_level_id = next_id
			current_continent = LevelDatabase.get_continent_of(next_id)

	save_game()

func is_level_unlocked(level_id: String) -> bool:
	if Ascension.is_ascension(level_id):
		return is_ascension_unlocked(Ascension.tier_of(level_id))
	return unlocked_levels.has(level_id)

## Siguiente nivel de la campaña ("" tras el último o si no es de campaña)
func get_next_level(level_id: String) -> String:
	var ids := LevelDatabase.get_level_ids()
	var i := ids.find(level_id)
	return ids[i + 1] if i >= 0 and i + 1 < ids.size() else ""

## Nivel que carga la batalla sin perder el punto de la campaña
func get_battle_level_id() -> String:
	if special_level_id != "":
		return special_level_id
	return battle_level_id if battle_level_id != "" else current_level_id

## Elige el nivel de la próxima batalla sin perder el punto de la campaña
func play_level(level_id: String) -> void:
	if LevelDatabase.mode_of(level_id) != "campaign":
		special_level_id = level_id
		battle_level_id = ""
	else:
		special_level_id = ""
		battle_level_id = level_id
		# Repetir un nivel ya superado no retrocede el marcador de campaña.
		if not completed_levels.has(level_id):
			current_level_id = level_id
			current_continent = LevelDatabase.get_continent_of(level_id)

## Juega una región de conquista libre ("conquest_<n>")
func play_conquest(index: int) -> void:
	play_level(LevelGenerator.conquest_id(index))

## Nombre de facción en el idioma actual (etiquetas de la barra de dominancia)
func faction_name(faction: int) -> String:
	return LocaleStrings.text("faction_%d" % faction)

## Color real de una facción en batalla (el jugador usa su color de la tienda)
func faction_color(faction: int) -> Color:
	if settings.get("colorblind", false) or settings.get("high_contrast_map", false):
		return ACCESSIBLE_FACTION_COLORS[clampi(faction, 0, 4)]
	if faction == Faction.PLAYER:
		return player_color()
	return FACTION_COLORS.get(faction, Color.GRAY)

## Color del ejército equipado en la tienda de estética
func player_color() -> Color:
	return CosmeticsDatabase.get_by_id(cosmetics_equipped.get("army_color", "")).get("color", FACTION_COLORS[Faction.PLAYER])

func player_level() -> int:
	return PlayerRank.level(experience)

func is_continent_complete(continent_id: String) -> bool:
	for id in LevelDatabase.get_continent_level_ids(continent_id):
		if not completed_levels.has(id):
			return false
	return true

func completed_continents_count() -> int:
	var count := 0
	for c in LevelDatabase.get_continents():
		if is_continent_complete(c["id"]):
			count += 1
	return count

func is_campaign_complete() -> bool:
	for c in LevelDatabase.get_continents():
		if not is_continent_complete(c["id"]):
			return false
	return true

# =========================================================================
# Ascension: la campaña repetida con enemigos más duros; cada nivel exige completar el anterior
# =========================================================================

## Estrellas de un nivel de campaña o de ascensión (0 = sin completar)
func level_stars(level_id: String) -> int:
	if Ascension.is_ascension(level_id):
		return int(ascension_stars.get(level_id, 0))
	return int(completed_levels.get(level_id, 0))

## El primer nivel exige toda la campaña; cada siguiente, el nivel anterior completo.
func is_ascension_unlocked(tier: int) -> bool:
	if tier < Ascension.MIN_TIER or tier > Ascension.MAX_TIER:
		return false
	return is_campaign_complete() if tier == Ascension.MIN_TIER else is_ascension_complete(tier - 1)

func is_ascension_complete(tier: int) -> bool:
	if ascension_stars.is_empty():
		return false
	for id in Ascension.tier_level_ids(tier):
		if not ascension_stars.has(id):
			return false
	return true

func ascension_tiers_completed() -> int:
	if ascension_stars.is_empty():
		return 0
	var done := 0
	for tier in range(Ascension.MIN_TIER, Ascension.MAX_TIER + 1):
		if is_ascension_complete(tier):
			done += 1
	return done

func perfect_ascension_tiers() -> int:
	if ascension_stars.is_empty():
		return 0
	var done := 0
	for tier in range(Ascension.MIN_TIER, Ascension.MAX_TIER + 1):
		var perfect := true
		for id in Ascension.tier_level_ids(tier):
			if int(ascension_stars.get(id, 0)) != 3:
				perfect = false
				break
		if perfect:
			done += 1
	return done

func ascension_stars_in_tier(tier: int) -> int:
	var total := 0
	for id in Ascension.tier_level_ids(tier):
		total += int(ascension_stars.get(id, 0))
	return total

## Nivel de ascensión abierto más alto aún sin completar (1 = la campaña normal)
func recommended_ascension_tier() -> int:
	var tier := 1
	while tier < Ascension.MAX_TIER and is_ascension_unlocked(tier + 1):
		tier += 1
		if not is_ascension_complete(tier):
			return tier
	return tier

## Siguiente nivel del mismo nivel de ascensión ("" tras el último)
func next_ascension_level(level_id: String) -> String:
	var parsed := Ascension.parse(level_id)
	if parsed.is_empty():
		return ""
	var next := get_next_level(parsed["base"])
	return Ascension.level_id(parsed["tier"], next) if next != "" else ""

## Guarda las estrellas; devuelve el nivel de ascensión recién desbloqueado (0 si ninguno)
func complete_ascension_level(level_id: String, stars: int) -> int:
	var parsed := Ascension.parse(level_id)
	if parsed.is_empty():
		return 0
	var next_tier: int = parsed["tier"] + 1
	var was_unlocked := is_ascension_unlocked(next_tier)
	ascension_stars[level_id] = maxi(level_stars(level_id), clampi(stars, 1, 3))
	return next_tier if not was_unlocked and is_ascension_unlocked(next_tier) else 0

# =========================================================================
# Invasiones regionales: tres frentes por región, desbloqueadas por continente
# =========================================================================

func is_invasion_unlocked(region_id: String) -> bool:
	var region := InvasionDatabase.get_region(region_id)
	return not region.is_empty() and is_continent_complete(str(region["continent"]))

## Los frentes de una región son secuenciales: el segundo exige ganar el primero.
func is_invasion_level_unlocked(level_id: String) -> bool:
	var parsed := InvasionDatabase.parse_level(level_id)
	if parsed.is_empty() or not is_invasion_unlocked(str(parsed["region_id"])):
		return false
	if int(parsed["step"]) == 1:
		return true
	var previous := InvasionDatabase.level_id(str(parsed["region_id"]), int(parsed["step"]) - 1)
	return int(invasion_stars.get(previous, 0)) > 0

func invasion_level_stars(level_id: String) -> int:
	return int(invasion_stars.get(level_id, 0))

func region_completed_fronts(region_id: String) -> int:
	if invasion_stars.is_empty():
		return 0
	var count := 0
	for step in range(1, InvasionDatabase.FRONTS + 1):
		if int(invasion_stars.get(InvasionDatabase.level_id(region_id, step), 0)) > 0:
			count += 1
	return count

func region_stars(region_id: String) -> int:
	if invasion_stars.is_empty():
		return 0
	var total := 0
	for step in range(1, InvasionDatabase.FRONTS + 1):
		total += int(invasion_stars.get(InvasionDatabase.level_id(region_id, step), 0))
	return total

func is_region_complete(region_id: String) -> bool:
	return region_completed_fronts(region_id) == InvasionDatabase.FRONTS

func is_region_mastered(region_id: String) -> bool:
	if invasion_stars.is_empty():
		return false
	for step in range(1, InvasionDatabase.FRONTS + 1):
		if int(invasion_stars.get(InvasionDatabase.level_id(region_id, step), 0)) != 3:
			return false
	return true

func completed_invasion_regions() -> int:
	if invasion_stars.is_empty():
		return 0
	var count := 0
	for r in InvasionDatabase.get_regions():
		if is_region_complete(r["id"]):
			count += 1
	return count

func mastered_invasion_regions() -> int:
	if invasion_stars.is_empty():
		return 0
	var count := 0
	for r in InvasionDatabase.get_regions():
		if is_region_mastered(r["id"]):
			count += 1
	return count

func total_invasion_fronts() -> int:
	var count := 0
	for stars in invasion_stars.values():
		if int(stars) > 0:
			count += 1
	return count

func total_invasion_stars() -> int:
	var total := 0
	for stars in invasion_stars.values():
		total += int(stars)
	return total

func all_regions_complete(continent_id: String) -> bool:
	if invasion_stars.is_empty():
		return false
	for r in InvasionDatabase.get_regions_by_continent(continent_id):
		if not is_region_complete(r["id"]):
			return false
	return true

## Primera región pendiente de un continente ya desbloqueado; si no hay, la primera.
func recommended_invasion_region(continent_id: String = "") -> String:
	var candidates: Array[Dictionary] = []
	if continent_id == "":
		for continent in LevelDatabase.get_continents():
			if is_continent_complete(continent["id"]):
				candidates.append_array(InvasionDatabase.get_regions_by_continent(continent["id"]))
	else:
		if is_continent_complete(continent_id):
			candidates = InvasionDatabase.get_regions_by_continent(continent_id)
	for region in candidates:
		if not is_region_complete(region["id"]):
			return str(region["id"])
	return ""

func next_invasion_level(level_id: String) -> String:
	var parsed := InvasionDatabase.parse_level(level_id)
	if parsed.is_empty():
		return ""
	var region_id := str(parsed["region_id"])
	var step := int(parsed["step"])
	if step < InvasionDatabase.FRONTS:
		return InvasionDatabase.level_id(region_id, step + 1)
	var pending_current := first_pending_invasion_front(region_id)
	if pending_current != "":
		return pending_current
	var region := InvasionDatabase.get_region(region_id)
	for candidate in InvasionDatabase.get_regions_by_continent(str(region["continent"])):
		var pending := first_pending_invasion_front(str(candidate["id"]))
		if pending != "":
			return pending
	return ""

## Primer frente sin completar y ya desbloqueado de una región; vacío si está completa.
func first_pending_invasion_front(region_id: String) -> String:
	for level_id in InvasionDatabase.get_region_level_ids(region_id):
		if is_invasion_level_unlocked(level_id) and int(invasion_stars.get(level_id, 0)) == 0:
			return level_id
	return ""

func calculate_invasion_gold(level_id: String, stars: int) -> int:
	var parsed := InvasionDatabase.parse_level(level_id)
	if parsed.is_empty():
		return 0
	var region: Dictionary = parsed["region"]
	var step := int(parsed["step"])
	var previous := int(invasion_stars.get(level_id, 0))
	var factor := 1.0
	if previous > 0:
		factor = 0.5 if stars > previous else REPLAY_GOLD_FACTOR
	var base := 50 + int(region["tier"]) * 20 + step * 10
	return int(round(base * factor * get_gold_multiplier()))

## Registra una victoria de invasión. Devuelve el desglose para la pantalla de victoria.
func complete_invasion_level(level_id: String, stars: int) -> Dictionary:
	var parsed := InvasionDatabase.parse_level(level_id)
	if parsed.is_empty():
		return {}
	var region_id := str(parsed["region_id"])
	var region: Dictionary = parsed["region"]
	var previous := int(invasion_stars.get(level_id, 0))
	var before_complete := is_region_complete(region_id)
	var before_mastered := is_region_mastered(region_id)
	var before_continent := all_regions_complete(str(region["continent"]))
	# Calculate before writing the new stars: the payout compares against the old value.
	var gold := calculate_invasion_gold(level_id, stars)
	if stars > previous:
		invasion_stars[level_id] = clampi(stars, 1, 3)

	var region_bonus := 0
	var mastery_bonus := 0
	if is_region_complete(region_id) and not before_complete and not invasion_rewards.has(region_id):
		invasion_rewards.append(region_id)
		region_bonus = InvasionDatabase.REGION_COMPLETION_GOLD + int(region["tier"]) * 50
		gold += region_bonus
	if is_region_mastered(region_id) and not before_mastered:
		mastery_bonus = InvasionDatabase.REGION_MASTERY_GOLD + int(region["tier"]) * 25
		gold += mastery_bonus

	var continent_reward := ""
	if all_regions_complete(str(region["continent"])) and not before_continent:
		var reward := CosmeticsDatabase.invasion_reward(str(region["continent"]))
		if not reward.is_empty():
			continent_reward = str(reward["id"])
			if not cosmetics_owned.has(continent_reward):
				cosmetics_owned.append(continent_reward)
	return {
		"gold": gold, "region_bonus": region_bonus, "mastery_bonus": mastery_bonus,
		"region_complete": is_region_complete(region_id), "region_mastered": is_region_mastered(region_id),
		"continent_reward": continent_reward, "is_replay": previous > 0 and stars <= previous,
	}

func invasion_progress() -> Dictionary:
	return {
		"regions": completed_invasion_regions(),
		"regions_total": InvasionDatabase.get_region_count(),
		"fronts": total_invasion_fronts(),
		"fronts_total": InvasionDatabase.get_total_fronts(),
		"stars": total_invasion_stars(),
		"stars_total": InvasionDatabase.get_total_fronts() * 3,
	}

func troop_style() -> String:
	return str(cosmetics_equipped.get("troop_style", "troop_classic"))

func base_shape() -> String:
	return str(cosmetics_equipped.get("base_shape", "base_round"))

func map_theme() -> Dictionary:
	var theme := CosmeticsDatabase.get_map_theme(cosmetics_equipped.get("map_theme", ""))
	return theme if not theme.is_empty() else CosmeticsDatabase.get_map_theme("theme_daylight")

# =========================================================================
# Estadísticas y logros (AchievementManager decide cuándo se cumplen)
# =========================================================================

func get_stat(stat: String) -> int:
	return int(stats.get(stat, 0))

func add_stat(stat: String, amount: int = 1) -> void:
	stats[stat] = get_stat(stat) + amount

## Guarda el valor sólo si supera el récord anterior
func record_stat_max(stat: String, value: int) -> void:
	stats[stat] = maxi(get_stat(stat), value)

func is_achievement_unlocked(id: String) -> bool:
	return achievements.has(id)

func is_achievement_claimed(id: String) -> bool:
	return achievements.get(id, "") == ACHIEVEMENT_CLAIMED

## Devuelve true si el logro se acaba de desbloquear
func unlock_achievement(id: String, defer_save: bool = false) -> bool:
	if achievements.has(id):
		return false
	achievements[id] = ACHIEVEMENT_UNLOCKED
	if defer_save:
		request_save()
	else:
		save_game()
	return true

## Cobra la recompensa de un logro desbloqueado; devuelve el oro concedido (0 si no procede)
func claim_achievement(id: String) -> int:
	if achievements.get(id, "") != ACHIEVEMENT_UNLOCKED:
		return 0
	achievements[id] = ACHIEVEMENT_CLAIMED
	var reward: int = AchievementDatabase.get_by_id(id).get("reward", 0)
	add_coins(reward)
	return reward

func get_claimable_achievement_count() -> int:
	return achievements.values().count(ACHIEVEMENT_UNLOCKED)

# =========================================================================
# Recompensa diaria y desafío del día
# =========================================================================

func get_daily_reward_state(day: int = DailyRewards.today()) -> Dictionary:
	return DailyRewards.evaluate(int(daily["last_claim_day"]), int(daily["streak"]), day)

## Cobra la recompensa del día; devuelve el oro concedido (0 si ya se cobró)
func claim_daily_reward(day: int = DailyRewards.today()) -> int:
	var state := get_daily_reward_state(day)
	if not state["can_claim"]:
		return 0
	daily["last_claim_day"] = day
	daily["streak"] = state["streak"]
	record_stat_max("daily_streak", state["streak"])
	add_coins(state["reward"])
	EventBus.daily_reward_claimed.emit(state["streak"], state["reward"])
	return state["reward"]

func is_daily_challenge_done(day: int = DailyRewards.today()) -> bool:
	return int(daily["challenge_day"]) >= day

## Registra la victoria en un desafío diario; devuelve el oro (completo sólo la primera vez del día)
func complete_daily_challenge(level_id: String) -> int:
	var day := DailyRewards.challenge_day(level_id)
	# A clock rollback must not make an older challenge count as today's first clear.
	var is_replay := is_daily_challenge_done(day)
	if not is_replay:
		daily["challenge_day"] = day
		add_stat("daily_challenges")
	var factor := REPLAY_GOLD_FACTOR if is_replay else 1.0
	return int(round(DailyRewards.DAILY_CHALLENGE_GOLD * factor * get_gold_multiplier()))

func has_seen_tip(tip_id: String) -> bool:
	return seen_tips.has(tip_id)

func mark_tip_seen(tip_id: String) -> void:
	if tip_id.is_empty() or tip_id.length() > MAX_TIP_ID_LEN or seen_tips.size() >= MAX_SEEN_TIPS:
		return
	if not seen_tips.has(tip_id):
		seen_tips.append(tip_id)
		save_game()

# =========================================================================
# Idioma, conquista libre, atlas de ciudades y tienda de estética
# =========================================================================

## Cambia y persiste el idioma; la interfaz decide cuándo recargarse.
func set_language(lang: String) -> void:
	var code := LanguageCatalog.normalize(lang)
	if code == "" or code == language:
		return
	language = code
	save_game()
	EventBus.settings_changed.emit()

## Registra la victoria en una región de conquista; devuelve el oro (siempre suma, sin repeticiones).
## Cerrar una expedición (su región final, con jefe) paga el doble.
func complete_conquest(index: int) -> int:
	var safe_index := maxi(0, index)
	conquest_next = mini(MAX_CONQUEST_NEXT, maxi(conquest_next, safe_index + 1))
	var finale := 2.0 if LevelGenerator.is_expedition_finale(safe_index) else 1.0
	return int(round((100 + 15 * mini(safe_index, CONQUEST_GOLD_CAP_INDEX)) * finale * get_gold_multiplier()))

## Ciudades de la colección de un continente ya en el atlas
func collection_progress(continent_id: String) -> int:
	var count := 0
	for c in LevelDatabase.collection_cities(continent_id):
		if _conquered_city_set.has(c):
			count += 1
	return count

func is_collection_complete(continent_id: String) -> bool:
	var cities := LevelDatabase.collection_cities(continent_id)
	return not cities.is_empty() and collection_progress(continent_id) == cities.size()

## Cobra el premio de una colección completa; devuelve el oro (0 si no procede)
func claim_collection(continent_id: String) -> int:
	if collections_claimed.has(continent_id) or not is_collection_complete(continent_id):
		return 0
	collections_claimed.append(continent_id)
	add_coins(COLLECTION_GOLD)
	return COLLECTION_GOLD

func claimable_collection_count() -> int:
	var count := 0
	for c in LevelDatabase.get_continents():
		if is_collection_complete(c["id"]) and not collections_claimed.has(c["id"]):
			count += 1
	return count

## Añade una ciudad real al atlas (devuelve true si era nueva)
func conquer_city(city_key: String) -> bool:
	if not GeoDatabase.has_city(city_key) or _conquered_city_set.has(city_key):
		return false
	_conquered_city_set[city_key] = true
	conquered_cities.append(city_key)
	return true

func atlas_conquered_count() -> int:
	return conquered_cities.size()

## Comprado, o ganado por rango o por conquistar su continente
func is_cosmetic_owned(id: String) -> bool:
	if cosmetics_owned.has(id):
		return true
	var item := CosmeticsDatabase.get_by_id(id)
	if item.has("rank"):
		return player_level() >= int(item["rank"])
	if item.has("invasion"):
		return all_regions_complete(str(item["invasion"]))
	return item.has("continent") and is_continent_complete(item["continent"])

## Compra un cosmético; devuelve true si se ha desbloqueado. Los premios no se venden.
func buy_cosmetic(id: String) -> bool:
	var item := CosmeticsDatabase.get_by_id(id)
	if item.is_empty() or CosmeticsDatabase.is_reward(item) or is_cosmetic_owned(id) or coins < int(item["cost"]):
		return false
	coins -= int(item["cost"])
	cosmetics_owned.append(id)
	equip_cosmetic(id)
	EventBus.coins_updated.emit(coins)
	return true

## Equipa un cosmético ya desbloqueado
func equip_cosmetic(id: String) -> bool:
	var item := CosmeticsDatabase.get_by_id(id)
	if item.is_empty() or not is_cosmetic_owned(id):
		return false
	cosmetics_equipped[item["category"]] = id
	save_game()
	EventBus.cosmetics_changed.emit()
	return true

## Android/iOS nativos y Android Chrome en la demo web (Safari en iOS no tiene API de vibración).
static func can_vibrate() -> bool:
	return OS.has_feature("mobile") or OS.has_feature("web_android")

## Vibración háptica breve en dispositivos móviles (no hace nada en escritorio)
func haptic(duration_ms: int) -> void:
	if can_vibrate():
		var effect := _haptic_parameters(duration_ms, Time.get_ticks_msec())
		if effect != Vector2.ZERO:
			Input.vibrate_handheld(int(effect.x), effect.y)

## Un pulso fuerte puede sustituir a uno corto; los repetidos no saturan el motor.
func _haptic_parameters(duration_ms: int, now_ms: int) -> Vector2:
	var intensity: float = settings["vibration_intensity"]
	if not settings["vibration"] or not application_active or intensity <= 0.0 or duration_ms <= 0:
		return Vector2.ZERO
	var duration := clampi(duration_ms, 20, 120)
	if now_ms - _last_haptic_ms < HAPTIC_INTERVAL_MS and duration <= _last_haptic_duration:
		return Vector2.ZERO
	_last_haptic_ms = now_ms
	_last_haptic_duration = duration
	return Vector2(duration, intensity)

func set_setting(key: String, value: Variant, immediate_save: bool = true) -> void:
	if not DEFAULT_SETTINGS.has(key):
		return
	if DEFAULT_SETTINGS[key] is bool:
		settings[key] = _as_bool(value)
	else:
		settings[key] = _setting_number(key, value)
	if key in ["volume", "music_volume"]:
		AudioManager.apply_volumes()
	if key in ["share_analytics", "share_crashes"]:
		var privacy_error := _write_privacy_settings()
		if privacy_error != OK:
			_set_save_status(privacy_error)
	if immediate_save:
		save_game()
	else:
		request_save()
	if key not in ["volume", "music_volume", "vibration_intensity"]:
		EventBus.settings_changed.emit()

static func _setting_number(key: String, value: Variant) -> float:
	var number := float(value) if (value is int or value is float) else float(DEFAULT_SETTINGS[key])
	if not is_finite(number):
		number = float(DEFAULT_SETTINGS[key])
	if key == "speed":
		number = clampf(number, GAME_SPEEDS[0], GAME_SPEEDS[-1])
		var closest: float = GAME_SPEEDS[0]
		for speed in GAME_SPEEDS:
			if absf(speed - number) < absf(closest - number):
				closest = speed
		return closest
	if key == "text_scale":
		return roundf(clampf(number, 0.0, 1.0) * 2.0) / 2.0
	return clampf(number, 0.0, 1.0)

func ensure_missions(day: int = DailyRewards.today()) -> void:
	# Un reloj atrasado no permite volver a cobrar los objetivos de ayer.
	if day > int(missions.get("day", -1)):
		missions = {"day": day, "progress": {}, "claimed": [], "ids": DailyMissions.for_day(day).map(func(m): return m["id"])}

func mission_definitions(day: int = DailyRewards.today()) -> Array[Dictionary]:
	if day == int(missions.get("day", -1)):
		return DailyMissions.for_ids(missions["ids"])
	return DailyMissions.for_day(day)

func advance_mission(id: String, amount: int = 1, day: int = DailyRewards.today()) -> void:
	ensure_missions(day)
	for mission in mission_definitions(int(missions["day"])):
		if mission["id"] == id:
			missions["progress"][id] = clampi(int(missions["progress"].get(id, 0)) + maxi(0, amount), 0, int(mission["goal"]))

func claim_mission(id: String, day: int = DailyRewards.today()) -> bool:
	ensure_missions(day)
	for mission in mission_definitions(int(missions["day"])):
		if mission["id"] != id or missions["claimed"].has(id) or int(missions["progress"].get(id, 0)) < int(mission["goal"]):
			continue
		missions["claimed"].append(id)
		experience += int(mission["xp"])
		add_coins(int(mission["gold"]))
		return true
	return false

## Misiones de hoy completadas y sin cobrar
func claimable_mission_count(day: int = DailyRewards.today()) -> int:
	if day != int(missions.get("day", -1)):
		return 0
	return mission_definitions(day).filter(func(m): return not missions["claimed"].has(m["id"]) \
		and int(missions["progress"].get(m["id"], 0)) >= int(m["goal"])).size()

## XP de una victoria: más por estrellas y por la medalla, poca al repetir sin mejorar
static func victory_xp(result: Dictionary) -> int:
	var stars: int = clampi(int(result.get("stars", 1)), 1, 3)
	var base := 10 if result.get("is_replay", false) else 30 + stars * 10
	return base + (20 if result.get("new_medal", false) else 0)

func record_battle_result(result: Dictionary, flawless: bool) -> void:
	var stars: int = clampi(int(result.get("stars", 1)), 1, 3)
	experience += victory_xp(result)
	advance_mission("wins")
	advance_mission("stars", stars)
	if flawless:
		advance_mission("flawless")
	if result.get("is_daily_challenge", false):
		advance_mission("daily")
		var day := DailyRewards.challenge_day(str(result["level_id"]))
		var seconds := float(result.get("time", 0.0))
		if int(daily_best.get("balance_version", 0)) != DailyRewards.BALANCE_VERSION or day > int(daily_best.get("day", -1)) or (day == int(daily_best.get("day", -1)) and (stars > int(daily_best["stars"]) or (stars == int(daily_best["stars"]) and seconds < float(daily_best["time"])))):
			result["new_record"] = true
			daily_best = {"day": day, "stars": stars, "time": seconds, "speed": result.get("speed", 1.0), "normalized": true, "balance_version": DailyRewards.BALANCE_VERSION}
	elif _is_campaign_level(result.get("level_id", "")):
		var id: String = result["level_id"]
		var seconds := float(result.get("time", INF))
		if is_finite(seconds) and seconds >= 0 and seconds < float(campaign_best.get(id, INF)):
			result["new_record"] = campaign_best.has(id)
			campaign_best[id] = seconds
	save_game()

func save_data() -> Dictionary:
	return {
		"version": SAVE_VERSION,
		"coins": coins,
		"upgrades": upgrades,
		"completed_levels": completed_levels,
		"unlocked_levels": unlocked_levels,
		"current_continent": current_continent,
		"current_level_id": current_level_id,
		"sound_muted": sound_muted,
		"music_muted": music_muted,
		"seen_tips": seen_tips,
		"stats": stats,
		"achievements": achievements,
		"daily": daily,
		"language": language,
		"has_started": has_started,
		"conquest_next": conquest_next,
		"conquered_cities": conquered_cities,
		"cosmetics_owned": cosmetics_owned,
		"cosmetics_equipped": cosmetics_equipped,
		"settings": settings, "experience": experience, "missions": missions, "daily_best": daily_best,
		"medals": medals, "collections_claimed": collections_claimed,
		"campaign_best": campaign_best,
		"defeat_rewards": defeat_rewards,
		"invasion_stars": invasion_stars, "invasion_rewards": invasion_rewards,
		"ascension_stars": ascension_stars,
	}

## Explicit batches only span a synchronous action, never a frame or a UI gesture.
func begin_save_batch() -> void:
	_save_batch_depth += 1

func end_save_batch() -> Error:
	assert(_save_batch_depth > 0)
	if _save_batch_depth <= 0:
		push_error("end_save_batch called without matching begin_save_batch")
		return OK
	_save_batch_depth -= 1
	if _save_batch_depth == 0 and _save_requested:
		_save_requested = false
		return save_game()
	return OK

## Slider events can share a write; lifecycle/manual saves still flush immediately.
func request_save() -> void:
	if _save_timer == null:
		_save_timer = Timer.new()
		_save_timer.one_shot = true
		_save_timer.ignore_time_scale = true
		_save_timer.process_mode = Node.PROCESS_MODE_ALWAYS
		_save_timer.timeout.connect(_flush_save_request)
		add_child(_save_timer)
	_save_scheduled = true
	_save_timer.start(SAVE_DELAY)

func _flush_save_request() -> void:
	if _save_scheduled:
		save_game()

func save_game() -> Error:
	var error := _save_game_files()
	if error == OK and _privacy_dirty:
		var privacy_error := _write_privacy_settings()
		if privacy_error != OK:
			return _set_save_status(privacy_error)
	return error

func _save_game_files() -> Error:
	_save_scheduled = false
	if _save_timer:
		_save_timer.stop()
	if _save_blocked:
		return _set_save_status(ERR_UNAVAILABLE)
	if _save_batch_depth > 0:
		_save_requested = true
		return OK
	var text := JSON.stringify(save_data())
	if FileAccess.file_exists(save_path):
		var disk_text := FileAccess.get_file_as_string(save_path)
		if _last_saved_path == save_path and not _last_saved_text.is_empty() and disk_text == _last_saved_text:
			if disk_text == text:
				return _set_save_status(OK)
			var error := _write_save_text(save_path + ".previous", disk_text)
			if error != OK:
				return _set_save_status(error)
		else:
			var previous := _read_save(save_path)
			if previous["error"] == ERR_UNAVAILABLE:
				return _set_save_status(ERR_UNAVAILABLE)
			if previous["error"] == OK:
				# Compare the serialized bytes: parsing JSON turns integers into floats.
				if previous["text"] == text:
					_last_saved_text = text
					_last_saved_path = save_path
					return _set_save_status(OK)
				var error := _write_save_text(save_path + ".previous", previous["text"])
				if error != OK:
					return _set_save_status(error)
			elif previous["error"] in [ERR_PARSE_ERROR, ERR_INVALID_DATA]:
				# Preserve mid-session corrupted file without permanently blocking future saves.
				var corrupt_path := save_path + ".corrupt"
				if FileAccess.file_exists(corrupt_path):
					corrupt_path += ".%d" % Time.get_ticks_usec()
				var rename_err := DirAccess.rename_absolute(save_path, corrupt_path)
				if rename_err != OK:
					return _set_save_status(rename_err)
			else:
				return _set_save_status(previous["error"])
	var write_err := _write_save_text(save_path, text)
	if write_err == OK:
		_last_saved_text = text
		_last_saved_path = save_path
	return _set_save_status(write_err)

func _set_save_status(error: Error) -> Error:
	if save_error != error:
		save_error = error
		save_status_changed.emit()
	return error

## Privacy choices live beside the save so an older `.previous` copy cannot undo them.
func privacy_path() -> String:
	return save_path + ".privacy.json"

func _write_privacy_settings() -> Error:
	var error := _write_save_text(privacy_path(), JSON.stringify({
		"share_analytics": bool(settings["share_analytics"]),
		"share_crashes": bool(settings["share_crashes"]),
	}))
	_privacy_dirty = error != OK # Se reintenta en el siguiente guardado.
	return error

func _load_privacy_settings() -> void:
	var file := FileAccess.open(privacy_path(), FileAccess.READ)
	if not file:
		return
	if file.get_length() > 4096:
		return
	var json := JSON.new()
	if json.parse(file.get_as_text()) != OK or not json.data is Dictionary:
		return
	var saved: Dictionary = json.data
	for key in ["share_analytics", "share_crashes"]:
		# Si las dos copias discrepan (p. ej. falló una escritura), gana la opción más privada.
		if saved.get(key) is bool:
			settings[key] = settings[key] and saved[key]

## La carga local acepta campos antiguos; la importación exige además la estructura del juego.
func _read_save(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if not file:
		return {"error": FileAccess.get_open_error()}
	if file.get_length() > MAX_SAVE_BYTES:
		return {"error": ERR_INVALID_DATA}
	var json := JSON.new()
	var text := file.get_as_text()
	if json.parse(text) != OK or not json.data is Dictionary:
		return {"error": ERR_PARSE_ERROR}
	if json.data.has("version"):
		var version: Variant = json.data["version"]
		if not (version is int or version is float) or not is_finite(float(version)) or float(version) < 0.0 or float(version) != floorf(float(version)):
			return {"error": ERR_INVALID_DATA}
		if float(version) > SAVE_VERSION:
			return {"error": ERR_UNAVAILABLE}
	return {"error": OK, "data": json.data, "text": text}

## También utilizado por la copia manual; nunca truncar el archivo de destino.
func write_save(path: String, data: Dictionary) -> Error:
	return _write_save_text(path, JSON.stringify(data))

func _write_save_text(path: String, text: String) -> Error:
	# Escritura atómica: un cierre inesperado a mitad de escritura no corrompe la partida
	var tmp_path = path + ".tmp"
	var file = FileAccess.open(tmp_path, FileAccess.WRITE)
	if not file:
		return FileAccess.get_open_error()
	file.store_string(text)
	file.flush()
	var error := file.get_error()
	file.close()
	if error != OK:
		DirAccess.remove_absolute(tmp_path)
		return error
	var rename_err := DirAccess.rename_absolute(tmp_path, path)
	if rename_err != OK:
		DirAccess.remove_absolute(tmp_path)
	return rename_err

func import_save(path: String) -> Error:
	if _save_blocked:
		return ERR_UNAVAILABLE
	var loaded := _read_save(path)
	if loaded["error"] != OK:
		return ERR_INVALID_DATA
	var data: Dictionary = loaded["data"]
	if not data.get("upgrades") is Dictionary or not data.get("completed_levels") is Dictionary:
		return ERR_INVALID_DATA
	var error := write_save(save_path + ".backup", save_data())
	if error != OK:
		return error
	var previous := save_data().duplicate(true)
	var share_analytics: bool = settings["share_analytics"]
	var share_crashes: bool = settings["share_crashes"]
	_apply_save(data)
	settings["share_analytics"] = share_analytics
	settings["share_crashes"] = share_crashes
	error = save_game()
	if error != OK:
		_apply_save(previous)
		return error
	var privacy_error := _write_privacy_settings()
	if privacy_error != OK:
		_set_save_status(privacy_error)
	AudioManager.apply_volumes()
	EventBus.settings_changed.emit()
	EventBus.save_replaced.emit()
	return OK

func load_game() -> Error:
	_save_blocked = false
	save_recovered = false
	_last_saved_text = ""
	_last_saved_path = ""
	var loaded := _read_save(save_path)
	if loaded["error"] == OK:
		_apply_save(loaded["data"])
		_load_privacy_settings()
		_last_saved_text = loaded["text"]
		_last_saved_path = save_path
		return _set_save_status(OK)
	if loaded["error"] == ERR_UNAVAILABLE:
		_save_blocked = true # Una versión antigua nunca sobrescribe una partida más nueva.
		return _set_save_status(ERR_UNAVAILABLE)
	if loaded["error"] in [ERR_PARSE_ERROR, ERR_INVALID_DATA]:
		var corrupt_path := save_path + ".corrupt"
		if FileAccess.file_exists(corrupt_path):
			corrupt_path += ".%d" % Time.get_ticks_usec()
		var error := DirAccess.rename_absolute(save_path, corrupt_path)
		if error != OK:
			return _set_save_status(error)
	elif loaded["error"] != ERR_FILE_NOT_FOUND:
		return _set_save_status(loaded["error"])
	var previous := _read_save(save_path + ".previous")
	if previous["error"] == OK:
		_apply_save(previous["data"])
		_load_privacy_settings()
		save_recovered = true
		var recovered_text := JSON.stringify(save_data())
		var error := _write_save_text(save_path, recovered_text)
		if error == OK:
			_last_saved_text = recovered_text
			_last_saved_path = save_path
		save_error = error
		save_status_changed.emit()
		return error
	if previous["error"] == ERR_UNAVAILABLE:
		_save_blocked = true
		return _set_save_status(ERR_UNAVAILABLE)
	if loaded["error"] == ERR_FILE_NOT_FOUND:
		return _set_save_status(OK if previous["error"] == ERR_FILE_NOT_FOUND else previous["error"])
	return _set_save_status(loaded["error"])

func reset_save() -> Error:
	if _save_blocked:
		return ERR_UNAVAILABLE
	var previous := save_data().duplicate(true)
	var current_language := language
	var current_settings: Dictionary = settings.duplicate(true)
	var current_sound_muted := sound_muted
	var current_music_muted := music_muted
	_apply_save({})
	language = current_language # Reiniciar el progreso no cambia las preferencias.
	settings = current_settings
	sound_muted = current_sound_muted
	music_muted = current_music_muted
	AudioManager.apply_volumes()
	var error := save_game()
	if error != OK:
		_apply_save(previous)
		AudioManager.apply_volumes()
		return error
	var privacy_error := _write_privacy_settings()
	if privacy_error != OK:
		_set_save_status(privacy_error)
	special_level_id = ""
	normalized_battle = false
	save_recovered = false
	# Tras reiniciar, la recuperación tampoco debe resucitar el progreso borrado.
	var stale := save_path + ".previous"
	if FileAccess.file_exists(stale) and DirAccess.remove_absolute(stale) != OK:
		# Si no se puede borrar, se sobrescribe con el estado nuevo; si tampoco, se avisa.
		var cleanup_error := _write_save_text(stale, JSON.stringify(save_data()))
		if cleanup_error != OK:
			_set_save_status(cleanup_error)
			return cleanup_error
	EventBus.settings_changed.emit()
	EventBus.save_replaced.emit()
	return OK

## Aplica un guardado validando cada campo: lo que falta o no es válido toma su valor inicial.
## Con un diccionario vacío deja la partida nueva.
func _apply_save(data: Dictionary) -> void:
	_save_scheduled = false
	if _save_timer:
		_save_timer.stop()
	special_level_id = ""
	battle_level_id = ""
	normalized_battle = false
	settings = DEFAULT_SETTINGS.duplicate()
	var saved_settings := _as_dict(data.get("settings"))
	for key in settings:
		if saved_settings.has(key):
			if settings[key] is bool:
				settings[key] = _as_bool(saved_settings[key])
			else:
				settings[key] = _setting_number(key, saved_settings[key])
	experience = clampi(_as_int(data.get("experience"), 0), 0, MAX_EXPERIENCE)
	var saved_missions := _as_dict(data.get("missions"))
	var mission_day := _as_int(saved_missions.get("day"), -1)
	var definitions := DailyMissions.for_ids(_as_array(saved_missions.get("ids")))
	if definitions.size() != 3:
		definitions = DailyMissions.for_day(mission_day, not data.is_empty() and _as_int(data.get("version"), 0) < 5)
	missions = {"day": mission_day, "progress": {}, "claimed": [], "ids": definitions.map(func(m): return m["id"])}
	var progress := _as_dict(saved_missions.get("progress"))
	for mission in definitions:
		var id: String = mission["id"]
		missions["progress"][id] = clampi(_as_int(progress.get(id), 0), 0, int(mission["goal"]))
		if _as_array(saved_missions.get("claimed")).has(id):
			missions["claimed"].append(id)
	daily_best = {}
	var best := _as_dict(data.get("daily_best"))
	if best.get("normalized", false) == true and (best.get("time") is float or best.get("time") is int):
		var seconds := float(best["time"])
		if is_finite(seconds) and seconds >= 0 and _as_int(best.get("day"), -1) >= 0:
			daily_best = {"day": int(best["day"]), "stars": clampi(_as_int(best.get("stars"), 1), 1, 3), "time": seconds, "speed": _setting_number("speed", best.get("speed", 1.0)), "normalized": true, "balance_version": maxi(1, _as_int(best.get("balance_version"), 1))}
	campaign_best = {}
	var times := _as_dict(data.get("campaign_best"))
	for id in times:
		var seconds = times[id]
		if _is_campaign_level(id) and (seconds is float or seconds is int) and is_finite(float(seconds)) and seconds >= 0:
			campaign_best[id] = float(seconds)
	coins = clampi(_as_int(data.get("coins"), DEFAULT_COINS), 0, MAX_COINS)
	var saved_upgrades := _as_dict(data.get("upgrades"))
	upgrades = {}
	for key in UPGRADES:
		upgrades[key] = clampi(_as_int(saved_upgrades.get(key), 0), 0, MAX_UPGRADE_LEVEL)
	completed_levels = {}
	var saved_levels := _as_dict(data.get("completed_levels"))
	for key in saved_levels:
		var stars := _as_int(saved_levels[key], 0)
		if stars > 0 and _is_campaign_level(key):
			completed_levels[key] = mini(stars, 3)
	defeat_rewards = {}
	var saved_defeats := _as_dict(data.get("defeat_rewards"))
	for id in saved_defeats:
		if _is_campaign_level(id):
			defeat_rewards[id] = clampi(_as_int(saved_defeats[id], 0), 0, MAX_DEFEAT_REWARDS)
	invasion_stars = {}
	var saved_invasions := _as_dict(data.get("invasion_stars"))
	for id in saved_invasions:
		var stars := _as_int(saved_invasions[id], 0)
		if stars > 0 and InvasionDatabase.is_invasion(id):
			invasion_stars[id] = mini(stars, 3)
	ascension_stars = {}
	var saved_ascension := _as_dict(data.get("ascension_stars"))
	for id in saved_ascension:
		var stars := _as_int(saved_ascension[id], 0)
		if stars > 0 and Ascension.is_ascension(id):
			ascension_stars[id] = mini(stars, 3)
	invasion_rewards.clear()
	for id in _as_array(data.get("invasion_rewards")):
		if id is String and not InvasionDatabase.get_region(id).is_empty() and not invasion_rewards.has(id):
			invasion_rewards.append(id)
	unlocked_levels = [FIRST_LEVEL_ID]
	for l in _as_array(data.get("unlocked_levels")):
		if _is_campaign_level(l) and not unlocked_levels.has(l):
			unlocked_levels.append(l)
	seen_tips.clear()
	for t in _as_array(data.get("seen_tips")):
		if t is String and not t.is_empty() and t.length() <= MAX_TIP_ID_LEN and not seen_tips.has(t):
			seen_tips.append(t)
			if seen_tips.size() >= MAX_SEEN_TIPS:
				break
	current_level_id = str(data.get("current_level_id", ""))
	if not _is_campaign_level(current_level_id):
		current_level_id = FIRST_LEVEL_ID
	current_continent = str(data.get("current_continent", ""))
	if not LevelDatabase.get_continents().any(func(c): return c["id"] == current_continent):
		current_continent = LevelDatabase.get_continent_of(current_level_id)
	sound_muted = _as_bool(data.get("sound_muted"))
	music_muted = _as_bool(data.get("music_muted"))
	stats = {}
	var saved_stats := _as_dict(data.get("stats"))
	for key in saved_stats:
		if key is String and not key.is_empty() and key.length() <= 64 and stats.size() < 128:
			stats[key] = clampi(_as_int(saved_stats[key], 0), 0, MAX_STAT_VALUE)
	achievements = {}
	var saved_achievements := _as_dict(data.get("achievements"))
	for key in saved_achievements:
		if key is String and not AchievementDatabase.get_by_id(key).is_empty() and saved_achievements[key] in [ACHIEVEMENT_UNLOCKED, ACHIEVEMENT_CLAIMED]:
			achievements[key] = saved_achievements[key]
	var saved_daily := _as_dict(data.get("daily"))
	daily = {
		"last_claim_day": maxi(-1, _as_int(saved_daily.get("last_claim_day"), -1)),
		"streak": clampi(_as_int(saved_daily.get("streak"), 0), 0, MAX_CONQUEST_NEXT),
		"challenge_day": maxi(-1, _as_int(saved_daily.get("challenge_day"), -1)),
	}
	var lang := LanguageCatalog.normalize(str(data.get("language", "")))
	if lang == "":
		# New installs and saves without a valid language follow the device.
		lang = LanguageCatalog.preferred_from_system()
	language = lang
	has_started = _as_bool(data.get("has_started"))
	conquest_next = clampi(_as_int(data.get("conquest_next"), 0), 0, MAX_CONQUEST_NEXT)
	var saved_cities := {}
	for c in _as_array(data.get("conquered_cities")):
		if c is String and GeoDatabase.has_city(c):
			saved_cities[c] = true
	_conquered_city_set = saved_cities
	conquered_cities.assign(saved_cities.keys())
	cosmetics_owned.clear()
	for c in _as_array(data.get("cosmetics_owned")):
		if c is String and not CosmeticsDatabase.get_by_id(c).is_empty() and not cosmetics_owned.has(c):
			cosmetics_owned.append(c)
	for free_id in DEFAULT_COSMETICS_EQUIPPED.values():
		if not cosmetics_owned.has(free_id):
			cosmetics_owned.append(free_id)
	# Los premios de invasión se guardan también en la lista: añadir regiones en el futuro
	# no debe quitarle a nadie un color que ya había ganado.
	for continent in LevelDatabase.get_continents():
		if all_regions_complete(continent["id"]):
			var invasion_reward := CosmeticsDatabase.invasion_reward(continent["id"])
			if not invasion_reward.is_empty() and not cosmetics_owned.has(invasion_reward["id"]):
				cosmetics_owned.append(invasion_reward["id"])
	medals.clear()
	for id in _as_array(data.get("medals")):
		if _is_campaign_level(id) and completed_levels.has(id) and not medals.has(id):
			medals.append(id)
	collections_claimed.clear()
	for id in _as_array(data.get("collections_claimed")):
		if id is String and is_collection_complete(id) and not collections_claimed.has(id):
			collections_claimed.append(id)
	cosmetics_equipped = DEFAULT_COSMETICS_EQUIPPED.duplicate()
	var saved_cosmetics := _as_dict(data.get("cosmetics_equipped"))
	for key in saved_cosmetics:
		var item := CosmeticsDatabase.get_by_id(str(saved_cosmetics[key]))
		if not item.is_empty() and item["category"] == key and is_cosmetic_owned(item["id"]):
			cosmetics_equipped[key] = item["id"]

static func _is_campaign_level(level_id: Variant) -> bool:
	return level_id is String and LevelDatabase.mode_of(level_id) == "campaign" \
		and not LevelDatabase.get_level_definition(level_id).is_empty()

## JSON devuelve los números como float y un guardado dañado puede traer cualquier tipo
static func _as_int(value: Variant, default: int) -> int:
	return int(value) if (value is int or value is float) and is_finite(float(value)) else default

static func _as_bool(value: Variant) -> bool:
	return value is bool and value

static func _as_dict(value: Variant) -> Dictionary:
	return value if value is Dictionary else {}

static func _as_array(value: Variant) -> Array:
	return value if value is Array else []
