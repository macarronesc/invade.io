extends ScrollPage

## Progreso: rango del jugador y su próximo premio, resumen, colecciones por continente,
## atlas de ciudades conquistadas y logros.

const ATLAS_SIZE := Vector2(920, 350)
## Latitudes visibles del atlas (se omiten los polos)
const ATLAS_LAT := Vector2(-58.0, 78.0)

static var _world_geo: Dictionary = {}

var achievements_box: VBoxContainer
var achievements_count: Label

func _build() -> void:
	UIThemeHelper.section(content, LocaleStrings.text("tab_progress"))
	_build_player_level()
	_build_summary()
	_build_invasions()
	_build_collections()
	_build_atlas()
	_build_achievements()

func _build_player_level() -> void:
	var xp := GameManager.experience
	var level := PlayerRank.level(xp)
	var start := PlayerRank.level_start(level)
	var span := PlayerRank.level_start(level + 1) - start
	var card := UIThemeHelper.card(content)
	var badge := UIThemeHelper.round_badge(UIThemeHelper.label(str(level), "Title", UIThemeHelper.colors.gold), UIThemeHelper.colors.gold, 120)
	card.add_child(UIThemeHelper.item_row(badge, LocaleStrings.text("rank_line") % [PlayerRank.title(level), level], LocaleStrings.text("player_xp_note") % [xp - start, span]))
	card.add_child(UIThemeHelper.progress(xp - start, span, "GoldBar"))
	var reward := CosmeticsDatabase.next_rank_reward(level)
	if not reward.is_empty():
		card.add_child(UIThemeHelper.chip(LocaleStrings.text("next_rank_reward") % [int(reward["rank"]), CosmeticsDatabase.item_name(reward)], "gift", UIThemeHelper.colors.gold))

func _build_summary() -> void:
	var all := AchievementDatabase.get_all()
	var unlocked := _unlocked_count()
	var row := UIThemeHelper.hbox(16)
	for stat in [
		["star", "%d/%d" % [GameManager.get_total_stars(), GameManager.get_max_possible_stars()], "stat_stars", UIThemeHelper.colors.gold],
		["shield", "%d/%d" % [GameManager.medals.size(), LevelDatabase.get_level_ids().size()], "stat_medals", UIThemeHelper.colors.gold],
		["globe", "%d" % GameManager.atlas_conquered_count(), "stat_cities", UIThemeHelper.colors.primary],
		["trophy", "%d/%d" % [unlocked, all.size()], "stat_achievements", UIThemeHelper.colors.gold],
	]:
		var panel := PanelContainer.new()
		panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var tile := UIThemeHelper.vbox(6)
		panel.add_child(tile)
		tile.add_child(Icons.rect(stat[0], 44, stat[3]))
		var value := UIThemeHelper.label(stat[1], "Heading")
		value.name = "Stat_" + stat[2]
		tile.add_child(value)
		tile.add_child(UIThemeHelper.label(LocaleStrings.text(stat[2]), "Caption"))
		for c in tile.get_children():
			c.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		row.add_child(panel)
	content.add_child(row)
	if GameManager.is_ascension_unlocked(Ascension.MIN_TIER):
		content.add_child(UIThemeHelper.paragraph(LocaleStrings.text("asc_summary") % [GameManager.ascension_tiers_completed(), Ascension.MAX_TIER - 1]))
	@warning_ignore("integer_division")
	var expeditions := GameManager.conquest_next / GameManager.EXPEDITION_SIZE
	content.add_child(UIThemeHelper.paragraph(LocaleStrings.text("expedition_progress") % [expeditions,
		LevelGenerator.expedition_step(GameManager.conquest_next), GameManager.EXPEDITION_SIZE]))

## Una colección por continente: sus ciudades de campaña, con premio al completarla
func _build_collections() -> void:
	UIThemeHelper.section(content, LocaleStrings.text("collections"), LocaleStrings.text("collections_sub"), "Heading")
	var card := UIThemeHelper.card(content, "CompactCard", 8)
	for cont in LevelDatabase.get_continents():
		var id: String = cont["id"]
		var total := LevelDatabase.collection_cities(id).size()
		var have := GameManager.collection_progress(id)
		var row := UIThemeHelper.hbox(14)
		row.name = "Collection_" + id
		row.custom_minimum_size.y = 64
		var name_label := UIThemeHelper.button(LevelDatabase.continent_name(id), "GhostButton")
		name_label.alignment = HORIZONTAL_ALIGNMENT_LEFT
		name_label.custom_minimum_size.x = 280
		name_label.add_theme_font_size_override("font_size", 26)
		var next_level := _collection_next_level(id)
		name_label.disabled = next_level == "" or have == total
		name_label.tooltip_text = LocaleStrings.text("collection_play")
		if not name_label.disabled:
			name_label.icon = Icons.texture("play", 24)
			name_label.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			name_label.add_theme_color_override("font_color", UIThemeHelper.colors.text)
			name_label.pressed.connect(UIThemeHelper.start_battle.bind(self, next_level))
		row.add_child(name_label)
		row.add_child(UIThemeHelper.progress(have, total, "GoldBar" if have == total else ""))
		if GameManager.collections_claimed.has(id):
			row.add_child(Icons.rect("check", 40, UIThemeHelper.colors.success))
		elif have == total:
			var claim := UIThemeHelper.button(LocaleStrings.text("collection_claim") % GameManager.COLLECTION_GOLD, "GoldButton", "coin")
			claim.name = "BtnClaimCollection"
			claim.pressed.connect(func():
				if GameManager.claim_collection(id) > 0:
					AudioManager.play_star_reveal(2)
					GameManager.haptic(30)
				else:
					rebuild()) # Un botón viejo (colección ya cobrada) no puede quedarse en pantalla
			row.add_child(claim)
		else:
			row.add_child(UIThemeHelper.label("%d/%d" % [have, total], "Caption"))
		card.add_child(row)

func _collection_next_level(continent_id: String) -> String:
	for id in LevelDatabase.get_continent_level_ids(continent_id):
		if GameManager.is_level_unlocked(id) and LevelDatabase.get_level_definition(id).get("bases", []).any(func(b): return not GameManager.conquered_cities.has(b["city"])):
			return id
	return ""

## Resumen de invasiones: el jugador ve el largo plazo sin entrar en la pestaña.
func _build_invasions() -> void:
	UIThemeHelper.section(content, LocaleStrings.text("tab_invasion"), LocaleStrings.text("invasions_sub"), "Heading")
	var progress := GameManager.invasion_progress()
	var card := UIThemeHelper.card(content)
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 16)
	row.add_theme_constant_override("v_separation", 8)
	row.add_child(UIThemeHelper.label(LocaleStrings.text("invasions_progress") % [
		progress["regions"], progress["regions_total"], progress["fronts"], progress["fronts_total"]], "Heading"))
	var percent := roundi(100.0 * int(progress["regions"]) / maxi(1, int(progress["regions_total"])))
	row.add_child(UIThemeHelper.label(LocaleStrings.text("invasions_world") % percent, "Caption", UIThemeHelper.colors.gold))
	row.add_child(UIThemeHelper.label(LocaleStrings.text("invasions_stars") % [
		progress["stars"], progress["stars_total"]], "Caption", UIThemeHelper.colors.gold))
	card.add_child(row)
	card.add_child(UIThemeHelper.progress(int(progress["regions"]), int(progress["regions_total"])))
	var go := UIThemeHelper.row_button("flag", LocaleStrings.text("tab_invasion"), LocaleStrings.text("invasions_open"), "next", UIThemeHelper.colors.primary)
	go.name = "BtnProgressInvasions"
	go.pressed.connect(_go_to_invasions)
	card.add_child(go)

func _go_to_invasions() -> void:
	UIThemeHelper.show_menu_tab(self, "invasion")

## Atlas: mapa del mundo con las ciudades conquistadas, recuento por continente y últimas conquistas
func _build_atlas() -> void:
	var conquered := GameManager.conquered_cities
	UIThemeHelper.section(content, LocaleStrings.text("atlas"), LocaleStrings.text("atlas_sub"), "Heading")
	var card := UIThemeHelper.card(content)
	var center := CenterContainer.new()
	card.add_child(center)
	var map := GeoSilhouette.new()
	map.custom_minimum_size = ATLAS_SIZE
	map.clip_contents = true
	map.set_geography(_world_geography(), UIThemeHelper.colors.muted)
	center.add_child(map)
	var dots := AtlasDots.new()
	dots.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var per_continent := {}
	for key in conquered:
		if not GeoDatabase.has_city(key):
			continue
		var lonlat: Vector2 = GeoDatabase.get_city(key).get("lonlat", Vector2.ZERO)
		dots.points.append(_project(lonlat))
		var cont := GeoDatabase.continent_of(lonlat)
		per_continent[cont] = per_continent.get(cont, 0) + 1
	map.add_child(dots)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	for cont in LevelDatabase.get_continents():
		var count: int = per_continent.get(cont["id"], 0)
		var chip := UIThemeHelper.chip("%s  %d" % [LevelDatabase.continent_name(cont["id"]), count], "", UIThemeHelper.colors.text if count > 0 else UIThemeHelper.colors.muted)
		chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(chip)
	card.add_child(grid)
	if conquered.is_empty():
		card.add_child(UIThemeHelper.paragraph(LocaleStrings.text("atlas_empty")))
	else:
		var recent: Array[String] = []
		for i in range(conquered.size() - 1, maxi(-1, conquered.size() - 6), -1):
			if GeoDatabase.has_city(conquered[i]):
				recent.append(GeoDatabase.city_name(GeoDatabase.get_city(conquered[i])))
		if not recent.is_empty():
			card.add_child(UIThemeHelper.paragraph(LocaleStrings.text("atlas_recent") % " · ".join(recent), ""))

static func _project(lonlat: Vector2) -> Vector2:
	return Vector2((lonlat.x + 180.0) / 360.0 * ATLAS_SIZE.x, (ATLAS_LAT.y - lonlat.y) / (ATLAS_LAT.y - ATLAS_LAT.x) * ATLAS_SIZE.y)

## Costas del mundo proyectadas una sola vez (equirrectangular)
static func _world_geography() -> Dictionary:
	if _world_geo.is_empty():
		var land: Array[PackedVector2Array] = []
		for poly in GeoDatabase.get_land():
			var projected := PackedVector2Array()
			for p in poly:
				projected.append(_project(p))
			if GeoDatabase.bounds_of(projected).get_area() > 4.0:
				land.append(projected)
		_world_geo = {"land": land, "borders": []}
	return _world_geo

func _build_achievements() -> void:
	var all := AchievementDatabase.get_all()
	var unlocked := _unlocked_count()
	var head := UIThemeHelper.hbox(16)
	var title := UIThemeHelper.label(LocaleStrings.text("achievements"), "Heading")
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	achievements_count = UIThemeHelper.label("%d/%d" % [unlocked, all.size()], "Heading", UIThemeHelper.colors.gold)
	head.add_child(achievements_count)
	content.add_child(head)
	achievements_box = UIThemeHelper.vbox(16)
	# Primero lo que se puede reclamar, después lo que está en curso, los secretos y al final lo cobrado
	for rank in 4:
		for a in all:
			if _rank(a) == rank:
				achievements_box.add_child(_achievement_card(a))
	content.add_child(achievements_box)

static func _unlocked_count() -> int:
	return AchievementDatabase.get_all().filter(func(a): return GameManager.is_achievement_unlocked(a["id"])).size()

static func _rank(a: Dictionary) -> int:
	if GameManager.is_achievement_claimed(a["id"]):
		return 3
	if GameManager.is_achievement_unlocked(a["id"]):
		return 0
	return 2 if AchievementDatabase.is_hidden(a) else 1

func _achievement_card(a: Dictionary) -> PanelContainer:
	var unlocked := GameManager.is_achievement_unlocked(a["id"])
	var claimed := GameManager.is_achievement_claimed(a["id"])
	var hidden := AchievementDatabase.is_hidden(a)
	var secret := hidden and not unlocked
	var trailing: Control
	if claimed:
		trailing = Icons.rect("check", 48, UIThemeHelper.colors.success)
	elif unlocked:
		trailing = UIThemeHelper.button("+%d" % a["reward"], "GoldButton", "coin")
		trailing.name = "BtnClaim"
		trailing.accessibility_name = LocaleStrings.text("mission_claim")
		trailing.accessibility_description = "%s · +%d" % [AchievementDatabase.achievement_title(a), int(a["reward"])]
		trailing.pressed.connect(_on_claim_pressed.bind(a["id"]))
	else:
		trailing = UIThemeHelper.chip("?" if secret else "+%d" % a["reward"], "coin", UIThemeHelper.colors.muted)
	var icon: Control
	if secret:
		icon = Icons.rect("help", 56, UIThemeHelper.colors.gold)
	else:
		icon = UIThemeHelper.label(a["icon"], "Title")
		icon.modulate.a = 1.0 if unlocked else 0.35
	var card := PanelContainer.new()
	card.name = "Card_%s" % a["id"]
	if hidden:
		card.theme_type_variation = "SecretCard"
	var column := UIThemeHelper.vbox(16)
	card.add_child(column)
	var title := LocaleStrings.text("ach_secret_title") if secret else AchievementDatabase.achievement_title(a)
	var desc := AchievementDatabase.achievement_hint(a) if secret else AchievementDatabase.achievement_desc(a)
	column.add_child(UIThemeHelper.item_row(icon, title, desc, trailing))
	if not unlocked and not secret:
		var bar := UIThemeHelper.hbox(12)
		bar.add_child(UIThemeHelper.progress(AchievementManager.get_progress(a), 1.0))
		bar.add_child(UIThemeHelper.label("%d/%d" % [mini(AchievementManager.get_stat(a["stat"]), a["goal"]), a["goal"]], "Caption"))
		column.add_child(bar)
	return card

## Reclamar suma oro: coins_updated vuelve a construir la página con el logro ya cobrado
func _on_claim_pressed(id: String) -> void:
	if GameManager.claim_achievement(id) > 0:
		AudioManager.play_star_reveal(2)
		GameManager.haptic(30)

class AtlasDots extends Control:
	var points := PackedVector2Array()

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		for p in points:
			Icons.draw_disc(self, p, 10.0, Color(UIThemeHelper.colors.primary, 0.25))
			Icons.draw_disc(self, p, 5.0, UIThemeHelper.colors.primary)
