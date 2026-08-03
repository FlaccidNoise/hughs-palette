class_name SplatDecalPool
extends Node3D

## Pooled Decal splats: paint lands on walls, pillars, props and enemies.
## Implements docs/paint-tech.md "OWNER RULING 2026-08-03".
##
## Visual only. The logical grid in PaintManager stays the sole gameplay
## authority — this pool never reads or writes it. PaintManager owns one
## instance and forwards every splatter()/stamp() here as an impact. Each
## impact spawns at most a handful of Decals: a direct one when the caller
## knows what it hit, plus short probe rays that find nearby geometry. When
## the pool wraps, the oldest decal is recycled.
##
## Skills never call this directly — they go through PaintManager:
##   PaintManager.splatter(pos, color, radius, logical, hit_normal, hit_body)

const POOL_SIZE := 256
## Impacts buffered between physics frames. Overflow drops silently — this
## layer is cosmetic and must never stall gameplay.
const IMPACT_QUEUE_SIZE := 64

const PROBE_RAY_COUNT := 8
## Probe origin lift keeps horizontal rays from skimming the floor plane.
const PROBE_HEIGHT := 0.35
const PROBE_MIN_LENGTH := 1.5
const PROBE_MAX_LENGTH := 6.0
const PROBE_LENGTH_SCALE := 1.5
## enemies (2) | world (4). Player (1) never catches splats.
const PROBE_COLLISION_MASK := 6

## Surfaces facing this far up are floor — the ground plane already renders
## the grid's paint there, so the pool skips them.
const FLOOR_NORMAL_Y := 0.85
## Consecutive world decals closer than this collapse into one, so repeated
## stamps against the same wall (paint trails, zone ticks) do not churn
## through the pool.
const MIN_WORLD_SPACING := 0.35

const WORLD_SIZE_MIN := 0.6
const WORLD_SIZE_MAX := 4.0
const WORLD_SIZE_SCALE_LO := 0.5
const WORLD_SIZE_SCALE_HI := 0.9
## Projection depth along the surface normal. Shallow, so a wall splat barely
## clips the floor at the wall base.
const WORLD_PROJECT_DEPTH := 0.8

const MAX_PER_ENEMY := 6
const ENEMY_SPLAT_MIN := 0.45
const ENEMY_SPLAT_MAX := 0.8
## Deep enough to wrap a blob body from the hit side.
const ENEMY_PROJECT_DEPTH := 1.0
## Attach no lower than this on the body, so the splat sits on the torso
## rather than under the feet.
const ENEMY_ATTACH_MIN_HEIGHT := 0.25

## Fades the decal where the receiving surface faces away from the
## projection, so a splat never smears across a perpendicular corner.
const NORMAL_FADE := 0.3

## White splat silhouettes, injected by PaintManager — the same set the
## ground render uses, so on-geometry splats match the floor's look.
var brushes: Array[Texture2D] = []

var _decals: Array[Decal] = []
var _next := 0

# Follow bookkeeping — decals attached to enemies track the body by stored
# local offset. No reparenting: the enemy's queue_free can never take a
# pooled node with it.
var _follow_targets: Array[Node3D] = []
var _follow_offsets: Array[Transform3D] = []
var _follow_ids := PackedInt64Array()
var _follow_counts := {}

# Impact queue — filled by queue_impact(), drained in _physics_process where
# space-state queries are legal. Pre-allocated (engine-code.md zero-alloc).
var _q_pos := PackedVector3Array()
var _q_normal := PackedVector3Array()
var _q_radius := PackedFloat32Array()
var _q_color := PackedColorArray()
var _q_collider := PackedInt64Array()
var _q_count := 0

var _ray_query: PhysicsRayQueryParameters3D
var _probe_dirs := PackedVector3Array()
var _last_world_pos := Vector3.INF


func _ready() -> void:
	_q_pos.resize(IMPACT_QUEUE_SIZE)
	_q_normal.resize(IMPACT_QUEUE_SIZE)
	_q_radius.resize(IMPACT_QUEUE_SIZE)
	_q_color.resize(IMPACT_QUEUE_SIZE)
	_q_collider.resize(IMPACT_QUEUE_SIZE)
	_follow_targets.resize(POOL_SIZE)
	_follow_offsets.resize(POOL_SIZE)
	_follow_ids.resize(POOL_SIZE)
	for i in POOL_SIZE:
		var decal := Decal.new()
		decal.visible = false
		decal.normal_fade = NORMAL_FADE
		add_child(decal)
		_decals.append(decal)
	for i in PROBE_RAY_COUNT:
		var angle := TAU * float(i) / float(PROBE_RAY_COUNT)
		_probe_dirs.append(Vector3(cos(angle), 0.0, sin(angle)))
	_ray_query = PhysicsRayQueryParameters3D.new()
	_ray_query.collision_mask = PROBE_COLLISION_MASK


## Record one paint impact. hit_normal ZERO means the surface is unknown and
## only the probe runs; a non-null hit_body that is an enemy gets an attached
## splat. Called by PaintManager.splatter()/stamp().
##
##   pool.queue_impact(pos, Color.RED, 2.0, wall_normal, null)
func queue_impact(
	pos: Vector3, color: Color, radius: float, hit_normal: Vector3, hit_body: Node
) -> void:
	if _q_count >= IMPACT_QUEUE_SIZE:
		return
	_q_pos[_q_count] = pos
	_q_normal[_q_count] = hit_normal
	_q_radius[_q_count] = radius
	_q_color[_q_count] = color
	_q_collider[_q_count] = hit_body.get_instance_id() if hit_body else 0
	_q_count += 1


## Hide every decal and drop all attachments — a new run starts on bare walls.
func clear_all() -> void:
	for i in POOL_SIZE:
		_decals[i].visible = false
		_release_follow(i)
	_q_count = 0
	_next = 0
	_last_world_pos = Vector3.INF


## Live decal count. Test/debug introspection.
func active_count() -> int:
	var count := 0
	for decal in _decals:
		if decal.visible:
			count += 1
	return count


## Decals currently attached to the body. Test/debug introspection.
func follow_count(body: Node3D) -> int:
	return _follow_counts.get(body.get_instance_id(), 0)


## Decals attached to any body. Test/debug introspection.
func follow_total() -> int:
	var total := 0
	for id in _follow_counts:
		total += _follow_counts[id]
	return total


func _physics_process(_delta: float) -> void:
	if _q_count == 0:
		return
	var space := get_world_3d().direct_space_state
	for i in _q_count:
		_process_impact(space, _q_pos[i], _q_normal[i], _q_radius[i], _q_color[i], _q_collider[i])
	_q_count = 0


func _process(_delta: float) -> void:
	# Attached decals follow their body — position and rotation both, via the
	# stored local offset. A freed body releases its decals here.
	for i in POOL_SIZE:
		if _follow_ids[i] == 0:
			continue
		var target := _follow_targets[i]
		if not is_instance_valid(target):
			_decals[i].visible = false
			_release_follow(i)
			continue
		_decals[i].global_transform = target.global_transform * _follow_offsets[i]


func _process_impact(
	space: PhysicsDirectSpaceState3D,
	pos: Vector3, normal: Vector3, radius: float, color: Color, collider_id: int
) -> void:
	# Direct hit the caller told us about.
	if collider_id != 0:
		var body := instance_from_id(collider_id) as Node3D
		if is_instance_valid(body) and body.is_in_group("enemies"):
			_attach_to_enemy(body, pos, color)
	if normal.length_squared() > 0.5 and normal.y < FLOOR_NORMAL_Y:
		_spawn_world_decal(pos, normal, radius, color)

	# Probe for nearby geometry the burst sprayed onto.
	var length := clampf(radius * PROBE_LENGTH_SCALE, PROBE_MIN_LENGTH, PROBE_MAX_LENGTH)
	var origin := pos + Vector3.UP * PROBE_HEIGHT
	_ray_query.from = origin
	for d in PROBE_RAY_COUNT:
		_ray_query.to = origin + _probe_dirs[d] * length
		var hit := space.intersect_ray(_ray_query)
		if hit.is_empty():
			continue
		var body := hit["collider"] as Node3D
		if body.is_in_group("enemies"):
			_attach_to_enemy(body, hit["position"], color)
		elif (hit["normal"] as Vector3).y < FLOOR_NORMAL_Y:
			_spawn_world_decal(hit["position"], hit["normal"], radius, color)


func _spawn_world_decal(pos: Vector3, normal: Vector3, radius: float, color: Color) -> void:
	if pos.distance_to(_last_world_pos) < MIN_WORLD_SPACING:
		return
	_last_world_pos = pos
	var idx := _acquire()
	var decal := _decals[idx]
	var side := clampf(
		radius * randf_range(WORLD_SIZE_SCALE_LO, WORLD_SIZE_SCALE_HI),
		WORLD_SIZE_MIN, WORLD_SIZE_MAX
	)
	decal.size = Vector3(side, WORLD_PROJECT_DEPTH, side)
	decal.global_transform = Transform3D(_basis_from_normal(normal), pos + normal * 0.01)
	_style(decal, color)


func _attach_to_enemy(body: Node3D, hit_pos: Vector3, color: Color) -> void:
	var id := body.get_instance_id()
	if _follow_counts.get(id, 0) >= MAX_PER_ENEMY:
		return
	var idx := _acquire()
	var decal := _decals[idx]
	var outward := hit_pos - body.global_position
	outward.y = 0.0
	outward = Vector3.BACK if outward.length_squared() < 0.001 else outward.normalized()
	var side := randf_range(ENEMY_SPLAT_MIN, ENEMY_SPLAT_MAX)
	decal.size = Vector3(side, ENEMY_PROJECT_DEPTH, side)
	var anchor := Vector3(
		hit_pos.x,
		maxf(hit_pos.y, body.global_position.y + ENEMY_ATTACH_MIN_HEIGHT),
		hit_pos.z
	)
	decal.global_transform = Transform3D(_basis_from_normal(outward), anchor)
	_style(decal, color)
	_follow_targets[idx] = body
	_follow_offsets[idx] = body.global_transform.affine_inverse() * decal.global_transform
	_follow_ids[idx] = id
	_follow_counts[id] = _follow_counts.get(id, 0) + 1


## Next pool slot, recycling whatever it held. The ring order IS the age
## order, so wrapping always evicts the oldest splat.
func _acquire() -> int:
	var idx := _next
	_next = (_next + 1) % POOL_SIZE
	_release_follow(idx)
	return idx


func _release_follow(idx: int) -> void:
	var id := _follow_ids[idx]
	if id == 0:
		return
	_follow_ids[idx] = 0
	_follow_targets[idx] = null
	var count: int = _follow_counts.get(id, 0) - 1
	if count <= 0:
		_follow_counts.erase(id)
	else:
		_follow_counts[id] = count


## Decals project along local -Y, so the splat lands flat on the surface when
## local +Y is the surface normal. Random spin around the normal adds variety.
func _basis_from_normal(normal: Vector3) -> Basis:
	var y := normal.normalized()
	var x := y.cross(Vector3.UP)
	x = Vector3.RIGHT if x.length_squared() < 0.001 else x.normalized()
	return Basis(x, y, x.cross(y)).rotated(y, randf() * TAU)


func _style(decal: Decal, color: Color) -> void:
	if brushes.is_empty():
		return
	decal.texture_albedo = brushes[randi() % brushes.size()]
	decal.modulate = color
	decal.visible = true
