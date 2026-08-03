class_name Skill
extends Resource

## Base class for all skills. Subclass and override activate().
## Implements: docs/controller-input.md §4.2/§4.4 (CastContext, targeting
## fields) and docs/audio-design.md (per-skill cast sound).

## Snap candidates and cast-time resolution (docs/controller-input.md §4.4).
## NONE  — the point is the target, nothing to snap onto.
## ENEMY — resolve an enemy at the point and hand it to the skill.
## PAINT — re-snap the point to the densest snap_paint_color blob nearby.
## AUTO  — the skill finds its own target and ignores the aim point.
enum TargetFilter { NONE, ENEMY, PAINT, AUTO }

## Range ladder from docs/combat-math.md "Range ladder (camera-bound)". The
## orthographic camera caps reach at 10 units, so nothing exceeds RANGE_LONG.
const RANGE_SELF := 0.0
const RANGE_SHORT := 5.0
const RANGE_MEDIUM := 8.0
const RANGE_LONG := 10.0

@export var skill_name: String = "Unnamed"
## Canon color ("red".."orange"); empty = colorless. Keys the per-color
## stats that level-up cards move (docs/player-stats.md).
@export var color: StringName = &""
@export var cooldown: float = 1.0

var _potency_stat: StringName = &""


## Damage multiplier for this skill: global damage stat × the color's potency
## stat. Cached stat name — the cast path allocates nothing after first use.
func damage_scale(owner_node: CharacterBody3D) -> float:
	var scale: float = owner_node.get_stat(&"damage")
	if color == &"":
		return scale
	if _potency_stat == &"":
		_potency_stat = StringName(String(color) + "_potency")
	return scale * owner_node.get_stat(_potency_stat)
@export var icon_color: Color = Color.WHITE

## Furthest the aim point may sit from the caster, in units. Bounds the reticle
## and the cast, not projectile flight distance — those are separate
## (docs/controller-input.md §1.3). Set from the range ladder in _init().
@export var max_range: float = RANGE_LONG

@export var target_filter: TargetFilter = TargetFilter.NONE

## Which PaintManager.PaintColor a PAINT-filtered skill snaps to. Ignored by
## every other filter.
@export var snap_paint_color: int = 0

## Sound key passed to AudioManager.play_sfx() when this skill fires.
## Set in each subclass _init(). Empty string = silent (no audio).
@export var cast_sound: String = ""


## Called by SkillManager when the skill fires.
## owner_node: the Player node.
## ctx: the resolved target for this cast — already clamped to max_range and
## snapped. Skills read it and MUST NOT retain it; SkillManager reuses one
## instance for every cast (docs/controller-input.md §4.2).
func activate(_owner_node: CharacterBody3D, _ctx: CastContext) -> void:
	pass


## Play the cast sound at the owner's world position.
## Call this at the start of activate() in each subclass.
func _play_cast_sound(position: Vector3) -> void:
	if cast_sound != "" and AudioManager:
		AudioManager.play_sfx(cast_sound, position)
