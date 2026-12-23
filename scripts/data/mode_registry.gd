extends RefCounted
class_name ModeRegistry

## ModeRegistry: single source of truth for game mode detection, rules, and UI routing.
## Centralizes mode metadata so LevelDatabase, BattleController, GameManager, and BattleHUD
## do not duplicate mode-specific if/elif chains.

const MODES := {
	"campaign": {
		"normalized": false,
		"allow_landscape": true,
		"allow_upgrade_hint": true,
		"shareable": false,
		"has_next_button": true,
		"next_button_key": "next_level",
		"exit_tab": "play",
		"exit_button_key": "exit",
	},
	"daily": {
		"normalized": true,
		"allow_landscape": false,
		"allow_upgrade_hint": false,
		"shareable": true,
		"has_next_button": false,
		"next_button_key": "next_level",
		"exit_tab": "challenges",
		"exit_button_key": "to_challenges",
	},
	"conquest": {
		"normalized": false,
		"allow_landscape": true,
		"allow_upgrade_hint": true,
		"shareable": false,
		"has_next_button": true,
		"next_button_key": "next_region",
		"exit_tab": "play",
		"exit_button_key": "exit",
	},
	"invasion": {
		"normalized": false,
		"allow_landscape": true,
		"allow_upgrade_hint": true,
		"shareable": false,
		"has_next_button": true,
		"next_button_key": "next_front",
		"exit_tab": "invasion",
		"exit_button_key": "to_invasions",
	},
	"ascension": {
		"normalized": false,
		"allow_landscape": true,
		"allow_upgrade_hint": true,
		"shareable": false,
		"has_next_button": true,
		"next_button_key": "next_level",
		"exit_tab": "play",
		"exit_button_key": "exit",
	},
}

static func mode_of(level_id: String) -> String:
	if DailyRewards.is_challenge(level_id):
		return "daily"
	if LevelGenerator.is_conquest(level_id):
		return "conquest"
	if InvasionDatabase.is_invasion(level_id):
		return "invasion"
	if Ascension.is_ascension(level_id):
		return "ascension"
	return "campaign"

static func get_mode(mode_id: String) -> Dictionary:
	return MODES.get(mode_id, MODES["campaign"])

static func is_normalized(level_id: String) -> bool:
	return bool(get_mode(mode_of(level_id)).get("normalized", false))

static func allows_landscape(level_id: String) -> bool:
	return bool(get_mode(mode_of(level_id)).get("allow_landscape", true))

static func allows_upgrade_hint(level_id: String) -> bool:
	return bool(get_mode(mode_of(level_id)).get("allow_upgrade_hint", true))

static func exit_tab(level_id: String) -> String:
	return str(get_mode(mode_of(level_id)).get("exit_tab", "play"))

static func exit_button_key(level_id: String) -> String:
	return str(get_mode(mode_of(level_id)).get("exit_button_key", "exit"))

static func next_button_key(level_id: String, region_complete: bool = false) -> String:
	var mode := mode_of(level_id)
	if mode == "invasion" and region_complete:
		return "next_region"
	return str(get_mode(mode).get("next_button_key", "next_level"))

static func result_flags(level_id: String) -> Dictionary:
	var mode := mode_of(level_id)
	return {
		"is_daily_challenge": mode == "daily",
		"is_conquest": mode == "conquest",
		"is_invasion": mode == "invasion",
		"is_ascension": mode == "ascension",
	}

## Resolves the next playable level ID for a given level across all modes.
## Returns "" if the mode has no sequential next level (e.g. daily) or reached the end.
static func next_level_id(level_id: String, gm) -> String:
	match mode_of(level_id):
		"daily":
			return ""
		"invasion":
			return gm.next_invasion_level(level_id)
		"conquest":
			return LevelGenerator.conquest_id(LevelGenerator.conquest_index(level_id) + 1)
		"ascension":
			return gm.next_ascension_level(level_id)
		_:
			return gm.get_next_level(level_id)
