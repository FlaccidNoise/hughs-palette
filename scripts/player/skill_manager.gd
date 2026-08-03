extends Node

## Child of Player. Owns the 4 skill slots, ticks cooldowns, and turns skill
## input into casts. Implements docs/controller-input.md §4.2 (CastContext) and
## docs/combat-math.md (cooldown reduction).
##
## It does not read the pointing device: every target comes from
## TargetingSystem, which is what makes mouse and pad reach the same set of
## targets (§7, mouse parity rule).

const SLOT_COUNT := 4
const SKILL_ACTIONS: PackedStringArray = ["skill_1", "skill_2", "skill_3", "skill_4"]

var skills: Array[Skill] = []
var cooldown_timers: PackedFloat64Array = []

## Cooldown each slot actually started with, after reduction. get_cooldown_fraction()
## divides by this, not by the skill's base cooldown.
var _cooldown_durations: PackedFloat64Array = []

var _player: CharacterBody3D
var _targeting: Node3D

## One reused CastContext for every cast of the run — the cast path allocates
## nothing (.claude/rules/engine-code.md, docs/controller-input.md §4.2).
var _ctx := CastContext.new()

signal loadout_changed


func _ready() -> void:
	_player = get_parent() as CharacterBody3D
	_targeting = get_parent().get_node_or_null(^"TargetingSystem") as Node3D
	if not _targeting:
		push_error(
			"SkillManager: no TargetingSystem sibling — add one to the Player "
			+ "scene (scenes/player/player.tscn), casting cannot resolve targets."
		)

	# Canon starting loadout, locked 2026-08-02: four T1 spells in different
	# colors (docs/spell-system-design.md, Unlock Rules).
	skills.resize(SLOT_COUNT)
	skills[0] = SplatShotSkill.new()     # red    — linear projectile
	skills[1] = FrostSpraySkill.new()    # blue   — cone spray
	skills[2] = MendingDropSkill.new()   # green  — self-cast
	skills[3] = StaticJoltSkill.new()    # yellow — auto-target

	cooldown_timers.resize(SLOT_COUNT)
	cooldown_timers.fill(0.0)
	_cooldown_durations.resize(SLOT_COUNT)
	_cooldown_durations.fill(0.0)

	_update_roam_limit()


func _process(delta: float) -> void:
	# Tick cooldowns
	for i in SLOT_COUNT:
		if cooldown_timers[i] > 0.0:
			cooldown_timers[i] = maxf(cooldown_timers[i] - delta, 0.0)

	if not _player or _player.is_dead:
		return

	# Check skill inputs
	for i in SLOT_COUNT:
		if Input.is_action_just_pressed(SKILL_ACTIONS[i]):
			_try_activate(i)


func set_loadout(new_skills: Array[Skill]) -> void:
	for i in SLOT_COUNT:
		skills[i] = new_skills[i] if i < new_skills.size() else null
	cooldown_timers.fill(0.0)
	_cooldown_durations.fill(0.0)
	_update_roam_limit()
	loadout_changed.emit()


func _try_activate(slot: int) -> void:
	if slot < 0 or slot >= SLOT_COUNT:
		return
	var skill := skills[slot]
	if not skill:
		return
	if cooldown_timers[slot] > 0.0:
		return
	if not _targeting:
		return

	_targeting.fill_context(_ctx, skill)
	skill.activate(_player, _ctx)

	var duration: float = skill.cooldown * _player.get_cooldown_scale()
	_cooldown_durations[slot] = duration
	cooldown_timers[slot] = duration


## The reticle roams as far as the longest-ranged equipped spell, so a short
## loadout does not feel twitchy and a long one does not feel sluggish
## (docs/controller-input.md §1.3).
func _update_roam_limit() -> void:
	if not _targeting:
		return
	var limit := 0.0
	for skill: Skill in skills:
		if skill:
			limit = maxf(limit, skill.max_range)
	_targeting.set_roam_limit(limit)


func get_cooldown_fraction(slot: int) -> float:
	if slot < 0 or slot >= SLOT_COUNT or not skills[slot]:
		return 0.0
	if _cooldown_durations[slot] <= 0.0:
		return 0.0
	return cooldown_timers[slot] / _cooldown_durations[slot]
