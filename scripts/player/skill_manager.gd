extends Node

## Child of Player. Manages 4 skill slots, cooldown ticking, and input handling.
## Projects mouse position to ground plane (Y=0) for skill targeting.

const SLOT_COUNT := 4
const SKILL_ACTIONS: PackedStringArray = ["skill_1", "skill_2", "skill_3", "skill_4"]

var skills: Array[Skill] = []
var cooldown_timers: PackedFloat64Array = []

var _player: CharacterBody3D
var _camera: Camera3D

signal loadout_changed


func _ready() -> void:
	_player = get_parent() as CharacterBody3D

	# Initialize with default skills
	skills.resize(SLOT_COUNT)
	skills[0] = PaintBoltSkill.new()    # LMB — red linear projectile (Splat Shot)
	skills[1] = BlueBoltSkill.new()     # RMB — blue cone spray (Frost Spray)
	skills[2] = IceWallSkill.new()      # Q   — blue wall construct (Ice Wall)
	skills[3] = QuickCoatSkill.new()    # E   — orange attack speed self-buff (Quick Coat)

	cooldown_timers.resize(SLOT_COUNT)
	cooldown_timers.fill(0.0)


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
	loadout_changed.emit()


func _try_activate(slot: int) -> void:
	if slot < 0 or slot >= SLOT_COUNT:
		return
	var skill := skills[slot]
	if not skill:
		return
	if cooldown_timers[slot] > 0.0:
		return

	var target_pos := _get_mouse_ground_position()
	skill.activate(_player, target_pos)
	cooldown_timers[slot] = skill.cooldown


func _get_mouse_ground_position() -> Vector3:
	if not _camera:
		_camera = _player.get_viewport().get_camera_3d()
	if not _camera:
		return _player.global_position

	var mouse_pos := _player.get_viewport().get_mouse_position()
	var ray_origin := _camera.project_ray_origin(mouse_pos)
	var ray_dir := _camera.project_ray_normal(mouse_pos)

	# Intersect with Y=0 ground plane
	if absf(ray_dir.y) < 0.001:
		return _player.global_position  # Ray parallel to ground
	var t := -ray_origin.y / ray_dir.y
	if t < 0.0:
		return _player.global_position  # Behind camera
	return ray_origin + ray_dir * t


func get_cooldown_fraction(slot: int) -> float:
	if slot < 0 or slot >= SLOT_COUNT or not skills[slot]:
		return 0.0
	if skills[slot].cooldown <= 0.0:
		return 0.0
	return cooldown_timers[slot] / skills[slot].cooldown
