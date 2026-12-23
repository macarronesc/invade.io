extends ScrollPage

## Ejército: mejoras permanentes (ventaja en combate) y aspecto (sólo estética), en dos pestañas.
## Tras una derrota ofrece volver directamente a la misma batalla.

const UPGRADES := {
	"starting_troops": {"icon": "shield", "color": "primary", "percent": false},
	"production_rate": {"icon": "bolt", "color": "gold", "percent": true},
	"troop_speed": {"icon": "speed", "color": "success", "percent": true},
	"gold_bonus": {"icon": "coin", "color": "gold", "percent": true},
	"fortification": {"icon": "shield", "color": "primary", "percent": true},
	"capacity": {"icon": "flag", "color": "success", "percent": true},
	"conscription": {"icon": "play", "color": "gold", "percent": false},
	"breaching": {"icon": "bolt", "color": "success", "percent": true},
}

var return_to_battle := false
var section := "upgrades"
var _upgrade_widgets: Dictionary = {}
var _upgrade_ids: Array = []
var _upgrade_first_banner := false

func _ready() -> void:
	EventBus.cosmetics_changed.connect(request_rebuild)
	super()

func _on_coins_updated(_total_coins: int) -> void:
	if section == "upgrades" and _can_refresh_upgrades_in_place():
		_refresh_upgrades_in_place()
	else:
		rebuild()

func _can_refresh_upgrades_in_place() -> bool:
	if _upgrade_widgets.is_empty():
		return false
	if GameManager.should_suggest_first_upgrade() != _upgrade_first_banner:
		return false
	if GameManager.available_upgrades() != _upgrade_ids:
		return false
	for id in _upgrade_ids:
		if not _upgrade_widgets.has(id) or not is_instance_valid(_upgrade_widgets[id]["card"]):
			return false
	return true

func _refresh_upgrades_in_place() -> void:
	var rec_id := GameManager.recommended_combat_upgrade(true) if GameManager.can_suggest_combat_upgrade() else ""
	var max_level := GameManager.MAX_UPGRADE_LEVEL
	for id in _upgrade_ids:
		var w: Dictionary = _upgrade_widgets[id]
		var cfg: Dictionary = UPGRADES[id]
		var tint: Color = UIThemeHelper.colors[cfg["color"]]
		var level: int = GameManager.upgrades.get(id, 0)
		var step: int = GameManager.UPGRADES[id]["step"]
		var fmt := "+%d%%" if cfg["percent"] else "+%d"
		var effect := fmt % (level * step)
		if level < max_level:
			effect += "  ›  " + fmt % ((level + 1) * step)
		effect += " " + LocaleStrings.text("upg_%s_unit" % id)
		(w["subtitle"] as Label).text = effect
		var recommended: bool = id == rec_id
		var badge_lbl := w["badge_label"] as Label
		if badge_lbl != null:
			badge_lbl.text = LocaleStrings.text("recommended") if recommended else LocaleStrings.text("level_short") % [level, max_level]
			badge_lbl.add_theme_color_override("font_color", UIThemeHelper.colors.gold if recommended else UIThemeHelper.colors.text)
		var badge_icon := w["badge_icon"] as TextureRect
		if badge_icon != null:
			badge_icon.visible = recommended
		var pips: Array = w["pips"]
		for i in pips.size():
			(pips[i] as Panel).add_theme_stylebox_override("panel", UIThemeHelper.box(tint if i < level else UIThemeHelper.colors.surface_2, 999, 0))
		var buy: Button = w["buy"]
		var hint: Label = w["hint"]
		if level < max_level:
			var cost := GameManager.get_upgrade_cost(id)
			buy.text = str(cost)
			UIThemeHelper.set_icon(buy, "coin")
			buy.disabled = GameManager.coins < cost
			hint.text = LocaleStrings.text("missing_gold") % (cost - GameManager.coins) if buy.disabled else ""
			buy.accessibility_description = hint.text if hint.text != "" else LocaleStrings.text("accessibility_price") % cost
		else:
			buy.text = LocaleStrings.text("max")
			buy.icon = null
			buy.disabled = true
			hint.text = LocaleStrings.text("upgrade_maxed")
			buy.accessibility_description = LocaleStrings.text("upgrade_maxed")

func _build() -> void:
	_upgrade_widgets.clear()
	_upgrade_ids.clear()
	UIThemeHelper.section(content, LocaleStrings.text("tab_army"))
	if return_to_battle:
		var retry := UIThemeHelper.card(content)
		retry.add_child(UIThemeHelper.label(LocaleStrings.text("retry_title"), "Heading"))
		var go := UIThemeHelper.button(LocaleStrings.text("retry_battle"), "PrimaryButton", "retry")
		go.name = "BtnReturnToBattle"
		go.pressed.connect(UIThemeHelper.start_battle.bind(self))
		retry.add_child(go)
	content.add_child(_segments())
	if section == "upgrades":
		_upgrade_first_banner = GameManager.should_suggest_first_upgrade()
		if _upgrade_first_banner:
			var first := UIThemeHelper.card(content, "CompactCard", 8)
			first.add_child(UIThemeHelper.label(LocaleStrings.text("first_upgrade"), "Heading", UIThemeHelper.colors.gold))
			first.add_child(UIThemeHelper.paragraph(LocaleStrings.text("first_upgrade_sub")))
		else:
			content.add_child(UIThemeHelper.paragraph(LocaleStrings.text("upgrades_sub")))
		_upgrade_ids = GameManager.available_upgrades()
		for id in _upgrade_ids:
			content.add_child(_upgrade_card(id))
	else:
		content.add_child(UIThemeHelper.paragraph(LocaleStrings.text("looks_sub")))
		for category in CosmeticsDatabase.CATEGORIES:
			content.add_child(UIThemeHelper.label(LocaleStrings.text("cat_" + category), "Heading"))
			var grid := GridContainer.new()
			grid.columns = 3
			grid.add_theme_constant_override("h_separation", 16)
			grid.add_theme_constant_override("v_separation", 16)
			for item in CosmeticsDatabase.items_of(category):
				grid.add_child(_cosmetic_tile(item))
			content.add_child(grid)

func _segments() -> Control:
	var ids := ["upgrades", "looks"]
	return UIThemeHelper.segmented(ids.map(func(id): return {"id": id, "text": LocaleStrings.text("segment_" + id)}), ids.find(section),
		func(index):
			AudioManager.play_click()
			section = ids[index]
			scroll_vertical = 0
			rebuild(), "Segment")

func _upgrade_card(id: String) -> PanelContainer:
	var cfg: Dictionary = UPGRADES[id]
	var tint: Color = UIThemeHelper.colors[cfg["color"]]
	var level: int = GameManager.upgrades.get(id, 0)
	var max_level := GameManager.MAX_UPGRADE_LEVEL
	var step: int = GameManager.UPGRADES[id]["step"]
	var fmt := "+%d%%" if cfg["percent"] else "+%d"
	var card := PanelContainer.new()
	card.name = "UpgradeCard_" + id
	card.theme_type_variation = "CompactCard"
	var column := UIThemeHelper.vbox(14)
	card.add_child(column)

	# Efecto actual › siguiente, p. ej. "+10  ›  +15 tropas al empezar"
	var effect := fmt % (level * step)
	if level < max_level:
		effect += "  ›  " + fmt % ((level + 1) * step)
	effect += " " + LocaleStrings.text("upg_%s_unit" % id)
	# La mejora más barata se recomienda: siempre hay un siguiente paso claro
	var recommended := GameManager.can_suggest_combat_upgrade() and id == GameManager.recommended_combat_upgrade(true)
	var badge := UIThemeHelper.chip(LocaleStrings.text("recommended") if recommended else LocaleStrings.text("level_short") % [level, max_level],
		"star", UIThemeHelper.colors.gold if recommended else UIThemeHelper.colors.text)
	var badge_icon := badge.find_children("*", "TextureRect", true, false)
	var badge_icon_node: TextureRect = badge_icon[0] if not badge_icon.is_empty() else null
	if badge_icon_node != null:
		badge_icon_node.visible = recommended
	var badge_labels := badge.find_children("*", "Label", true, false)
	var badge_label_node: Label = badge_labels[0] if not badge_labels.is_empty() else null
	var row := UIThemeHelper.item_row(UIThemeHelper.round_badge(Icons.rect(cfg["icon"], 52, tint), tint),
		LocaleStrings.text("upg_" + id), effect, badge)
	column.add_child(row)
	var subtitle_labels := row.find_children("*", "Label", true, false)
	var subtitle_node: Label = subtitle_labels[1] if subtitle_labels.size() >= 2 else null

	var pips := UIThemeHelper.hbox(6)
	var pip_nodes: Array[Panel] = []
	for i in max_level:
		var pip := Panel.new()
		pip.custom_minimum_size = Vector2(0, 12)
		pip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pip.add_theme_stylebox_override("panel", UIThemeHelper.box(tint if i < level else UIThemeHelper.colors.surface_2, 999, 0))
		pips.add_child(pip)
		pip_nodes.append(pip)
	column.add_child(pips)

	var bottom := UIThemeHelper.hbox(16)
	var hint := UIThemeHelper.paragraph(LocaleStrings.text("upgrade_maxed"))
	hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	bottom.add_child(hint)
	var buy := UIThemeHelper.button(LocaleStrings.text("max"), "GoldButton")
	buy.custom_minimum_size.x = 240
	buy.disabled = true
	buy.accessibility_name = LocaleStrings.text("upgrade_named") % LocaleStrings.text("upg_" + id)
	buy.accessibility_description = LocaleStrings.text("upgrade_maxed")
	if level < max_level:
		var cost := GameManager.get_upgrade_cost(id)
		buy.text = str(cost)
		UIThemeHelper.set_icon(buy, "coin")
		buy.disabled = GameManager.coins < cost
		hint.text = LocaleStrings.text("missing_gold") % (cost - GameManager.coins) if buy.disabled else ""
		buy.accessibility_description = hint.text if hint.text != "" else LocaleStrings.text("accessibility_price") % cost
		buy.pressed.connect(_buy_upgrade.bind(id))
	bottom.add_child(buy)
	column.add_child(bottom)
	_upgrade_widgets[id] = {
		"card": card, "subtitle": subtitle_node, "badge_label": badge_label_node,
		"badge_icon": badge_icon_node, "pips": pip_nodes, "buy": buy, "hint": hint,
	}
	return card

## La compra emite coins_updated, que actualiza las tarjetas en sitio y el saldo de la cabecera
func _buy_upgrade(upgrade_id: String) -> void:
	if GameManager.buy_upgrade(upgrade_id):
		AudioManager.play_troop_absorb(true)
		GameManager.haptic(20)

func _cosmetic_tile(item: Dictionary) -> PanelContainer:
	var tile := PanelContainer.new()
	tile.name = "CosmeticRow_" + item["id"]
	tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var column := UIThemeHelper.vbox(12)
	tile.add_child(column)
	var preview := CosmeticPreview.new()
	preview.item = item
	preview.custom_minimum_size = Vector2(0, 130)
	column.add_child(preview)
	var name_label := UIThemeHelper.label(CosmeticsDatabase.item_name(item), "Caption", UIThemeHelper.colors.text)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	column.add_child(name_label)
	var btn := UIThemeHelper.button("")
	btn.add_theme_font_size_override("font_size", 26)
	btn.accessibility_name = CosmeticsDatabase.item_name(item)
	if GameManager.cosmetics_equipped.get(item["category"], "") == item["id"]:
		btn.text = LocaleStrings.text("equipped")
		btn.accessibility_description = LocaleStrings.text("equipped")
		btn.icon = Icons.texture("check", 36)
		btn.disabled = true
		btn.add_theme_color_override("font_disabled_color", UIThemeHelper.colors.success)
		btn.add_theme_color_override("icon_disabled_color", UIThemeHelper.colors.success)
	elif GameManager.is_cosmetic_owned(item["id"]):
		btn.text = LocaleStrings.text("equip")
		btn.accessibility_description = LocaleStrings.text("equip")
		btn.pressed.connect(func():
			if GameManager.equip_cosmetic(item["id"]):
				AudioManager.play_click())
	elif CosmeticsDatabase.is_reward(item):
		# Premio de un hito: se explica cómo conseguirlo en lugar de venderlo
		btn.text = CosmeticsDatabase.unlock_text(item)
		btn.accessibility_description = btn.text
		btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		btn.disabled = true
	else:
		btn.theme_type_variation = "GoldButton"
		btn.text = str(item["cost"])
		btn.accessibility_description = LocaleStrings.text("accessibility_price") % int(item["cost"])
		UIThemeHelper.set_icon(btn, "coin", 36)
		btn.disabled = GameManager.coins < int(item["cost"])
		btn.pressed.connect(func():
			if GameManager.buy_cosmetic(item["id"]):
				AudioManager.play_troop_absorb(true))
	column.add_child(btn)
	return tile

## Miniatura de cada objeto de estética tal y como se verá en batalla
class CosmeticPreview extends Control:
	var item: Dictionary

	func _draw() -> void:
		var c := size * 0.5
		var player: Color = item.get("color", GameManager.player_color())
		match item["category"]:
			"map_theme":
				draw_rect(Rect2(Vector2(8, 4), size - Vector2(16, 8)), item["bg"])
				draw_colored_polygon(PackedVector2Array([c + Vector2(-90, 10), c + Vector2(-40, -40), c + Vector2(30, -30), c + Vector2(90, 20), c + Vector2(20, 45), c + Vector2(-60, 40)]), item["land"])
				_base(c + Vector2(-20, 4), 22.0, player, "base_round")
			"base_shape":
				_base(c, 38.0, player, item["id"])
			_:
				var style: String = item["id"] if item["category"] == "troop_style" else GameManager.troop_style()
				_base(c + Vector2(-60, 0), 30.0, player, GameManager.base_shape())
				Troop.draw_packet(self, c + Vector2(30, 0), 12, player, style, 1.3)

	func _base(pos: Vector2, r: float, color: Color, shape: String) -> void:
		BaseNode.draw_frame(self, pos, r, shape, color)
		draw_circle(pos, r, color)
