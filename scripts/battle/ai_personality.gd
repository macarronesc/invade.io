extends RefCounted
class_name AIPersonality

## AIPersonality: perfiles de decisión basados en datos para los arquetipos de la IA.
## Reemplaza los bloques repetidos `match archetype` en AIController por perfiles extensibles.

var think_min: float = 3.5
var think_max: float = 4.5
var action_threshold: float = 25.0
var min_troops_to_act: int = 2
var holds_fortress: bool = false

# Pesos de ataque conjunto
var joint_base_bonus: float = 0.0
var joint_player_bonus: float = 0.0
var joint_neutral_bonus: float = 0.0
var joint_factory_bonus: float = 0.0
var joint_fortress_bonus: float = 0.0
var joint_depleted_bonus: float = 0.0

static var _profiles: Dictionary = {}

static func for_archetype(archetype: int) -> AIPersonality:
	if _profiles.is_empty():
		_init_profiles()
	return _profiles.get(archetype, _profiles[0])

static func _init_profiles() -> void:
	var aggressive := AIPersonality.new()
	aggressive.think_min = 3.5
	aggressive.think_max = 4.5
	aggressive.action_threshold = 25.0
	aggressive.min_troops_to_act = 2
	aggressive.joint_base_bonus = 30.0
	aggressive.joint_player_bonus = 60.0
	_profiles[0] = aggressive

	var expansive := AIPersonality.new()
	expansive.think_min = 3.8
	expansive.think_max = 4.8
	expansive.action_threshold = 35.0
	expansive.min_troops_to_act = 2
	expansive.joint_neutral_bonus = 50.0
	expansive.joint_factory_bonus = 45.0
	_profiles[1] = expansive

	var opportunist := AIPersonality.new()
	opportunist.think_min = 4.0
	opportunist.think_max = 5.0
	opportunist.action_threshold = 40.0
	opportunist.min_troops_to_act = 3
	opportunist.holds_fortress = true
	opportunist.joint_depleted_bonus = 70.0
	opportunist.joint_fortress_bonus = 40.0
	_profiles[2] = opportunist

func score_joint_target(dst: BaseNode, combined_send: int, effective_def: float, avg_dist: float) -> float:
	var score := (combined_send - effective_def) * 3.5 - (avg_dist * 0.05) + joint_base_bonus
	if dst.faction == GameManager.Faction.PLAYER:
		score += joint_player_bonus
	if dst.faction == GameManager.Faction.NEUTRAL:
		score += joint_neutral_bonus
	if dst.base_type == BaseNode.BaseType.FACTORY:
		score += joint_factory_bonus
	if dst.base_type == BaseNode.BaseType.FORTRESS:
		score += joint_fortress_bonus
	if dst.troops <= 4:
		score += joint_depleted_bonus
	return score
