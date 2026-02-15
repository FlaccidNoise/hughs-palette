extends CharacterBody3D

@export var move_speed: float = 8.0
@export var dash_speed: float = 24.0
@export var dash_duration: float = 0.15
@export var dash_cooldown: float = 1.5

# Isometric rotation: camera is rotated 45 degrees around Y
# so we rotate input to match
const ISO_ANGLE := deg_to_rad(-45.0)
const ISO_COS := cos(ISO_ANGLE)
const ISO_SIN := sin(ISO_ANGLE)

var max_hp: float = 100.0
var hp: float = 100.0
var is_dead: bool = false

# Legacy accessors — buff_system still writes these until commit 4 wiring is done.
# Kept as computed-stat proxies.
var damage_multiplier: float:
	get: return get_stat(&"damage")
	set(v): pass
var speed_multiplier: float:
	get: return get_stat(&"speed")
	set(v): pass
var attack_speed_multiplier: float:
	get: return get_stat(&"attack_speed")
	set(v): pass

var _base_stats := {
	&"max_hp": 100.0, &"damage": 1.0, &"speed": 1.0, &"attack_speed": 1.0,
}
var _modifiers := {
	&"max_hp": [] as Array[Dictionary],
	&"damage": [] as Array[Dictionary],
	&"speed": [] as Array[Dictionary],
	&"attack_speed": [] as Array[Dictionary],
}
var _computed_stats := {
	&"max_hp": 100.0, &"damage": 1.0, &"speed": 1.0, &"attack_speed": 1.0,
}
signal stats_changed

var _dash_timer: float = 0.0
var _dash_cooldown_timer: float = 0.0
var _dash_direction := Vector3.ZERO
var _last_move_direction := Vector3.FORWARD

signal health_changed(current_hp: float, max_hp: float)
signal player_died


func get_stat(stat_name: StringName) -> float:
	return _computed_stats.get(stat_name, 1.0)


func add_modifier(stat_name: StringName, source: StringName, type: StringName, value: float) -> void:
	if stat_name not in _modifiers:
		return
	(_modifiers[stat_name] as Array[Dictionary]).append({
		&"source": source, &"type": type, &"value": value,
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


func _recompute_stat(stat_name: StringName) -> void:
	var base: float = _base_stats.get(stat_name, 1.0)
	var additive := 0.0
	var multiplicative := 1.0
	for mod: Dictionary in _modifiers[stat_name]:
		if mod[&"type"] == &"add":
			additive += mod[&"value"]
		elif mod[&"type"] == &"multiply":
			multiplicative *= mod[&"value"]
	_computed_stats[stat_name] = (base + additive) * multiplicative
	stats_changed.emit()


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


func take_damage(amount: float) -> void:
	if is_dead:
		return
	hp = max(0.0, hp - amount)
	health_changed.emit(hp, max_hp)
	if hp <= 0.0:
		is_dead = true
		player_died.emit()


func heal(amount: float) -> void:
	if is_dead:
		return
	hp = min(max_hp, hp + amount)
	health_changed.emit(hp, max_hp)
