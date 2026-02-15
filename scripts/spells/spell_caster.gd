extends Node3D

## Manages spell casting, cooldowns, and input for all color spells.

# Spell scenes (projectile-based spells)
@export var blue_projectile_scene: PackedScene
@export var purple_projectile_scene: PackedScene

# Cooldowns (seconds)
const YELLOW_COOLDOWN := 8.0
const GREEN_COOLDOWN := 10.0
const BLUE_COOLDOWN := 5.0
const PURPLE_COOLDOWN := 7.0
const ORANGE_COOLDOWN := 12.0

# Paint colors
const YELLOW_COLOR := Color(0.95, 0.85, 0.1, 1.0)
const GREEN_COLOR := Color(0.1, 0.85, 0.2, 1.0)
const ORANGE_COLOR := Color(0.95, 0.5, 0.05, 1.0)

# Paint radii
const YELLOW_RADIUS := 5.0
const GREEN_RADIUS := 6.0
const ORANGE_RADIUS := 5.0
const ORANGE_DAMAGE := 15.0
const ORANGE_DAMAGE_RANGE := 5.0

const ENEMY_DETECTION_RANGE := 20.0

var _cooldowns := {
	"yellow": 0.0,
	"green": 0.0,
	"blue": 0.0,
	"purple": 0.0,
	"orange": 0.0,
}

var _cooldown_maxes := {
	"yellow": YELLOW_COOLDOWN,
	"green": GREEN_COOLDOWN,
	"blue": BLUE_COOLDOWN,
	"purple": PURPLE_COOLDOWN,
	"orange": ORANGE_COOLDOWN,
}

var _player: CharacterBody3D


func _ready() -> void:
	_player = get_parent() as CharacterBody3D


func _process(delta: float) -> void:
	for spell_name: String in _cooldowns:
		_cooldowns[spell_name] = maxf(_cooldowns[spell_name] - delta, 0.0)

	if _player.is_dead:
		return

	if Input.is_action_just_pressed("spell_1"):
		_cast_yellow()
	elif Input.is_action_just_pressed("spell_2"):
		_cast_green()
	elif Input.is_action_just_pressed("spell_3"):
		_cast_blue()
	elif Input.is_action_just_pressed("spell_4"):
		_cast_purple()
	elif Input.is_action_just_pressed("spell_5"):
		_cast_orange()


func _cast_yellow() -> void:
	if _cooldowns["yellow"] > 0.0:
		return
	PaintManager.splatter(_player.global_position, YELLOW_COLOR, YELLOW_RADIUS)
	_cooldowns["yellow"] = YELLOW_COOLDOWN


func _cast_green() -> void:
	if _cooldowns["green"] > 0.0:
		return
	PaintManager.splatter(_player.global_position, GREEN_COLOR, GREEN_RADIUS)
	_cooldowns["green"] = GREEN_COOLDOWN


func _cast_blue() -> void:
	if _cooldowns["blue"] > 0.0:
		return
	var enemy := _find_nearest_enemy()
	if enemy == null:
		return
	var projectile := blue_projectile_scene.instantiate() as Node3D
	get_tree().current_scene.add_child(projectile)
	projectile.global_position = _player.global_position + Vector3(0, 0.5, 0)
	var direction := (enemy.global_position - _player.global_position)
	direction.y = 0.0
	direction = direction.normalized()
	projectile.setup(direction)
	_cooldowns["blue"] = BLUE_COOLDOWN


func _cast_purple() -> void:
	if _cooldowns["purple"] > 0.0:
		return
	var enemy := _find_nearest_enemy()
	if enemy == null:
		return
	var projectile := purple_projectile_scene.instantiate() as Node3D
	get_tree().current_scene.add_child(projectile)
	projectile.global_position = _player.global_position + Vector3(0, 0.5, 0)
	var direction := (enemy.global_position - _player.global_position)
	direction.y = 0.0
	direction = direction.normalized()
	projectile.setup(direction)
	_cooldowns["purple"] = PURPLE_COOLDOWN


func _cast_orange() -> void:
	if _cooldowns["orange"] > 0.0:
		return
	PaintManager.splatter(_player.global_position, ORANGE_COLOR, ORANGE_RADIUS)
	var enemies := get_tree().get_nodes_in_group("enemies")
	for enemy: Node3D in enemies:
		if _player.global_position.distance_to(enemy.global_position) <= ORANGE_DAMAGE_RANGE:
			enemy.take_damage(ORANGE_DAMAGE)
	_cooldowns["orange"] = ORANGE_COOLDOWN


func _find_nearest_enemy() -> Node3D:
	var enemies := get_tree().get_nodes_in_group("enemies")
	var nearest: Node3D = null
	var nearest_dist_sq := ENEMY_DETECTION_RANGE * ENEMY_DETECTION_RANGE
	for enemy: Node3D in enemies:
		var dist_sq := _player.global_position.distance_squared_to(enemy.global_position)
		if dist_sq < nearest_dist_sq:
			nearest_dist_sq = dist_sq
			nearest = enemy
	return nearest


func get_cooldown_fraction(spell_name: String) -> float:
	if spell_name not in _cooldowns or spell_name not in _cooldown_maxes:
		return 0.0
	var max_cd: float = _cooldown_maxes[spell_name]
	if max_cd <= 0.0:
		return 0.0
	return clampf(_cooldowns[spell_name] / max_cd, 0.0, 1.0)
