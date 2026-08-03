extends BaseEnemy

## Ranged — the kiter, a corrupted scholar (docs/enemy-design.md). Holds its
## distance and fires. This script covers the CORRUPTED phase only; BaseEnemy
## owns the restoration lifecycle that follows it.

@export var move_speed: float = 3.0
@export var stop_distance: float = 8.0
@export var retreat_distance: float = 10.0
## Shots per second. Canon interval is 1.5s between shots
## (docs/enemy-design.md "Enemy Stats").
@export var fire_rate: float = 0.667
## Damage per projectile, canon 6 (docs/enemy-design.md). WaveManager scales
## this per wave through EnemySpawner, so it has to live on the enemy rather
## than on the projectile scene.
@export var projectile_damage: float = 6.0
@export var projectile_scene: PackedScene
## Telegraph before each shot. Inside the 1.5s canon interval, not added to
## it — the cooldown timer starts at release, so DPS is unchanged
## (docs/enemy-design.md "Damage interval").
@export var windup_duration: float = 0.35

var _fire_timer: float = 0.0
var _windup_timer: float = 0.0
var _windup_tween: Tween


func _on_ready() -> void:
	if not projectile_scene:
		projectile_scene = preload("res://scenes/enemies/enemy_projectile.tscn")


## True while the shot telegraph is playing. Tests and future VFX hooks.
func is_winding_up() -> bool:
	return _windup_timer > 0.0


func _process_hostile(delta: float) -> void:
	var to_target := _target.global_position - global_position
	to_target.y = 0.0
	var dist := to_target.length()

	# Committed to a shot: stand still, finish the wind-up, release. Aim
	# resolves at release, so the telegraph is real dodge time.
	if _windup_timer > 0.0:
		velocity = Vector3.ZERO
		_windup_timer -= delta
		if _windup_timer <= 0.0:
			_fire(to_target.normalized())
			_fire_timer = 1.0 / fire_rate
		return

	if dist > retreat_distance:
		velocity = to_target.normalized() * move_speed * _paint_speed_multiplier
		move_and_slide()
	elif dist > stop_distance:
		velocity = Vector3.ZERO
		_try_fire(delta)
	else:
		velocity = -to_target.normalized() * move_speed * 0.5 * _paint_speed_multiplier
		move_and_slide()
		_try_fire(delta)


func _try_fire(delta: float) -> void:
	_fire_timer -= delta
	if _fire_timer <= 0.0:
		_start_windup()


## Telegraph: rear up tall before the shot (.claude/rules/ai-code.md —
## telegraph intentions; owner playtest round 3, states unreadable).
## Distinct on purpose: the blob squashes DOWN to lunge, a ranged
## stretches UP to shoot.
func _start_windup() -> void:
	_windup_timer = windup_duration
	if _mesh:
		if _windup_tween and _windup_tween.is_valid():
			_windup_tween.kill()
		_windup_tween = create_tween()
		_windup_tween.tween_property(
			_mesh, "scale", Vector3(0.85, 1.3, 0.85), windup_duration
		)


func _fire(direction: Vector3) -> void:
	if _mesh:
		if _windup_tween and _windup_tween.is_valid():
			_windup_tween.kill()
		_windup_tween = create_tween()
		_windup_tween.tween_property(_mesh, "scale", Vector3.ONE, 0.12)
	if not projectile_scene:
		return
	var proj := projectile_scene.instantiate() as Node3D
	get_tree().current_scene.add_child(proj)
	proj.global_position = global_position + Vector3(0, 0.5, 0)
	if "damage" in proj:
		proj.damage = projectile_damage
	if proj.has_method("setup"):
		proj.setup(direction)
