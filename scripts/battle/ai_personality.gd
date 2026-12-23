extends RefCounted
class_name AIPersonality

## AIPersonality: perfiles de decisión basados en datos para los arquetipos de la IA.
## Reemplaza los bloques repetidos `match archetype` en AIController por una tabla compacta.

const PROFILES := {
	0: {"think_min": 3.5, "think_max": 4.5, "action_threshold": 25.0, "min_troops_to_act": 2, "holds_fortress": false,
		"joint_base": 30.0, "joint_player": 60.0, "joint_neutral": 0.0, "joint_factory": 0.0, "joint_fortress": 0.0, "joint_depleted": 0.0},
	1: {"think_min": 3.8, "think_max": 4.8, "action_threshold": 35.0, "min_troops_to_act": 2, "holds_fortress": false,
		"joint_base": 0.0, "joint_player": 0.0, "joint_neutral": 50.0, "joint_factory": 45.0, "joint_fortress": 0.0, "joint_depleted": 0.0},
	2: {"think_min": 4.0, "think_max": 5.0, "action_threshold": 40.0, "min_troops_to_act": 3, "holds_fortress": true,
		"joint_base": 0.0, "joint_player": 0.0, "joint_neutral": 0.0, "joint_factory": 0.0, "joint_fortress": 40.0, "joint_depleted": 70.0},
}

var think_min: float = 3.5
var think_max: float = 4.5
var action_threshold: float = 25.0
var min_troops_to_act: int = 2
var holds_fortress: bool = false
var _joint: Dictionary = PROFILES[0]

static var _cache: Dictionary = {}

static func for_archetype(archetype: int) -> AIPersonality:
	if not _cache.has(archetype):
		var cfg: Dictionary = PROFILES.get(archetype, PROFILES[0])
		var p := AIPersonality.new()
		p.think_min = cfg["think_min"]
		p.think_max = cfg["think_max"]
		p.action_threshold = cfg["action_threshold"]
		p.min_troops_to_act = cfg["min_troops_to_act"]
		p.holds_fortress = cfg["holds_fortress"]
		p._joint = cfg
		_cache[archetype] = p
	return _cache[archetype]

func score_joint_target(dst: BaseNode, combined_send: int, effective_def: float, avg_dist: float) -> float:
	var score := (combined_send - effective_def) * 3.5 - (avg_dist * 0.05) + float(_joint["joint_base"])
	if dst.faction == GameManager.Faction.PLAYER:
		score += float(_joint["joint_player"])
	if dst.faction == GameManager.Faction.NEUTRAL:
		score += float(_joint["joint_neutral"])
	if dst.base_type == BaseNode.BaseType.FACTORY:
		score += float(_joint["joint_factory"])
	if dst.base_type == BaseNode.BaseType.FORTRESS:
		score += float(_joint["joint_fortress"])
	if dst.troops <= 4:
		score += float(_joint["joint_depleted"])
	return score
