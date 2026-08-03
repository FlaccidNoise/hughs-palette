extends CharacterBody3D

## The player. Owns movement, the dash, and the stat engine every other system
## reads through get_stat().
##
## Implements docs/player-stats.md (base stats, card upgrades) and
## docs/combat-math.md "Stacking rules" — additive card bonuses cap at +100%
## per stat, same-category multipliers never compound, and attack speed feeds
## cooldown recovery at half rate under a 50% hard cap.
##
## Usage:
##   player.add_modifier(&"speed", &"paint_yellow", &"multiply", 1.5)
##   var reach := player.get_stat(&"magnet_radius")
##   player.remove_modifiers(&"paint_yellow")

@export var move_speed: float = 8.0
@export var dash_speed: float = 24.0
@export var dash_duration: float = 0.15

# Base values for the stat engine. Each is the un-modified 1.0x / raw number a
# run starts from; modifiers layer on top and get_stat() returns the result.
@export var base_max_hp: float = 100.0
## Canon 1.5s (docs/spell-system-design.md Dash, docs/player-stats.md).
@export var base_dash_cooldown: float = 1.5
## Thanks pickup reach, canon 3-4 units (docs/player-stats.md).
@export var base_magnet_radius: float = 3.5
## Passive HP/s. Zero until a Regeneration card is picked.
@export var base_regen: float = 0.0
## Dash Mastery cards subtract flat seconds from the dash cooldown. Without a
## floor, enough picks make the dash free and the i-frames permanent.
## docs/player-stats.md leaves the floor TBD — raised with game-designer.
@export var min_dash_cooldown: float = 0.5

# Isometric rotation: camera is rotated 45 degrees around Y
# so we rotate input to match
const ISO_ANGLE := deg_to_rad(-45.0)
const ISO_COS := cos(ISO_ANGLE)
const ISO_SIN := sin(ISO_ANGLE)

## Level-up cards are additive within a stat and cap at +100% per stat per run
## (docs/combat-math.md). Applied against the base value.
const ADDITIVE_CAP := 1.0
## Cooldown reduction from every source combined never passes half of base.
const CDR_HARD_CAP := 0.5
## Attack speed does two jobs at two rates: full on cast animation, half on
## cooldown recovery (+30% AS = +15% CDR).
const ATTACK_SPEED_CDR_RATE := 0.5

## Colors that can carry a per-color card upgrade, mirroring
## PaintManager.PaintColor without NONE. data/level_cards.json keys its color
## cards by these names (docs/player-stats.md "Color-Specific Upgrades").
const CARD_COLORS: PackedStringArray = [
	"red", "orange", "yellow", "green", "blue", "purple"
]
## Per-color stat suffixes and the value each starts a run at. Potency, area,
## cast speed and range are 1.0x multipliers; count is a flat "extra instances"
## counter, so it starts at zero.
const COLOR_STAT_BASES := {
	&"potency": 1.0,
	&"area": 1.0,
	&"cast_speed": 1.0,
	&"count": 0.0,
	&"range": 1.0,
}

var hp: float = 100.0
var is_dead: bool = false
## DevTools godmode (player.god command) — blocks all damage while true.
var dev_invulnerable: bool = false

var _damage_flash_tween: Tween
var _mesh_base_color := Color.TRANSPARENT  # captured on first flash

## Single source of truth for maximum health: the computed stat. There is no
## separate raw field to drift out of sync with it.
var max_hp: float:
	get: return get_stat(&"max_hp")
var dash_cooldown: float:
	get: return get_stat(&"dash_cooldown")
var magnet_radius: float:
	get: return get_stat(&"magnet_radius")
var regen: float:
	get: return get_stat(&"regen")

var _base_stats := {
	&"max_hp": 100.0,
	&"damage": 1.0,
	&"speed": 1.0,
	&"attack_speed": 1.0,
	&"magnet_radius": 3.5,
	&"dash_cooldown": 1.5,
	&"regen": 0.0,
	## Direct cooldown reduction as a fraction of base, before the AS
	## contribution. War Banner and Quick Cast cards write here.
	&"cooldown_reduction": 0.0,
}
var _modifiers := {}
var _computed_stats := {}
## Scratch for _recompute_stat: category -> strongest multiplier. Reused so a
## stat recompute allocates nothing.
var _category_best := {}

signal stats_changed

var _dash_timer: float = 0.0
var _dash_cooldown_timer: float = 0.0
var _dash_direction := Vector3.ZERO
var _last_move_direction := Vector3.FORWARD

signal health_changed(current_hp: float, max_hp: float)
signal player_died


func _ready() -> void:
	_base_stats[&"max_hp"] = base_max_hp
	_base_stats[&"dash_cooldown"] = base_dash_cooldown
	_base_stats[&"magnet_radius"] = base_magnet_radius
	_base_stats[&"regen"] = base_regen

	for color in CARD_COLORS:
		for suffix: StringName in COLOR_STAT_BASES:
			_base_stats[StringName("%s_%s" % [color, suffix])] = COLOR_STAT_BASES[suffix]

	for stat_name: StringName in _base_stats:
		_modifiers[stat_name] = [] as Array[Dictionary]
		_computed_stats[stat_name] = _base_stats[stat_name]

	hp = max_hp
	health_changed.emit(hp, max_hp)


func get_stat(stat_name: StringName) -> float:
	return _computed_stats.get(stat_name, 1.0)


## The un-modified value a stat starts a run at. Percentage cards resolve their
## flat contribution against this, so "+20% Magnet Radius" is always 20% of the
## base and never compounds off earlier picks (docs/combat-math.md: cards are
## additive within a stat).
func get_base_stat(stat_name: StringName) -> float:
	return _base_stats.get(stat_name, 0.0)


## Whether the stat engine knows this stat. LevelSystem validates the card pool
## with it at configure time, so a typo in data/level_cards.json fails loudly
## at startup instead of silently dropping a card's effect mid-run.
func has_stat(stat_name: StringName) -> bool:
	return stat_name in _base_stats


## Adds a modifier to `stat_name`.
## type: &"add" for flat/additive contributions (level-up cards), &"multiply"
## for multipliers (paint buffs, spell buffs, slows).
## category: multipliers in the same category do not stack — the strongest one
## applies (docs/combat-math.md). Defaults to the stat name, which is what
## keeps orange ground paint and Quick Coat from multiplying together. Pass an
## explicit category only for a multiplier that is meant to stack alongside the
## stat's usual buffs.
func add_modifier(
	stat_name: StringName,
	source: StringName,
	type: StringName,
	value: float,
	category: StringName = &""
) -> void:
	if stat_name not in _modifiers:
		push_warning("Player: no such stat '%s', modifier from '%s' ignored" % [stat_name, source])
		return
	(_modifiers[stat_name] as Array[Dictionary]).append({
		&"source": source,
		&"type": type,
		&"value": value,
		&"category": category if category != &"" else stat_name,
	})
	_recompute_stat(stat_name)


func remove_modifiers(source: StringName) -> void:
	var changed := false
	for stat_name: StringName in _modifiers:
		var mods: Array[Dictionary] = _modifiers[stat_name]
		var before := mods.size()
		mods = mods.filter(func(m: Dictionary) -> bool: return m[&"source"] != source)
		if mods.size() != before:
			_modifiers[stat_name] = mods
			_recompute_stat(stat_name)
			changed = true
	if changed:
		stats_changed.emit()


func has_modifier_from(source: StringName) -> bool:
	for stat_name: StringName in _modifiers:
		for mod: Dictionary in _modifiers[stat_name]:
			if mod[&"source"] == source:
				return true
	return false


## Fraction of a spell's base cooldown that actually has to elapse.
## Attack speed contributes at half rate and the total is capped at 50%
## (docs/combat-math.md). Overcharge's instant reset is exempt by design and
## bypasses this path entirely.
func get_cooldown_scale() -> float:
	var from_attack_speed := (get_stat(&"attack_speed") - 1.0) * ATTACK_SPEED_CDR_RATE
	var total := get_stat(&"cooldown_reduction") + from_attack_speed
	return 1.0 - clampf(total, 0.0, CDR_HARD_CAP)


func is_dashing() -> bool:
	return _dash_timer > 0.0


func get_last_move_direction() -> Vector3:
	return _last_move_direction


func _recompute_stat(stat_name: StringName) -> void:
	var base: float = _base_stats.get(stat_name, 1.0)

	var additive := 0.0
	_category_best.clear()
	for mod: Dictionary in _modifiers[stat_name]:
		if mod[&"type"] == &"add":
			additive += mod[&"value"]
		elif mod[&"type"] == &"multiply":
			var category: StringName = mod[&"category"]
			var value: float = mod[&"value"]
			# Strongest wins within a category — the value furthest from
			# neutral, so two x0.6 slows stay x0.6 and never compound.
			var best: float = _category_best.get(category, 1.0)
			if absf(value - 1.0) > absf(best - 1.0):
				_category_best[category] = value
			elif category not in _category_best:
				_category_best[category] = value

	# +100% per stat per run. A stat with a zero base (regen, cooldown_reduction)
	# has no meaningful percentage cap, so flat additions there are uncapped —
	# docs/player-stats.md does not define one. Flagged to game-designer.
	if base > 0.0:
		additive = minf(additive, base * ADDITIVE_CAP)

	var multiplicative := 1.0
	for category: StringName in _category_best:
		multiplicative *= _category_best[category]

	_computed_stats[stat_name] = (base + additive) * multiplicative

	if stat_name == &"dash_cooldown":
		_computed_stats[stat_name] = maxf(_computed_stats[stat_name], min_dash_cooldown)

	if stat_name == &"max_hp":
		hp = minf(hp, _computed_stats[stat_name])
		health_changed.emit(hp, _computed_stats[stat_name])

	stats_changed.emit()


func _process(delta: float) -> void:
	if is_dead:
		return
	var regen_rate := get_stat(&"regen")
	if regen_rate > 0.0 and hp < max_hp:
		hp = minf(hp + regen_rate * delta, max_hp)
		health_changed.emit(hp, max_hp)


func _physics_process(delta: float) -> void:
	if is_dead:
		return

	_dash_cooldown_timer = maxf(_dash_cooldown_timer - delta, 0.0)

	if _dash_timer > 0.0:
		_dash_timer -= delta
		velocity = _dash_direction * dash_speed
		move_and_slide()
		return

	var input := Vector2.ZERO
	input.x = Input.get_axis("move_left", "move_right")
	input.y = Input.get_axis("move_up", "move_down")
	input = input.normalized()

	# Rotate input vector to match isometric camera orientation
	var rotated_x := input.x * ISO_COS - input.y * ISO_SIN
	var rotated_y := input.x * ISO_SIN + input.y * ISO_COS

	var move_dir := Vector3(rotated_x, 0.0, rotated_y)
	if move_dir.length_squared() > 0.01:
		_last_move_direction = move_dir.normalized()

	velocity = move_dir * move_speed * get_stat(&"speed")
	move_and_slide()

	if Input.is_action_just_pressed("dash"):
		_start_dash()


func _start_dash() -> void:
	if _dash_cooldown_timer > 0.0:
		return
	_dash_timer = dash_duration
	_dash_cooldown_timer = dash_cooldown
	_dash_direction = _last_move_direction


func get_dash_cooldown_fraction() -> float:
	if dash_cooldown <= 0.0:
		return 0.0
	return _dash_cooldown_timer / dash_cooldown


## Damage is ignored outright while dashing — the dash carries i-frames
## (docs/spell-system-design.md Dash) and is the counterplay to every boss
## telegraph.
func take_damage(amount: float) -> void:
	if is_dead or is_dashing() or dev_invulnerable:
		return
	hp = max(0.0, hp - amount)
	health_changed.emit(hp, max_hp)
	_flash_damage()
	# Taking a hit is the loudest feel moment in the game: hard shake and a
	# real freeze, so damage is never ambiguous (owner playtest round 3).
	ImpactFeel.shake(0.45)
	ImpactFeel.hit_stop(self, 0.09)
	if AudioManager:
		AudioManager.play_sfx("player_hit", global_position)
	if hp <= 0.0:
		is_dead = true
		player_died.emit()


## Getting hit must read on the body, not only on the HP bar (M1 gate).
func _flash_damage() -> void:
	var mesh := get_node_or_null(^"BodyMesh") as MeshInstance3D
	if not mesh:
		return
	# Pain splat sized to be unmissable — 10 tiny particles read as nothing
	# (owner playtest round 3): a thick red burst plus dark droplets.
	ImpactVFX.burst(get_parent(), global_position + Vector3(0, 0.8, 0), Color(0.9, 0.15, 0.15), 24, 1.6)
	ImpactVFX.burst(get_parent(), global_position + Vector3(0, 0.8, 0), Color(0.45, 0.05, 0.05), 10, 1.1)
	if _damage_flash_tween and _damage_flash_tween.is_valid():
		_damage_flash_tween.kill()
	var mat := mesh.get_surface_override_material(0) as StandardMaterial3D
	if not mat:
		return
	# Capture the true base color once — a rapid second hit must not capture
	# the flashed red as "original" and leave the player stuck red.
	if _mesh_base_color == Color.TRANSPARENT:
		_mesh_base_color = mat.albedo_color
	mat.albedo_color = Color(1.0, 0.25, 0.25)
	_damage_flash_tween = create_tween()
	_damage_flash_tween.tween_property(mat, "albedo_color", _mesh_base_color, 0.25)


func heal(amount: float) -> void:
	if is_dead:
		return
	hp = min(max_hp, hp + amount)
	health_changed.emit(hp, max_hp)
