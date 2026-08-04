extends Node3D

## Player-scoped aiming. Implements docs/controller-input.md §1 (reticle), §1.4
## (soft snap), §1.5 (rest pose) and §4.3/§4.5 (ownership, cast-time
## resolution).
##
## One node owns both aim paths so aiming dies with the player and the reticle
## has something to render into:
##   * mouse — camera ray to the Y=0 ground plane (moved here from
##     skill_manager.gd:_get_mouse_ground_position()).
##   * pad — a player-relative ground offset integrated from the right stick,
##     with the speed curve, magnetism and the rest pose.
##
## Cast-time resolution is device-agnostic (§4.5): fill_context() runs the same
## range clamp, enemy snap and paint re-snap whichever device fired. Reticle
## magnetism is the only device-specific assistance and it never changes what
## is reachable.
##
## Usage:
##   targeting.set_roam_limit(10.0)          # on loadout_changed
##   targeting.fill_context(ctx, skill)      # once per cast
##   skill.activate(player, ctx)

## Reticle presentation state (§1.6). Art pass replaces the placeholder mesh.
enum State { FREE, SNAPPED_ENEMY, SNAPPED_PAINT, CLAMPED }

const AIM_LEFT := &"aim_left"
const AIM_RIGHT := &"aim_right"
const AIM_UP := &"aim_up"
const AIM_DOWN := &"aim_down"

## Same isometric rotation player.gd applies to movement, so pushing the stick
## toward a screen corner moves the reticle toward that corner (§1.1).
const ISO_ANGLE := deg_to_rad(-45.0)
const ISO_COS := cos(ISO_ANGLE)
const ISO_SIN := sin(ISO_ANGLE)

## Reticle sits above the paint layer but below anything solid.
const RETICLE_HEIGHT := 0.02

## Ceiling from §1.3 — the orthographic camera cannot show further than this.
const MAX_ROAM_LIMIT := 10.0

## Slider value that maps to the tuned 1.0x assist (§1.4).
const ASSIST_REFERENCE := 60.0

@export_group("Reticle")
@export var aim_deadzone: float = 0.15
@export var min_speed: float = 2.0
@export var curve_exponent: float = 2.0
@export var traverse_time: float = 0.75
@export var speed_floor: float = 10.0
@export var speed_ceiling: float = 18.0
@export var reticle_radius: float = 0.8

@export_group("Magnetism")
@export var snap_radius_enemy: float = 2.2
@export var snap_radius_paint: float = 3.0
@export var drag_min: float = 0.55
@export var pull_max: float = 6.0
@export var settle_threshold: float = 0.5
@export var track_window: float = 1.0
## Aim-assist strength setting, 0-100. assist = value / 60 (§1.4), so the
## shipped default of 60 is exactly 1.0x. docs/save-and-settings.md §3.3 owns
## the slider control; this doc owns its meaning.
@export_range(0.0, 100.0, 1.0) var assist_slider: float = 60.0

@export_group("Rest pose")
@export var rest_delay: float = 2.0
@export var rest_fraction: float = 0.35
@export var rest_speed: float = 12.0

@export_group("Queries")
## Enemies live on physics layer 2 (scenes/enemies/*.tscn).
@export_flags_3d_physics var enemy_collision_mask: int = 2
## Seconds between snap-candidate scans. The scan is the only allocating call
## on this path, so it runs at 10 Hz instead of every frame
## (.claude/rules/engine-code.md).
@export var snap_scan_interval: float = 0.1
@export var max_snap_results: int = 8

## Dev-only aim point (Vector3, or null when inactive). DevTools `cast.at`
## sets it around one _try_activate call so an agent can aim without a
## device; get_raw_point() returns it verbatim, so the cast still runs the
## full clamp/snap resolution. Same precedent as player.dev_invulnerable.
var dev_aim_override: Variant = null

var _player: CharacterBody3D
var _camera: Camera3D
var _reticle: MeshInstance3D
var _reticle_material: StandardMaterial3D

## Reticle position as a player-relative XZ offset, so walking never strands it.
var _offset := Vector2.ZERO
var _roam_limit: float = MAX_ROAM_LIMIT
var _aim_idle_time: float = 0.0
var _snapped_enemy: Node3D = null
var _state: int = State.FREE
var _last_aim_dir := Vector3.FORWARD
var _scan_timer: float = 0.0

# Pre-allocated query objects — reused by every scan.
var _query := PhysicsShapeQueryParameters3D.new()
var _query_shape := SphereShape3D.new()


func _ready() -> void:
	_player = get_parent() as CharacterBody3D
	_query.shape = _query_shape
	_query.collide_with_areas = false
	_query.collide_with_bodies = true
	_query.collision_mask = enemy_collision_mask
	_build_reticle()
	if InputDeviceManager:
		InputDeviceManager.device_changed.connect(_on_device_changed)


## Placeholder ring. A flat torus reads as a ring with no shader work; the art
## pass (§1.6) replaces mesh and material together.
func _build_reticle() -> void:
	var torus := TorusMesh.new()
	torus.inner_radius = reticle_radius * 0.86
	torus.outer_radius = reticle_radius

	_reticle_material = StandardMaterial3D.new()
	_reticle_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_reticle_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_reticle_material.albedo_color = Color(1.0, 1.0, 1.0, 0.6)

	_reticle = MeshInstance3D.new()
	_reticle.name = "Reticle"
	_reticle.mesh = torus
	_reticle.material_override = _reticle_material
	_reticle.top_level = true
	_reticle.visible = false
	_reticle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_reticle)


func _process(delta: float) -> void:
	if not _player or _player.is_dead:
		if _reticle:
			_reticle.visible = false
		return

	if _scan_timer > 0.0:
		_scan_timer -= delta

	if _active_device() != CastContext.Device.GAMEPAD:
		_snapped_enemy = null
		_state = State.FREE
		_reticle.visible = false
		return

	_update_reticle(delta)
	_reticle.visible = true
	_reticle.global_position = get_raw_point() + Vector3(0.0, RETICLE_HEIGHT, 0.0)
	_apply_visual_state()


## Largest cast_range among the equipped spells (§1.3). SkillManager calls this
## on loadout_changed so the sweep speed always reaches the edge in
## traverse_time.
func set_roam_limit(units: float) -> void:
	_roam_limit = clampf(units, 0.0, MAX_ROAM_LIMIT)
	_offset = _offset.limit_length(_roam_limit)


## Places the pad reticle at the mouse's current ground point so aim does not
## jump on a device switch, and clears any stale snap (§Edge Cases).
func reset() -> void:
	_snapped_enemy = null
	_aim_idle_time = 0.0
	_state = State.FREE
	if not _player:
		return
	var ground := _mouse_ground_point()
	_offset = Vector2(
		ground.x - _player.global_position.x,
		ground.z - _player.global_position.z
	).limit_length(_roam_limit)


## Unclamped aim point on the ground plane, for the reticle visual and as the
## input to fill_context(). Mouse and pad answer the same question here.
func get_raw_point() -> Vector3:
	if dev_aim_override != null:
		return dev_aim_override
	if not _player:
		return Vector3.ZERO
	if _active_device() == CastContext.Device.GAMEPAD:
		return Vector3(
			_player.global_position.x + _offset.x,
			0.0,
			_player.global_position.z + _offset.y
		)
	return _mouse_ground_point()


func get_snapped_enemy() -> Node3D:
	if _snapped_enemy and not is_instance_valid(_snapped_enemy):
		_snapped_enemy = null
	return _snapped_enemy


func get_state() -> int:
	return _state


## Resolves one cast into `ctx`. Device-agnostic by §4.5 — the range clamp, the
## enemy snap and the paint re-snap all run identically for mouse and pad, so a
## pad player and a mouse player aiming at the same point hit the same thing.
func fill_context(ctx: CastContext, skill: Skill) -> void:
	var origin := _player.global_position
	var max_range: float = skill.max_range if skill else _roam_limit

	var to_target := get_raw_point() - origin
	to_target.y = 0.0
	var target := origin + to_target.limit_length(max_range)
	target = _clamp_to_arena(target)
	target.y = 0.0

	var enemy: Node3D = null
	if skill and skill.target_filter == Skill.TargetFilter.ENEMY:
		enemy = _resolve_cast_enemy(target)

	if skill and skill.target_filter == Skill.TargetFilter.PAINT and PaintManager:
		var centroid: Vector3 = PaintManager.find_densest_color_centroid(
			target, skill.snap_paint_color, snap_radius_paint
		)
		# PaintManager signals "no such paint in range" with Vector3(NAN, NAN,
		# NAN), not the Vector3.INF controller-input.md §Dependencies names.
		if not is_nan(centroid.x):
			var to_centroid := centroid - origin
			to_centroid.y = 0.0
			target = origin + to_centroid.limit_length(max_range)
			target.y = 0.0

	var aim := target - origin
	aim.y = 0.0
	if aim.length_squared() > 0.0001:
		_last_aim_dir = aim.normalized()
	elif _last_aim_dir.length_squared() < 0.0001:
		_last_aim_dir = _player.get_last_move_direction()
	ctx.fill(target, _last_aim_dir, enemy, _active_device())


# --- Pad reticle ------------------------------------------------------------


func _update_reticle(delta: float) -> void:
	var raw := Input.get_vector(AIM_LEFT, AIM_RIGHT, AIM_UP, AIM_DOWN, aim_deadzone)
	var tilt := raw.length()

	if tilt > 0.0:
		_aim_idle_time = 0.0
	else:
		_aim_idle_time += delta

	_refresh_snap_candidate()

	var assist := assist_slider / ASSIST_REFERENCE
	var drag := 1.0
	var pull := 0.0
	var candidate_offset := Vector2.ZERO

	var candidate := get_snapped_enemy()
	if candidate:
		candidate_offset = Vector2(
			candidate.global_position.x - _player.global_position.x,
			candidate.global_position.z - _player.global_position.z
		)
		var gap := candidate_offset.distance_to(_offset)
		var weight := clampf(1.0 - gap / snap_radius_enemy, 0.0, 1.0)
		drag = lerpf(1.0, drag_min, weight * assist)
		# Pull dies at full tilt so it never fights a deliberate sweep, and goes
		# inert once the stick has been idle past the tracking window (§1.4).
		if _aim_idle_time <= track_window:
			var settle := clampf(1.0 - tilt / settle_threshold, 0.0, 1.0)
			pull = pull_max * weight * settle * assist

	if tilt > 0.0:
		var dir := _iso_rotate(raw / tilt)
		var v_max := clampf(_roam_limit / traverse_time, speed_floor, speed_ceiling)
		var speed := min_speed + (v_max - min_speed) * pow(tilt, curve_exponent)
		_offset += dir * speed * drag * delta

	if pull > 0.0:
		_offset = _offset.move_toward(candidate_offset, pull * delta)

	# One-handed play: after REST_DELAY the reticle eases ahead of the player's
	# movement direction so shots go where they run (§1.5).
	if _aim_idle_time > rest_delay:
		var move_dir: Vector3 = _player.get_last_move_direction()
		var rest := Vector2(move_dir.x, move_dir.z) * _roam_limit * rest_fraction
		_offset = _offset.move_toward(rest, rest_speed * delta)

	var clamped := _offset.limit_length(_roam_limit)
	_state = State.CLAMPED if not clamped.is_equal_approx(_offset) else State.FREE
	_offset = clamped

	var arena := _clamp_to_arena(
		Vector3(
			_player.global_position.x + _offset.x,
			0.0,
			_player.global_position.z + _offset.y
		)
	)
	_offset = Vector2(
		arena.x - _player.global_position.x,
		arena.z - _player.global_position.z
	)

	if get_snapped_enemy():
		_state = State.SNAPPED_ENEMY


## Nearest enemy to the reticle within the snap radius, ties broken toward the
## player (§1.4). Scanned at snap_scan_interval, not per frame.
func _refresh_snap_candidate() -> void:
	if _snapped_enemy and not is_instance_valid(_snapped_enemy):
		_snapped_enemy = null
	if _scan_timer > 0.0:
		return
	_scan_timer = snap_scan_interval
	_snapped_enemy = _query_nearest_enemy(get_raw_point(), snap_radius_enemy)


func _query_nearest_enemy(around: Vector3, radius: float) -> Node3D:
	var space := get_world_3d().direct_space_state
	if not space:
		return null
	_query_shape.radius = radius
	_query.collision_mask = enemy_collision_mask
	_query.transform = Transform3D(Basis.IDENTITY, around)

	var hits := space.intersect_shape(_query, max_snap_results)
	var best: Node3D = null
	var best_gap := INF
	var best_player_gap := INF
	for hit: Dictionary in hits:
		var body := hit.get("collider") as Node3D
		if not body or not body.is_in_group("enemies"):
			continue
		var gap := _flat_distance(body.global_position, around)
		var player_gap := _flat_distance(body.global_position, _player.global_position)
		if gap < best_gap or (is_equal_approx(gap, best_gap) and player_gap < best_player_gap):
			best_gap = gap
			best_player_gap = player_gap
			best = body
	return best


## Cast-time enemy resolution. Reuses the live pad snap when it still covers the
## resolved point, otherwise runs the same query the pad uses — so a mouse cast
## resolves onto the same enemy from the same point (§4.5).
func _resolve_cast_enemy(target: Vector3) -> Node3D:
	var live := get_snapped_enemy()
	if live and _flat_distance(live.global_position, target) <= snap_radius_enemy:
		return live
	return _query_nearest_enemy(target, snap_radius_enemy)


# --- Mouse ------------------------------------------------------------------


## Camera ray intersected with the Y=0 ground plane. Body moved unchanged from
## skill_manager.gd (§4.1).
func _mouse_ground_point() -> Vector3:
	if not _camera or not is_instance_valid(_camera):
		_camera = get_viewport().get_camera_3d()
	if not _camera:
		return _player.global_position

	var mouse_pos := get_viewport().get_mouse_position()
	var ray_origin := _camera.project_ray_origin(mouse_pos)
	var ray_dir := _camera.project_ray_normal(mouse_pos)

	if absf(ray_dir.y) < 0.001:
		return _player.global_position  # Ray parallel to ground
	var t := -ray_origin.y / ray_dir.y
	if t < 0.0:
		return _player.global_position  # Behind camera
	return ray_origin + ray_dir * t


# --- Helpers ----------------------------------------------------------------


func _active_device() -> int:
	if InputDeviceManager:
		return InputDeviceManager.device
	return CastContext.Device.KEYBOARD_MOUSE


func _on_device_changed(_new_device: int) -> void:
	reset()


func _iso_rotate(v: Vector2) -> Vector2:
	return Vector2(v.x * ISO_COS - v.y * ISO_SIN, v.x * ISO_SIN + v.y * ISO_COS)


func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## Arena bounds come from the paint area, which is fitted to the arena.
func _clamp_to_arena(point: Vector3) -> Vector3:
	if not PaintManager:
		return point
	var half: float = PaintManager.world_size * 0.5
	var center: Vector2 = PaintManager.world_center
	return Vector3(
		clampf(point.x, center.x - half, center.x + half),
		point.y,
		clampf(point.z, center.y - half, center.y + half)
	)


func _apply_visual_state() -> void:
	match _state:
		State.SNAPPED_ENEMY:
			_reticle_material.albedo_color = Color(1.0, 0.85, 0.35, 0.85)
			_reticle.scale = Vector3.ONE * 0.85
		State.SNAPPED_PAINT:
			_reticle_material.albedo_color = Color(0.45, 0.9, 1.0, 0.7)
			_reticle.scale = Vector3.ONE
		State.CLAMPED:
			_reticle_material.albedo_color = Color(1.0, 0.35, 0.35, 0.7)
			_reticle.scale = Vector3.ONE
		_:
			_reticle_material.albedo_color = Color(1.0, 1.0, 1.0, 0.6)
			_reticle.scale = Vector3.ONE
