class_name CameraRig
extends Node3D

## Follows the player and carries the screen shake. Shake is trauma-based:
## hits add trauma, trauma drains over time, and the rendered offset is
## trauma² — so small hits barely register and big ones land hard
## (docs/spell-system-design.md "Game Feel Escalation").
##
## The offset goes through Camera3D.h_offset/v_offset, which shift the
## frame without touching the rig transform — the follow lerp and look_at
## never fight the shake.
##
## Usage (normally via ImpactFeel):
##   CameraRig.instance.add_trauma(0.3)

@export var follow_target: NodePath
@export var follow_speed: float = 5.0
@export var offset := Vector3(10.6, 15.0, 10.6)
## Frame displacement in world units at full trauma. The 20-unit ortho
## frame keeps this small — 0.55 is already violent.
@export var shake_max_offset: float = 0.55
## Trauma drained per second: a full-trauma shake settles in ~0.4s.
@export var shake_decay: float = 2.6

## The one live rig, for ImpactFeel. Set in _ready, cleared on exit.
static var instance: CameraRig

var _target: Node3D
var _camera: Camera3D
var _trauma: float = 0.0


func _ready() -> void:
	instance = self
	if follow_target:
		_target = get_node(follow_target)
	_camera = $Camera3D as Camera3D


func _exit_tree() -> void:
	if instance == self:
		instance = null


## Adds trauma (0-1, clamped). The accessibility screen_shake setting
## (0-100) scales it here at add time, so a mid-run settings change
## applies to the very next hit (save-and-settings.md §3.4).
func add_trauma(amount: float) -> void:
	var setting := 100
	if SaveManager:
		setting = int(SaveManager.get_setting("accessibility", "screen_shake", 100))
	_trauma = clampf(_trauma + amount * float(setting) / 100.0, 0.0, 1.0)


func _physics_process(delta: float) -> void:
	if not _target:
		return
	var target_pos := _target.global_position + offset
	global_position = global_position.lerp(target_pos, follow_speed * delta)

	# Always look at the player
	if _camera:
		_camera.look_at(_target.global_position, Vector3.UP)
	_apply_shake(delta)


func _apply_shake(delta: float) -> void:
	if not _camera:
		return
	if _trauma <= 0.0:
		if _camera.h_offset != 0.0 or _camera.v_offset != 0.0:
			_camera.h_offset = 0.0
			_camera.v_offset = 0.0
		return
	_trauma = maxf(_trauma - shake_decay * delta, 0.0)
	var strength := _trauma * _trauma * shake_max_offset
	_camera.h_offset = randf_range(-strength, strength)
	_camera.v_offset = randf_range(-strength, strength)
