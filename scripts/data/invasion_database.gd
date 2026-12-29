extends RefCounted
class_name InvasionDatabase

## Invasiones: operaciones regionales de tres frentes sobre ciudades reales.
## Cada región es una entrada de datos; los niveles se generan de forma determinista y
## se cachean en LevelDatabase. La campaña de 30 niveles no se toca.

const PREFIX := "inv_"
const FRONTS := 3
const REGION_COMPLETION_GOLD := 250
const REGION_MASTERY_GOLD := 150

## Regiones de la primera temporada; "cities" está ordenada por importancia.
const SEASON_ONE: Array[Dictionary] = [
	{
		"id": "iberia", "continent": "europe", "tier": 1, "rule": "capital",
		"capital": "madrid",
		"cities": ["madrid", "barcelona", "lisbon", "seville", "bilbao", "valencia_esp", "vigo", "cordoba_esp"]
	},
	{
		"id": "british_isles", "continent": "europe", "tier": 1, "rule": "sea_lanes",
		"capital": "london",
		"cities": ["london", "birmingham", "manchester", "glasgow", "dublin", "belfast"]
	},
	{
		"id": "france_benelux", "continent": "europe", "tier": 2, "rule": "factory",
		"capital": "paris",
		"cities": ["paris", "brussels", "lyon", "the_hague", "marseille", "amsterdam", "bordeaux", "le_havre"]
	},
	{
		"id": "italy", "continent": "europe", "tier": 2, "rule": "capital",
		"capital": "rome",
		"cities": ["rome", "milan", "naples", "florence", "palermo", "catania", "venice", "valletta"]
	},
	{
		"id": "scandinavia", "continent": "europe", "tier": 2, "rule": "sea_lanes",
		"capital": "stockholm",
		"cities": ["stockholm", "helsinki", "kobenhavn", "oslo", "malmo", "tampere", "bergen", "reykjavik"]
	},
	{
		"id": "balkans", "continent": "europe", "tier": 2, "rule": "fortress",
		"capital": "athens",
		"cities": ["athens", "bucharest", "sofia", "belgrade", "tirana", "thessaloniki", "zagreb", "sarajevo"]
	},
	{
		"id": "central_europe", "continent": "europe", "tier": 2, "rule": "factory",
		"capital": "berlin",
		"cities": ["berlin", "frankfurt", "vienna", "hamburg", "budapest", "munich", "geneva", "prague"]
	},
	{
		"id": "eastern_europe", "continent": "europe", "tier": 3, "rule": "fortress",
		"capital": "moscow",
		"cities": ["moscow", "st_petersburg", "kiev", "minsk", "warsaw", "kharkiv", "nizhny_novgorod", "samara"]
	},
	{
		"id": "us_east", "continent": "north_america", "tier": 2, "rule": "capital",
		"capital": "washington_d_c",
		"cities": ["new_york", "chicago", "miami", "philadelphia", "atlanta", "boston", "washington_d_c", "detroit"]
	},
	{
		"id": "us_south", "continent": "north_america", "tier": 2, "rule": "factory",
		"capital": "atlanta",
		"cities": ["dallas", "houston", "san_antonio", "ft_worth", "austin", "memphis", "new_orleans", "atlanta"]
	},
	{
		"id": "us_west", "continent": "north_america", "tier": 3, "rule": "fortress",
		"capital": "los_angeles",
		"cities": ["los_angeles", "phoenix", "san_francisco", "seattle", "san_diego", "denver", "portland", "las_vegas"]
	},
	{
		"id": "canada_east", "continent": "north_america", "tier": 2, "rule": "capital",
		"capital": "ottawa",
		"cities": ["toronto", "montreal", "ottawa", "winnipeg", "quebec", "halifax", "st_john_s", "thunder_bay"]
	},
	{
		"id": "canada_west", "continent": "north_america", "tier": 3, "rule": "sea_lanes",
		"capital": "vancouver",
		"cities": ["vancouver", "calgary", "edmonton", "victoria", "saskatoon", "regina", "whitehorse", "fort_mcmurray"]
	},
	{
		"id": "mexico", "continent": "north_america", "tier": 3, "rule": "fortress",
		"capital": "mexico_city",
		"cities": ["mexico_city", "guadalajara", "monterrey", "puebla", "tijuana", "leon", "torreon", "san_luis_potosi"]
	},
	{
		"id": "central_america_caribbean", "continent": "north_america", "tier": 2, "rule": "sea_lanes",
		"capital": "guatemala",
		"cities": ["guatemala", "havana", "santo_domingo", "port_au_prince", "san_juan", "san_salvador", "san_jose_cri", "panama_city"]
	},
	{
		"id": "brazil_coast", "continent": "south_america", "tier": 3, "rule": "capital",
		"capital": "brasilia",
		"cities": ["sao_paulo", "rio_de_janeiro", "belo_horizonte", "brasilia", "recife", "fortaleza", "salvador", "curitiba"]
	},
	{
		"id": "amazon", "continent": "south_america", "tier": 3, "rule": "jungle",
		"capital": "manaus",
		"cities": ["manaus", "belem", "porto_velho", "rio_branco", "macapa", "boa_vista", "santarem", "maraba"]
	},
	{
		"id": "andes", "continent": "south_america", "tier": 3, "rule": "fortress",
		"capital": "lima",
		"cities": ["lima", "bogota", "medellin", "caracas", "guayaquil", "cali", "santa_cruz", "maracaibo"]
	},
	{
		"id": "southern_cone", "continent": "south_america", "tier": 3, "rule": "factory",
		"capital": "buenos_aires",
		"cities": ["buenos_aires", "santiago", "asuncion", "montevideo", "cordoba", "rosario", "mendoza", "concepcion"]
	},
	{
		"id": "maghreb", "continent": "africa", "tier": 2, "rule": "oasis",
		"capital": "algiers",
		"cities": ["algiers", "casablanca", "tunis", "tripoli", "rabat", "banghazi", "fez", "marrakesh"]
	},
	{
		"id": "nile", "continent": "africa", "tier": 3, "rule": "factory",
		"capital": "cairo",
		"cities": ["cairo", "khartoum", "alexandria", "omdurman", "bur_said", "luxor", "suez", "port_sudan"]
	},
	{
		"id": "west_africa", "continent": "africa", "tier": 3, "rule": "capital",
		"capital": "lagos",
		"cities": ["lagos", "abidjan", "kano", "ibadan", "dakar", "accra", "abuja", "bamako"]
	},
	{
		"id": "central_africa", "continent": "africa", "tier": 4, "rule": "jungle",
		"capital": "kinshasa",
		"cities": ["kinshasa", "luanda", "douala", "yaounde", "brazzaville", "lubumbashi", "mbuji_mayi", "huambo"]
	},
	{
		"id": "east_africa", "continent": "africa", "tier": 4, "rule": "fortress",
		"capital": "nairobi",
		"cities": ["addis_ababa", "nairobi", "dar_es_salaam", "kampala", "mogadishu", "djibouti", "mombasa", "kigali"]
	},
	{
		"id": "southern_africa", "continent": "africa", "tier": 4, "rule": "factory",
		"capital": "cape_town",
		"cities": ["johannesburg", "cape_town", "durban", "antananarivo", "harare", "maputo", "pretoria", "lusaka"]
	},
	{
		"id": "middle_east", "continent": "asia", "tier": 4, "rule": "fortress",
		"capital": "riyadh",
		"cities": ["istanbul", "tehran", "baghdad", "riyadh", "ankara", "tel_aviv_yafo", "jeddah", "aleppo"]
	},
	{
		"id": "south_asia", "continent": "asia", "tier": 4, "rule": "capital",
		"capital": "new_delhi",
		"cities": ["mumbai", "new_delhi", "kolkata", "dhaka", "karachi", "chennai", "bengaluru", "lahore"]
	},
	{
		"id": "china", "continent": "asia", "tier": 4, "rule": "factory",
		"capital": "beijing",
		"cities": ["shanghai", "beijing", "guangzhou", "shenzhen", "wuhan", "hong_kong", "tianjin", "taipei"]
	},
	{
		"id": "japan_korea", "continent": "asia", "tier": 4, "rule": "sea_lanes",
		"capital": "tokyo",
		"cities": ["tokyo", "osaka", "seoul", "busan", "pyongyang", "nagoya", "fukuoka", "incheon"]
	},
	{
		"id": "southeast_asia", "continent": "asia", "tier": 4, "rule": "sea_lanes",
		"capital": "bangkok",
		"cities": ["manila", "jakarta", "bangkok", "ho_chi_minh_city", "singapore", "hanoi", "rangoon", "surabaya"]
	},
	{
		"id": "central_asia", "continent": "asia", "tier": 4, "rule": "fortress",
		"capital": "tashkent",
		"cities": ["tashkent", "baku", "almaty", "yerevan", "tbilisi", "dushanbe", "ulaanbaatar", "bishkek"]
	},
	{
		"id": "siberia", "continent": "asia", "tier": 4, "rule": "fortress",
		"capital": "novosibirsk",
		"cities": ["novosibirsk", "yekaterinburg", "omsk", "chelyabinsk", "krasnoyarsk", "barnaul", "vladivostok", "irkutsk"]
	},
	{
		"id": "australia_east", "continent": "oceania", "tier": 4, "rule": "factory",
		"capital": "canberra",
		"cities": ["sydney", "melbourne", "brisbane", "adelaide", "newcastle", "gold_coast", "canberra", "cairns"]
	},
	{
		"id": "australia_west", "continent": "oceania", "tier": 4, "rule": "fortress",
		"capital": "perth",
		"cities": ["perth", "darwin", "alice_springs", "port_hedland", "geraldton", "albany", "karratha", "broome"]
	},
	{
		"id": "new_zealand", "continent": "oceania", "tier": 5, "rule": "sea_lanes",
		"capital": "wellington",
		"cities": ["auckland", "wellington", "manukau", "christchurch", "hamilton", "dunedin", "napier", "blenheim"]
	},
	{
		"id": "pacific", "continent": "oceania", "tier": 5, "rule": "sea_lanes",
		"capital": "suva",
		"cities": ["port_moresby", "suva", "papeete", "lae", "honiara", "apia", "mt_hagen", "port_vila"]
	}
]

## Segunda temporada: frentes por país, agrupados por cercanía alrededor de la ciudad más poblada
## que no usa la primera. Más difíciles (nivel 6-9); sus nombres salen de esa ciudad capital.
const SEASON_TWO: Array[Dictionary] = [
	{
		"id": "russia_volga", "continent": "europe", "tier": 6, "rule": "capital", "season": 2,
		"capital": "kazan",
		"cities": ["kazan", "ulyanovsk", "kirov", "penza", "ufa", "perm", "saratov", "orenburg"]
	},
	{
		"id": "russia_south", "continent": "europe", "tier": 7, "rule": "fortress", "season": 2,
		"capital": "rostov",
		"cities": ["rostov", "krasnodar", "stavropol", "volgograd", "sochi", "voronezh", "naltchik", "sevastapol"]
	},
	{
		"id": "usa_midwest", "continent": "north_america", "tier": 6, "rule": "factory", "season": 2,
		"capital": "minneapolis",
		"cities": ["minneapolis", "st_paul", "sioux_falls", "fargo", "des_moines", "international_falls", "omaha", "milwaukee"]
	},
	{
		"id": "usa_southeast", "continent": "north_america", "tier": 7, "rule": "capital", "season": 2,
		"capital": "tampa",
		"cities": ["tampa", "orlando", "jacksonville", "tallahassee", "savannah", "montgomery", "columbia", "wilmington"]
	},
	{
		"id": "mexico_pacific", "continent": "north_america", "tier": 8, "rule": "fortress", "season": 2,
		"capital": "merida",
		"cities": ["merida", "campeche", "cancun", "tuxtla_gutierrez", "veracruz", "oaxaca", "tampico", "matamoros"]
	},
	{
		"id": "canada_north", "continent": "north_america", "tier": 9, "rule": "sea_lanes", "season": 2,
		"capital": "north_bay",
		"cities": ["north_bay", "timmins", "kuujjuarapik", "labrador_city", "fort_severn", "charlottetown", "sydney_can", "kuujjuaq"]
	},
	{
		"id": "brazil_south", "continent": "south_america", "tier": 6, "rule": "capital", "season": 2,
		"capital": "porto_alegre",
		"cities": ["porto_alegre", "caxias_do_sul", "pelotas", "florianopolis", "ponta_grossa", "sorocaba", "campinas", "ribeirao_preto"]
	},
	{
		"id": "peru", "continent": "south_america", "tier": 7, "rule": "fortress", "season": 2,
		"capital": "arequipa",
		"cities": ["arequipa", "tacna", "cusco", "ica", "huancayo", "pucallpa", "chimbote", "trujillo"]
	},
	{
		"id": "argentina", "continent": "south_america", "tier": 8, "rule": "factory", "season": 2,
		"capital": "tucuman",
		"cities": ["tucuman", "salta", "san_juan_arg", "santa_fe", "formosa", "posadas", "santa_rosa", "bahia_blanca"]
	},
	{
		"id": "chile", "continent": "south_america", "tier": 9, "rule": "sea_lanes", "season": 2,
		"capital": "valparaiso",
		"cities": ["valparaiso", "la_serena", "los_angeles_chl", "copiapo", "valdivia", "puerto_montt", "antofagasta", "coihaique"]
	},
	{
		"id": "nigeria", "continent": "africa", "tier": 6, "rule": "capital", "season": 2,
		"capital": "kaduna",
		"cities": ["kaduna", "makurdi", "sokoto", "ogbomosho", "enugu", "benin_city", "warri", "port_harcourt"]
	},
	{
		"id": "dr_congo", "continent": "africa", "tier": 7, "rule": "jungle", "season": 2,
		"capital": "kananga",
		"cities": ["kananga", "kikwit", "kasongo", "bandundu", "kolwezi", "kalemie", "kisangani", "mbandaka"]
	},
	{
		"id": "south_africa", "continent": "africa", "tier": 8, "rule": "fortress", "season": 2,
		"capital": "port_elizabeth",
		"cities": ["port_elizabeth", "east_london", "middelburg", "george", "bloemfontein", "worcester", "welkom", "upington"]
	},
	{
		"id": "india_deccan", "continent": "asia", "tier": 6, "rule": "capital", "season": 2,
		"capital": "delhi",
		"cities": ["delhi", "ghaziabad", "faridabad", "meerut", "aligarh", "saharanpur", "moradabad", "agra"]
	},
	{
		"id": "india_gangetic", "continent": "asia", "tier": 7, "rule": "factory", "season": 2,
		"capital": "hyderabad",
		"cities": ["hyderabad", "kalaburagi", "nanded", "amaravati", "vijayawada", "sholapur", "akola", "hubballi"]
	},
	{
		"id": "china_interior", "continent": "asia", "tier": 8, "rule": "fortress", "season": 2,
		"capital": "chongqing",
		"cities": ["chongqing", "nanchong", "neijiang", "chengdu", "mianyang", "guiyang", "liupanshui", "ankang"]
	},
	{
		"id": "china_coast", "continent": "asia", "tier": 9, "rule": "factory", "season": 2,
		"capital": "shenyeng",
		"cities": ["shenyeng", "anshan", "tongliao", "jinxi", "changchun", "jilin", "dalian", "chifeng"]
	},
	{
		"id": "indonesia", "continent": "asia", "tier": 9, "rule": "jungle", "season": 2,
		"capital": "bandung",
		"cities": ["bandung", "bandar_lampung", "semarang", "surakarta", "tanjungpandan", "palembang", "malang", "bandjarmasin"]
	},
	{
		"id": "japan_islands", "continent": "asia", "tier": 9, "rule": "sea_lanes", "season": 2,
		"capital": "sapporo",
		"cities": ["sapporo", "hakodate", "kushiro", "sakata", "sendai", "nagano", "kyoto", "hiroshima"]
	},
	{
		"id": "iran", "continent": "asia", "tier": 9, "rule": "oasis", "season": 2,
		"capital": "mashhad",
		"cities": ["mashhad", "yazd", "isfahan", "shiraz", "hamadan", "bandar_e_abbas", "ahvaz", "tabriz"]
	},
	{
		"id": "kazakhstan", "continent": "asia", "tier": 9, "rule": "fortress", "season": 2,
		"capital": "shymkent",
		"cities": ["shymkent", "taraz", "qyzylorda", "qaraghandy", "astana", "ekibastuz", "semey", "pavlodar"]
	},
	{
		"id": "australia_outback", "continent": "oceania", "tier": 6, "rule": "oasis", "season": 2,
		"capital": "townsville",
		"cities": ["townsville", "rockhampton", "mount_isa", "windorah", "armidale", "dubbo", "broken_hill", "orange"]
	},
	{
		"id": "australia_coast", "continent": "oceania", "tier": 7, "rule": "sea_lanes", "season": 2,
		"capital": "bendigo",
		"cities": ["bendigo", "wangaratta", "portland_aus", "griffith", "devonport", "hobart", "whyalla", "port_lincoln"]
	},
]

const REGIONS: Array[Dictionary] = SEASON_ONE + SEASON_TWO

static var _by_id: Dictionary = {}
static var _definitions: Dictionary = {}

static func _ensure_index() -> void:
	if not _by_id.is_empty():
		return
	for region in REGIONS:
		_by_id[region["id"]] = region

static func get_regions() -> Array[Dictionary]:
	return REGIONS

static func get_region(region_id: String) -> Dictionary:
	_ensure_index()
	return _by_id.get(region_id, {})

static func get_region_count() -> int:
	return REGIONS.size()

static func get_total_fronts() -> int:
	return REGIONS.size() * FRONTS

static func get_regions_by_continent(continent_id: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for region in REGIONS:
		if region["continent"] == continent_id:
			result.append(region)
	return result

static func region_name(region: Dictionary) -> String:
	if region.get("season", 1) > 1:
		return LocaleStrings.text("invregion_country_name") % GeoDatabase.city_name(GeoDatabase.get_city(str(region["capital"])))
	return LocaleStrings.text("invregion_%s_name" % region["id"])

static func region_subtitle(region: Dictionary) -> String:
	if region.get("season", 1) > 1:
		var cities: Array = region.get("cities", [])
		if cities.size() >= 3:
			return LocaleStrings.text("inv_level_name") % [GeoDatabase.city_name(GeoDatabase.get_city(str(cities[1]))),
				GeoDatabase.city_name(GeoDatabase.get_city(str(cities[2])))]
		return ""
	return LocaleStrings.text("invregion_%s_subtitle" % region["id"])

## Threat of a front: tiers 1-5 keep the original 0..1 scale, later tiers keep growing
static func threat(region: Dictionary, step: int) -> float:
	var value := (float(region.get("tier", 1)) - 1.0) / 4.0 + (step - 1) * 0.05
	return value if int(region.get("tier", 1)) > 5 else clampf(value, 0.0, 1.0)

static func level_id(region_id: String, step: int) -> String:
	return "%s%s_%d" % [PREFIX, region_id, step]

static func parse_level(level_id_value: String) -> Dictionary:
	if not level_id_value.begins_with(PREFIX):
		return {}
	var split := level_id_value.rfind("_")
	if split <= PREFIX.length():
		return {}
	var region_id := level_id_value.substr(PREFIX.length(), split - PREFIX.length())
	var digits := level_id_value.substr(split + 1)
	if not digits.is_valid_int():
		return {}
	var step := int(digits)
	if str(step) != digits or step < 1 or step > FRONTS:
		return {}
	var region := get_region(region_id)
	if region.is_empty():
		return {}
	return {"region": region, "region_id": region_id, "step": step}

static func is_invasion(level_id_value: String) -> bool:
	return not parse_level(level_id_value).is_empty()

static func get_region_of_level(level_id_value: String) -> String:
	return str(parse_level(level_id_value).get("region_id", ""))

static func get_front_of_level(level_id_value: String) -> int:
	return int(parse_level(level_id_value).get("step", 0))

static func get_region_level_ids(region_id: String) -> Array[String]:
	var ids: Array[String] = []
	for step in range(1, FRONTS + 1):
		ids.append(level_id(region_id, step))
	return ids

static func get_front_title(step: int) -> String:
	return LocaleStrings.text("inv_front_%d" % clampi(step, 1, FRONTS))

static func rule_key(rule: String) -> String:
	match rule:
		"capital": return "rule_inv_capital"
		"oasis": return "rule_inv_oasis"
		"factory": return "rule_inv_factory"
		"fortress": return "rule_inv_fortress"
		"jungle": return "rule_inv_jungle"
		"sea_lanes": return "rule_inv_sea_lanes"
	return ""

static func rule_text(rule: String) -> String:
	var key := rule_key(rule)
	return LocaleStrings.text(key) if key != "" else ""

## Definición del frente. No incluye geografía ni posiciones: eso lo hace LevelGenerator.
static func get_level_definition(level_id_value: String) -> Dictionary:
	var parsed := parse_level(level_id_value)
	if parsed.is_empty():
		return {}
	var cache_key := "%s|%s" % [level_id_value, LocaleStrings.lang]
	if _definitions.has(cache_key):
		return _definitions[cache_key]
	var region: Dictionary = parsed["region"]
	var definition := _build_definition(region, int(parsed["step"]))
	_definitions[cache_key] = definition
	return definition

static func get_region_lonlats(region_id: String) -> Array[Vector2]:
	var result: Array[Vector2] = []
	var region := get_region(region_id)
	for city_key in region.get("cities", []):
		var city := GeoDatabase.get_city(city_key)
		if not city.is_empty():
			result.append(city["lonlat"])
	return result

static func get_front_lonlats(level_id_value: String) -> Array[Vector2]:
	var result: Array[Vector2] = []
	for base in get_level_definition(level_id_value).get("bases", []):
		var city := GeoDatabase.get_city(base.get("city", ""))
		if not city.is_empty():
			result.append(city["lonlat"])
	return result

static func _build_definition(region: Dictionary, step: int) -> Dictionary:
	var tier := int(region["tier"])
	var capital := str(region["capital"])
	var others: Array[String] = []
	for city_key in region["cities"]:
		if str(city_key) != capital:
			others.append(str(city_key))
	if others.is_empty():
		others.append(capital)

	var bases: Array[Dictionary] = []
	var used := {}
	var player_troops := 34 + (tier - 1) * 2 + (step - 1) * 2
	var enemy_troops := 18 + (tier - 1) * 3 + step * 3
	var neutral_troops := 8 + (tier - 1) * 2 + (step - 1)
	var enemy_scale := Threat.troops(threat(region, step))
	enemy_troops = roundi(enemy_troops * enemy_scale)
	var player_tier := 2 if tier >= 3 else 1
	var neutral_tier := 2 if tier >= 3 or step >= 2 else 1

	if step == 1:
		_add_base(bases, used, others[0], GameManager.Faction.PLAYER, player_troops, player_tier)
		_add_base(bases, used, others[1], GameManager.Faction.ENEMY_1, enemy_troops, neutral_tier)
		for i in range(2, mini(others.size(), 5)):
			_add_base(bases, used, others[i], GameManager.Faction.NEUTRAL, neutral_troops, neutral_tier)
	elif step == 2:
		_add_base(bases, used, others[2 % others.size()], GameManager.Faction.PLAYER, player_troops + 2, player_tier)
		_add_base(bases, used, others[0], GameManager.Faction.ENEMY_1, enemy_troops, neutral_tier)
		if others.size() > 3:
			_add_base(bases, used, others[3], GameManager.Faction.ENEMY_2, maxi(8, enemy_troops - 4), neutral_tier)
		for i in others.size():
			if bases.size() >= 7:
				break
			_add_base(bases, used, others[i], GameManager.Faction.NEUTRAL, neutral_troops, neutral_tier)
	else:
		_add_base(bases, used, others[1 % others.size()], GameManager.Faction.PLAYER, player_troops + 4, player_tier)
		_add_base(bases, used, capital, GameManager.Faction.ENEMY_1, enemy_troops + 6, 3, "fortress", true)
		for i in others.size():
			if bases.size() >= 9:
				break
			_add_base(bases, used, others[i], GameManager.Faction.NEUTRAL, neutral_troops + 2, neutral_tier)

	if step < 3 and str(region["rule"]) in ["capital", "oasis"]:
		_add_base(bases, used, capital, GameManager.Faction.NEUTRAL, neutral_troops + 12, 3)
	_mark_special_base(bases, region)
	var front_title := get_front_title(step)
	return {
		"id": level_id(region["id"], step),
		"name": LocaleStrings.text("inv_level_name") % [region_name(region), front_title],
		"description": LocaleStrings.text("inv_level_desc") % [region_name(region), step, front_title],
		"target_time": 55 + tier * 4 + step * 7,
		"bases": bases,
		"extra_neutrals": 0,
		"continent": region["continent"],
		"invasion_region": region["id"],
		"invasion_rule": region["rule"],
		"invasion_front": step,
	}

static func _add_base(bases: Array[Dictionary], used: Dictionary, city_key: String,
		faction: int, troops: int, tier: int, type: String = "", boss: bool = false) -> void:
	if city_key == "" or used.has(city_key):
		return
	used[city_key] = true
	var base := {
		"id": "b%d" % (bases.size() + 1),
		"city": city_key,
		"faction": faction,
		"troops": maxi(1, troops),
		"tier": clampi(tier, 1, 3),
	}
	if type != "":
		base["type"] = type
	if boss:
		base["boss"] = true
	bases.append(base)

## Un frente intermedio siempre enseña fábricas o fortalezas; el tercero combina
## la regla de la región con el jefe. Evita que las tres batallas se sientan iguales.
static func _mark_special_base(bases: Array[Dictionary], region: Dictionary) -> void:
	var rule := str(region["rule"])
	var special := rule if rule in ["factory", "fortress"] else ("factory" if int(region["tier"]) % 2 == 0 else "fortress")
	for base in bases:
		if base["faction"] != GameManager.Faction.NEUTRAL:
			continue
		base["type"] = special
		if special == "fortress":
			base["troops"] = clampi(int(base["troops"]), 10, 14)
		return
