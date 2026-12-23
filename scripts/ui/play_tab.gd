extends VBoxContainer

## Jugar: mapa del continente con la ruta de campaña, ficha del nivel elegido y accesos
## directos que empiezan la conquista libre o el desafío del día con un solo toque.

## Lienzo del mapa; se escala para caber en el alto disponible
const MAP_SIZE := Vector2(1080, 860)
const SILHOUETTE_RECT := Rect2(60, 40, 960, 780)
## Recorte amplio: el mapa se escala y centra, así la costa llega hasta los bordes de la pantalla
const SILHOUETTE_CLIP := Rect2(-600, -300, 2280, 1460)
const NODE_RECT := Rect2(110, 110, 860, 640)
const NODE_MIN_DISTANCE := 170.0
const NODE_SIZE := 104.0

## Por continente: {"geo": costas y fronteras, "nodes": posición de cada nivel sobre su región}
static var _layout_cache: Dictionary = {}

var continents: Array[Dictionary] = LevelDatabase.get_continents()
var current_continent_index := 0
## 1 = campaña; 2.. = niveles de Ascensión (los mismos mapas con enemigos más duros)
var current_tier := GameManager.recommended_ascension_tier()
var selected_level_id := ""
var marching_phase := 0.0
var pulse_time := 0.0
## Los datos secundarios de la ficha se recuerdan al cambiar de nivel o de tema.
var details_open := false

var continent_title: Label
var continent_progress: Label
var btn_prev_continent: Button
var btn_next_continent: Button
var btn_tier: Button
var tier_caption: Label
var tier_row: Control ## margen que envuelve el selector: se oculta entero para no ocupar sitio
var route_container: Control
var levels_container: Control
var level_title: Label
var level_desc: Label
var level_rule: Label
var level_stars: Label
var level_chips: HFlowContainer
var level_details: VBoxContainer
var level_extra_chips: HFlowContainer
var level_medal: Label
var btn_details: Button
var btn_start_level: Button
var btn_conquest: Button
var btn_daily: Button
var _silhouette: GeoSilhouette
var _node_positions := PackedVector2Array()
var _redraw_accum := 0.0
var _animation_left := 5.0
## Mapa y ficha: uno sobre otra en vertical, lado a lado en pantallas anchas
var _split: BoxContainer
var _side: ScrollContainer
const SIDE_WIDTH := 820.0

func _ready() -> void:
	add_theme_constant_override("separation", 0)
	for i in continents.size():
		if continents[i]["id"] == GameManager.current_continent:
			current_continent_index = i
	_build()
	EventBus.settings_changed.connect(_fit_shortcut_cards)
	EventBus.settings_changed.connect(_wake_animation)
	_refresh_display()
	_wake_animation()

func _build() -> void:
	_split = BoxContainer.new()
	_split.add_theme_constant_override("separation", 0)
	_split.size_flags_vertical = SIZE_EXPAND_FILL
	add_child(_split)
	var main := UIThemeHelper.vbox(0)
	main.size_flags_horizontal = SIZE_EXPAND_FILL
	main.size_flags_vertical = SIZE_EXPAND_FILL
	_split.add_child(main)
	_side = ScrollContainer.new()
	_side.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_side.scroll_deadzone = UIThemeHelper.TOUCH_SCROLL_DEADZONE
	_side.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_split.add_child(_side)
	_side.resized.connect(_fit_side_column)
	var side := UIThemeHelper.vbox(0)
	side.size_flags_horizontal = SIZE_EXPAND_FILL
	_side.add_child(side)
	if not resized.is_connected(_apply_layout):
		resized.connect(_apply_layout)
	_apply_layout()

	# Selector de continente
	var header := UIThemeHelper.hbox(16)
	main.add_child(UIThemeHelper.page_margin(header, 0, 8))
	btn_prev_continent = UIThemeHelper.icon_button("back", LocaleStrings.text("previous"))
	btn_prev_continent.pressed.connect(_on_prev_continent)
	header.add_child(btn_prev_continent)
	var titles := UIThemeHelper.vbox(0)
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	continent_title = UIThemeHelper.label("", "Title")
	continent_progress = UIThemeHelper.label("", "Caption")
	for l in [continent_title, continent_progress]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		titles.add_child(l)
	header.add_child(titles)
	btn_next_continent = UIThemeHelper.icon_button("next", LocaleStrings.text("next"))
	btn_next_continent.pressed.connect(_on_next_continent)
	header.add_child(btn_next_continent)

	# Nivel de dificultad: sólo aparece cuando hay algo que mostrar (Ascensión abierta o cerca)
	var tier_hbox := UIThemeHelper.hbox(16)
	tier_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	tier_row = UIThemeHelper.page_margin(tier_hbox, 0, 8)
	main.add_child(tier_row)
	btn_tier = UIThemeHelper.button("", "GhostButton", "trophy")
	btn_tier.name = "BtnTier"
	btn_tier.accessibility_description = LocaleStrings.text("asc_tier_hint")
	btn_tier.pressed.connect(_on_tier_pressed)
	tier_hbox.add_child(btn_tier)
	tier_caption = UIThemeHelper.label("", "Caption")
	tier_caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tier_caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tier_hbox.add_child(tier_caption)

	# Mapa con la ruta de niveles
	var map_area := Control.new()
	map_area.name = "MapArea"
	map_area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	map_area.custom_minimum_size.y = 320
	map_area.clip_contents = true
	# El mapa es geografía, no texto: no se espeja en árabe. El resto de la ficha sí.
	map_area.layout_direction = Control.LAYOUT_DIRECTION_LTR
	main.add_child(map_area)
	route_container = Control.new()
	route_container.layout_direction = Control.LAYOUT_DIRECTION_LTR
	route_container.size = MAP_SIZE
	map_area.add_child(route_container)
	map_area.resized.connect(func():
		var s := minf(map_area.size.x / MAP_SIZE.x, map_area.size.y / MAP_SIZE.y)
		route_container.scale = Vector2(s, s)
		route_container.position = (map_area.size - MAP_SIZE * s) * 0.5)
	route_container.draw.connect(_draw_route)
	_silhouette = GeoSilhouette.new()
	_silhouette.layout_direction = Control.LAYOUT_DIRECTION_LTR
	_silhouette.show_behind_parent = true
	_silhouette.size = MAP_SIZE
	route_container.add_child(_silhouette)
	_silhouette.position = Vector2.ZERO
	levels_container = Control.new()
	levels_container.layout_direction = Control.LAYOUT_DIRECTION_LTR
	levels_container.size = MAP_SIZE
	levels_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	route_container.add_child(levels_container)

	# Ficha del nivel seleccionado
	var sheet_holder := UIThemeHelper.vbox(0)
	side.add_child(UIThemeHelper.page_margin(sheet_holder, 0, 8))
	var sheet := UIThemeHelper.card(sheet_holder, "", 16)
	var top := UIThemeHelper.hbox(12)
	sheet.add_child(top)
	level_title = UIThemeHelper.label("", "Heading")
	level_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	level_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	level_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	top.add_child(level_title)
	level_stars = UIThemeHelper.stars_label(0)
	level_stars.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	top.add_child(level_stars)
	btn_details = UIThemeHelper.button("", "GhostButton", "chevron_down")
	btn_details.toggle_mode = true
	btn_details.custom_minimum_size.y = 72
	btn_details.add_theme_font_size_override("font_size", 24)
	btn_details.mouse_filter = Control.MOUSE_FILTER_STOP
	btn_details.pressed.connect(_toggle_details)
	top.add_child(btn_details)
	level_desc = UIThemeHelper.paragraph("")
	level_desc.max_lines_visible = 2
	sheet.add_child(level_desc)
	level_rule = UIThemeHelper.paragraph("", "Caption")
	level_rule.add_theme_color_override("font_color", UIThemeHelper.colors.gold)
	sheet.add_child(level_rule)
	# Lo esencial para decidir si jugar; el resto queda a un toque en «Detalles».
	level_chips = HFlowContainer.new()
	level_chips.add_theme_constant_override("h_separation", 12)
	level_chips.add_theme_constant_override("v_separation", 12)
	sheet.add_child(level_chips)
	level_details = UIThemeHelper.vbox(12)
	level_details.visible = details_open
	level_extra_chips = HFlowContainer.new()
	level_extra_chips.add_theme_constant_override("h_separation", 12)
	level_extra_chips.add_theme_constant_override("v_separation", 12)
	level_details.add_child(level_extra_chips)
	level_medal = UIThemeHelper.label("", "Caption")
	level_details.add_child(level_medal)
	sheet.add_child(level_details)
	_refresh_details_button()
	btn_start_level = UIThemeHelper.button("", "PrimaryButton", "play")
	btn_start_level.custom_minimum_size.y = 112
	# Deshabilitado mientras el nivel seleccionado siga bloqueado
	btn_start_level.pressed.connect(func(): UIThemeHelper.start_battle(self, selected_level_id))
	sheet.add_child(btn_start_level)

	# Otros modos, a un toque
	var shortcuts := UIThemeHelper.vbox(16)
	side.add_child(UIThemeHelper.page_margin(shortcuts, 0, 24))
	btn_conquest = UIThemeHelper.row_button("flag", LocaleStrings.text("conquest"), _conquest_subtitle(), "play")
	btn_conquest.pressed.connect(UIThemeHelper.start_battle.bind(self, LevelGenerator.conquest_id(GameManager.conquest_next)))
	shortcuts.add_child(btn_conquest)
	var done := GameManager.is_daily_challenge_done()
	var daily_sub := LocaleStrings.text("daily_row_done") if done else LocaleStrings.text("daily_row") % DailyRewards.DAILY_CHALLENGE_GOLD
	daily_sub += "\n" + LocaleStrings.text("daily_short_rules")
	btn_daily = UIThemeHelper.row_button("check" if done else "target", LocaleStrings.text("daily"), daily_sub, "play",
		UIThemeHelper.colors.success if done else UIThemeHelper.colors.gold)
	btn_daily.custom_minimum_size.y = 176
	btn_daily.pressed.connect(UIThemeHelper.start_battle.bind(self, DailyRewards.challenge_id(DailyRewards.today())))
	shortcuts.add_child(btn_daily)
	# A Button ignores its children's size: grow each card whenever its wrapped text re-measures.
	for card in [btn_conquest, btn_daily]:
		var texts := card.get_child(0).get_child(1) as Control
		(texts.get_child(0) as Label).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		texts.minimum_size_changed.connect(_fit_shortcut_cards, CONNECT_DEFERRED)
	# Arrastrar sobre los botones también desplaza la columna lateral
	UIThemeHelper.pass_scroll_events(side)

## En pantallas anchas la ficha pasa a una columna lateral desplazable junto al mapa
func _apply_layout() -> void:
	var wide := size.x > size.y and size.x >= SIDE_WIDTH * 2.0
	_split.vertical = not wide
	_side.custom_minimum_size.x = SIDE_WIDTH if wide else 0.0
	_side.size_flags_vertical = Control.SIZE_EXPAND_FILL
	# La ficha siempre puede desplazarse; en vertical evita que el texto grande
	# quede debajo de la barra de navegación sin forma de alcanzarlo.
	_side.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	call_deferred("_fit_shortcut_cards")

## On a short landscape column the level sheet folds its secondary lines (description, chips, rule)
## into «More details», one at a time, so Continue and both shortcuts fit without scrolling.
func _fit_side_column() -> void:
	if not is_instance_valid(level_rule):
		return
	var optional: Array[Control] = [level_desc, level_chips, level_rule]
	for c in optional:
		c.visible = c != level_rule or level_rule.text != ""
	if _split.vertical or details_open or _side.size.y <= 0.0:
		return
	for c in optional:
		if _side.get_child(0).get_combined_minimum_size().y <= _side.size.y:
			break
		c.visible = false

func _fit_shortcut_cards() -> void:
	for entry in [[btn_conquest, 128.0], [btn_daily, 176.0]]:
		var card: Button = entry[0]
		if not is_instance_valid(card) or not card.is_inside_tree():
			continue
		var text_column := card.get_child(0).get_child(1) as Control
		# Before the first layout the column has no width and would measure every word on its own line.
		if text_column.size.x <= 0.0:
			continue
		card.custom_minimum_size.y = maxf(entry[1], maxf(80.0, text_column.get_combined_minimum_size().y) + 36.0)
	_fit_side_column()

static func _conquest_subtitle() -> String:
	var index := GameManager.conquest_next
	var expedition := LevelGenerator.expedition_of(index)
	if LevelGenerator.is_expedition_finale(index):
		return LocaleStrings.text("conquest_row_boss") % expedition
	return LocaleStrings.text("conquest_row") % [expedition, LevelGenerator.expedition_step(index), GameManager.EXPEDITION_SIZE]

func _process(delta: float) -> void:
	_animation_left -= delta
	if GameManager.settings["reduced_motion"] or _animation_left <= 0.0 or not GameManager.application_active:
		set_process(false)
		return
	marching_phase = fmod(marching_phase + delta * 0.8, 1.0)
	pulse_time += delta * 3.0
	# La ruta no necesita 60 fps: 20 fps mantiene la animación y deja respirar al móvil.
	_redraw_accum += delta
	if _redraw_accum >= 0.05:
		_redraw_accum = 0.0
		route_container.queue_redraw()

func _input(event: InputEvent) -> void:
	if event is InputEventScreenDrag or (event is InputEventScreenTouch and event.pressed) \
			or (event is InputEventMouseButton and event.pressed) or (event is InputEventKey and event.pressed):
		_wake_animation()

func _wake_animation() -> void:
	_animation_left = 5.0
	set_process(not GameManager.settings["reduced_motion"])

## Ids jugables del continente en el nivel de dificultad actual
func _display_ids(continent_id: String) -> Array[String]:
	var ids := LevelDatabase.get_continent_level_ids(continent_id)
	if current_tier == 1:
		return ids
	var tier_ids: Array[String] = []
	for id in ids:
		tier_ids.append(Ascension.level_id(current_tier, id))
	return tier_ids

func _refresh_tier_row() -> void:
	var open := GameManager.is_ascension_unlocked(Ascension.MIN_TIER)
	var teaser := not open and GameManager.completed_continents_count() > 0
	tier_row.visible = open or teaser
	btn_tier.visible = open
	if open:
		btn_tier.text = LocaleStrings.text("asc_campaign") if current_tier == 1 else LocaleStrings.text("ascension") % current_tier
		var all: Array = Ascension.tier_level_ids(current_tier) if current_tier > 1 else LevelDatabase.get_level_ids()
		var done := all.filter(func(id): return GameManager.level_stars(id) > 0).size()
		var stars := 0
		for id in all:
			stars += GameManager.level_stars(id)
		tier_caption.text = LocaleStrings.text("continent_progress") % [done, all.size(), stars, all.size() * 3] if current_tier > 1 else ""
	else:
		tier_caption.text = LocaleStrings.text("asc_locked") % [GameManager.completed_levels.size(), LevelDatabase.get_level_ids().size()]

func _on_tier_pressed() -> void:
	AudioManager.play_click()
	var next := current_tier + 1
	while next <= Ascension.MAX_TIER and not GameManager.is_ascension_unlocked(next):
		next += 1
	current_tier = next if next <= Ascension.MAX_TIER else 1
	_refresh_display()

func _refresh_display() -> void:
	var cont := continents[current_continent_index]
	var level_ids := _display_ids(cont["id"])
	_refresh_tier_row()
	var earned := 0
	var completed := 0
	for lid in level_ids:
		earned += GameManager.level_stars(lid)
		completed += 1 if GameManager.level_stars(lid) > 0 else 0
	continent_title.text = LevelDatabase.continent_name(cont["id"])
	continent_progress.text = LocaleStrings.text("continent_progress") % [completed, level_ids.size(), earned, level_ids.size() * 3]
	_apply_continent_layout(cont["id"], cont["color"])

	# Nivel propuesto: el de la campaña si está aquí; si no, el primero pendiente
	selected_level_id = level_ids[0]
	if current_tier > 1:
		for lid in level_ids:
			if GameManager.level_stars(lid) == 0:
				selected_level_id = lid
				break
	elif level_ids.has(GameManager.current_level_id):
		selected_level_id = GameManager.current_level_id
	else:
		for lid in level_ids:
			if GameManager.is_level_unlocked(lid):
				selected_level_id = lid
				if not GameManager.completed_levels.has(lid):
					break

	UIThemeHelper.clear(levels_container)
	for i in level_ids.size():
		levels_container.add_child(_build_level_node(level_ids[i], i))
	_update_briefing_card()

func _build_level_node(level_id: String, index: int) -> Control:
	var holder := Control.new()
	holder.name = "NodeHolder_%d" % (index + 1)
	# La ruta es geografía: se coloca siempre en LTR aunque la ficha esté en árabe.
	holder.layout_direction = Control.LAYOUT_DIRECTION_LTR
	holder.position = _node_positions[index] - Vector2.ONE * NODE_SIZE * 0.5
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var btn := Button.new()
	btn.name = "BtnLevel_%d" % (index + 1)
	btn.size = Vector2.ONE * NODE_SIZE
	btn.add_theme_font_override("font", UIThemeHelper.bold_font())
	btn.add_theme_font_size_override("font_size", 40)
	holder.add_child(btn)
	var stars: int = GameManager.level_stars(level_id)
	btn.accessibility_name = LocaleStrings.text("accessible_level_name") % [index + 1, LevelDatabase.level_name(level_id)]
	btn.accessibility_description = LocaleStrings.text("level_locked") if not GameManager.is_level_unlocked(level_id) else LocaleStrings.text("accessible_level_stars") % stars
	if not GameManager.is_level_unlocked(level_id):
		btn.disabled = true
		btn.icon = Icons.texture("lock", 40)
		btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		UIThemeHelper.style_map_pin(btn, UIThemeHelper.colors.surface_2, UIThemeHelper.colors.muted)
	else:
		btn.text = str(index + 1)
		# Hecho: azul. Pendiente: blanco, para que el siguiente paso destaque
		UIThemeHelper.style_map_pin(btn, UIThemeHelper.colors.primary if stars > 0 else UIThemeHelper.colors.text, UIThemeHelper.colors.ink)
		btn.pressed.connect(_select_level.bind(level_id))
	if stars > 0:
		var star_row := UIThemeHelper.stars_label(stars, "Caption")
		if GameManager.medals.has(level_id):
			star_row.text += " 💎"
		star_row.position = Vector2(0, NODE_SIZE + 4)
		star_row.size = Vector2(NODE_SIZE, 30)
		star_row.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		holder.add_child(star_row)
	if LevelDatabase.get_level_number(level_id) == LevelDatabase.LEVELS_PER_CONTINENT:
		var boss := UIThemeHelper.label("👑", "Heading")
		boss.position = Vector2(NODE_SIZE * 0.5 - 22, -48)
		holder.add_child(boss)
	return holder

func refresh_appearance() -> void:
	var selection := selected_level_id
	var saved_scroll := _side.scroll_vertical if is_instance_valid(_side) else 0
	UIThemeHelper.clear(self)
	_build()
	_refresh_display()
	_select_level(selection, true)
	if is_instance_valid(_side):
		_side.set_deferred("scroll_vertical", saved_scroll)

## Coloca cada nivel sobre su región real del continente y dibuja la silueta detrás
func _apply_continent_layout(continent_id: String, color: Color) -> void:
	if not _layout_cache.has(continent_id):
		_layout_cache[continent_id] = _build_continent_layout(continent_id)
	var layout: Dictionary = _layout_cache[continent_id]
	_node_positions = layout["nodes"]
	_silhouette.set_geography(layout["geo"], color)

static func _build_continent_layout(continent_id: String) -> Dictionary:
	var per_level: Array = []
	for level_id in LevelDatabase.get_continent_level_ids(continent_id):
		per_level.append(LevelDatabase.get_level_lonlats(level_id))
	return LevelGenerator.overview_layout(per_level, SILHOUETTE_RECT, SILHOUETTE_CLIP, NODE_RECT, NODE_MIN_DISTANCE)

func _select_level(level_id: String, silent: bool = false) -> void:
	if not silent:
		AudioManager.play_click()
	selected_level_id = level_id
	_update_briefing_card()

func _toggle_details() -> void:
	AudioManager.play_click()
	details_open = not details_open
	level_details.visible = details_open
	_refresh_details_button()
	_fit_side_column()

func _refresh_details_button() -> void:
	if not is_instance_valid(btn_details):
		return
	btn_details.set_pressed_no_signal(details_open)
	btn_details.text = LocaleStrings.text("hide_details" if details_open else "details")
	btn_details.icon = Icons.texture("chevron_up" if details_open else "chevron_down", 32)
	btn_details.tooltip_text = LocaleStrings.text("hide_details" if details_open else "details")

func _update_briefing_card() -> void:
	var data := LevelDatabase.get_level_data(selected_level_id)
	var unlocked := GameManager.is_level_unlocked(selected_level_id)
	var stars: int = GameManager.level_stars(selected_level_id)
	var ascension := Ascension.is_ascension(selected_level_id)
	level_title.text = data["name"]
	level_desc.text = data["description"]
	if selected_level_id == "europe_4":
		level_desc.text = LocaleStrings.text("hint_factory")
	level_rule.text = CampaignRules.description(data).strip_edges()
	if ascension:
		level_rule.text = (LocaleStrings.text("asc_briefing") % [current_tier, roundi((Ascension.gold_scale(current_tier) - 1.0) * 100.0)] + "\n" + level_rule.text).strip_edges()
	if LevelDatabase.get_level_number(selected_level_id) == LevelDatabase.LEVELS_PER_CONTINENT and not ascension:
		var reward := CosmeticsDatabase.continent_reward(LevelDatabase.get_continent_of(selected_level_id))
		level_rule.text += "\n" + LocaleStrings.text("boss_reward") % CosmeticsDatabase.item_name(reward)
		if stars == 0:
			level_rule.text += " · " + LocaleStrings.text("boss_gold_preview") % roundi(GameManager.FIRST_BOSS_GOLD * GameManager.get_gold_multiplier())
	level_rule.visible = level_rule.text != ""
	UIThemeHelper.set_stars(level_stars, stars)
	_fit_side_column.call_deferred()

	var bases: Array = data.get("bases", [])
	var rivals := {}
	for b in bases:
		if b["faction"] not in [GameManager.Faction.PLAYER, GameManager.Faction.NEUTRAL]:
			rivals[b["faction"]] = true
	UIThemeHelper.clear(level_chips)
	level_chips.add_child(UIThemeHelper.chip(LocaleStrings.text("bases") % bases.size(), "flag", UIThemeHelper.colors.muted))
	level_chips.add_child(UIThemeHelper.chip(LocaleStrings.text("rival" if rivals.size() == 1 else "rivals") % rivals.size(), "target", UIThemeHelper.colors.danger))
	level_chips.add_child(UIThemeHelper.chip(LocaleStrings.text("target_time") % data.get("target_time", 45), "clock", UIThemeHelper.colors.gold))
	# Bases especiales con el mismo icono que su insignia en batalla (bajo demanda)
	UIThemeHelper.clear(level_extra_chips)
	for special in [["capital", "star", UIThemeHelper.colors.gold], ["factory", "bolt", UIThemeHelper.colors.gold], ["fortress", "shield", UIThemeHelper.colors.text]]:
		var n := bases.filter(func(b): return b.get("type", "") == special[0] or (special[0] == "capital" and b.get("capital", false))).size()
		if n > 0:
			level_extra_chips.add_child(UIThemeHelper.chip(LocaleStrings.text("chip_" + special[0]) % n, special[1], special[2]))
	# Motivos para jugar (o repetir) este nivel: ciudades aún no coleccionadas y la medalla
	var new_cities := bases.filter(func(b): return GeoDatabase.has_city(b.get("city", "")) and not GameManager.conquered_cities.has(b["city"])).size()
	if new_cities > 0:
		level_extra_chips.add_child(UIThemeHelper.chip(LocaleStrings.text("new_cities_chip") % new_cities, "globe", UIThemeHelper.colors.primary))
	level_details.visible = details_open
	level_medal.visible = not ascension
	level_medal.text = LocaleStrings.text("medal_won") if GameManager.medals.has(selected_level_id) else LocaleStrings.text("medal_todo")
	level_medal.add_theme_color_override("font_color", UIThemeHelper.colors.gold if GameManager.medals.has(selected_level_id) else UIThemeHelper.colors.muted)

	btn_start_level.disabled = not unlocked
	btn_start_level.icon = Icons.texture("play" if unlocked else "lock", 44)
	var number := LevelDatabase.get_level_number(selected_level_id)
	if not unlocked:
		btn_start_level.text = LocaleStrings.text("level_locked")
	elif selected_level_id == GameManager.current_level_id and stars == 0:
		btn_start_level.text = LocaleStrings.text("continue")
	else:
		btn_start_level.text = LocaleStrings.text("replay_level" if stars > 0 else "play_level") % number
	route_container.queue_redraw()

func _draw_route() -> void:
	var cont := continents[current_continent_index]
	var level_ids := _display_ids(cont["id"])
	for i in level_ids.size() - 1:
		var p1 := _node_positions[i]
		var p2 := _node_positions[i + 1]
		if GameManager.is_level_unlocked(level_ids[i + 1]):
			route_container.draw_line(p1, p2, Color(UIThemeHelper.colors.primary, 0.85), 6.0, true)
		elif GameManager.is_level_unlocked(level_ids[i]):
			# Frontera: el siguiente tramo por conquistar
			route_container.draw_dashed_line(p1, p2, Color(UIThemeHelper.colors.text, 0.45), 4.0, 12.0)
			route_container.draw_circle(p1.lerp(p2, marching_phase), 7.0, UIThemeHelper.colors.gold)
		else:
			route_container.draw_dashed_line(p1, p2, UIThemeHelper.colors.line, 3.0, 12.0)
	var selected := level_ids.find(selected_level_id)
	if selected >= 0:
		var r := NODE_SIZE * 0.5 + 14.0 + sin(pulse_time) * 3.0
		route_container.draw_circle(_node_positions[selected], r, Color(UIThemeHelper.colors.gold, 0.14))
		route_container.draw_arc(_node_positions[selected], r, 0, TAU, 48, UIThemeHelper.colors.gold, 4.0, true)

func _on_prev_continent() -> void:
	_change_continent(-1)

func _on_next_continent() -> void:
	_change_continent(1)

func _change_continent(step: int) -> void:
	AudioManager.play_click()
	current_continent_index = posmod(current_continent_index + step, continents.size())
	GameManager.current_continent = continents[current_continent_index]["id"]
	GameManager.request_save()
	_refresh_display()
