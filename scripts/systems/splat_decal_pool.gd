class_name SplatDecalPool
extends Node3D

## Pooled Decal splats: paint lands on walls, pillars, props and enemies.
## Implements docs/paint-tech.md "OWNER RULING 2026-08-03" and the round-3
## owner direction: splat placement comes from real physics.
##
## Every impact throws 6-12 CPU droplets seeded from the hit direction. Each
## droplet is stepped with gravity and one raycast per physics frame; where a
## droplet actually lands it leaves one SMALL mark — a decal on walls, props
## and enemies, or a tiny grid stamp on the floor (same contract as
## splatter()'s old flung droplets, which this system replaces). Ground and
## wall marks come from the same trajectories, so splash continuity across
## the floor/wall seam is automatic. A MultiMesh renders the droplets in
## flight, so the spray the player sees IS the simulation that places the
## marks — nothing is approximated.
##
## Visual authority stays split as before: the logical grid in PaintManager
## is the sole gameplay authority; decals never touch it. Droplet floor
## landings DO write tiny logical discs — exactly what the flung-droplet
## loop in splatter() wrote before this replaced it.
##
## Skills never call this directly — they go through PaintManager:
##   PaintManager.splatter(pos, color, radius, logical, hit_normal, hit_body)

const POOL_SIZE := 1024
## Impacts buffered between physics frames. Overflow drops silently — this
## layer is cosmetic and must never stall gameplay.
const IMPACT_QUEUE_SIZE := 64

## enemies (2) | world (4). Player (1) never catches splats.
const SPLAT_COLLISION_MASK := 6

## Surfaces facing this far up are floor — the ground plane already renders
## the grid's paint there, so the pool never decals them.
const FLOOR_NORMAL_Y := 0.85
## A spot already carrying a same-colour decal (within this fraction of that
## decal's half-size, squared) spawns nothing. Repeated hits on the same wall
## saturate coverage instead of churning the pool — this is what keeps old
## splats from visibly disappearing mid-run.
const DEDUP_FACTOR := 0.36
## Floor on the dedup distance (squared), so tiny droplets still block
## near-identical droplets instead of stacking forever.
const DEDUP_MIN_DIST_SQ := 0.09

# --- Droplet ballistics (owner direction 2026-08-03: real physics) ---
const DROPLET_COUNT_MIN := 6
const DROPLET_COUNT_MAX := 12
## Live droplets across all impacts. Overflow spawns nothing — cosmetic.
const MAX_DROPLETS := 256
const DROPLET_GRAVITY := 20.0
const DROPLET_SPEED_MIN := 2.2
const DROPLET_SPEED_MAX := 5.0
const DROPLET_UP_MIN := 1.6
const DROPLET_UP_MAX := 4.2
## Off-surface sprays keep most of their sideways energy; the up-kick is
## for out-of-ground bursts, wall sprays get 40% of it.
const DROPLET_WALL_UP_FACTOR := 0.4
## Safety: a droplet that never contacts anything dies here.
const DROPLET_MAX_LIFETIME := 1.5
## Spawn lift off the impact surface, so the first segment cannot re-hit it.
const DROPLET_SPAWN_LIFT := 0.25
## Rendered quad size of a droplet in flight. Legibility floor for the ortho
## size-20 camera: 0.22 u ≈ 12 px of screen height — at 0.1 u the whole spray
## rendered ~5 px per droplet and went unseen (owner playtest round 4).
const DROPLET_VISUAL_SIZE := 0.22

# --- Mark sizes: splotches much smaller (owner round 3) ---
## Direct known-surface hit — the projectile itself stopping on a wall.
const WORLD_SPLAT_MIN := 0.3
const WORLD_SPLAT_MAX := 0.7
## A single droplet landing on a wall or prop.
const DROPLET_DECAL_MIN := 0.12
const DROPLET_DECAL_MAX := 0.3
## A single droplet landing on the floor — logical grid stamp radius.
const DROPLET_STAMP_MIN := 0.12
const DROPLET_STAMP_MAX := 0.28
## Projection depth along the surface normal. Shallow, so a wall splat barely
## clips the floor at the wall base.
const WORLD_PROJECT_DEPTH := 0.8

const MAX_PER_ENEMY := 6
## Direct hit on an enemy body.
const ENEMY_SPLAT_MIN := 0.45
const ENEMY_SPLAT_MAX := 0.8
## A stray droplet landing on an enemy.
const DROPLET_ENEMY_MIN := 0.2
const DROPLET_ENEMY_MAX := 0.4
## Deep enough to wrap a blob body from the hit side.
const ENEMY_PROJECT_DEPTH := 1.0
## Attach no lower than this on the body, so the splat sits on the torso
## rather than under the feet.
const ENEMY_ATTACH_MIN_HEIGHT := 0.25

## Fades the decal where the receiving surface faces away from the
## projection, so a splat never smears across a perpendicular corner.
const NORMAL_FADE := 0.3

## Corrupted-decal tint — the ground compositor's exact formula and defaults
## (shaders/canvas_paint_composite.gdshader): desaturate toward Rec. 601
## luma, darken, add the oily sheen. Decals and ground must read as the same
## corruption; change the shader, change these.
const CORRUPT_DESATURATE := 0.35
const CORRUPT_DARKEN := 0.45
const CORRUPT_SHEEN := Vector3(0.06, 0.03, 0.08)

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
var _q_logical := PackedInt32Array()
var _q_collider := PackedInt64Array()
var _q_count := 0

# Live droplets, compacted swap-with-last. Pre-allocated packed arrays.
var _drop_pos := PackedVector3Array()
var _drop_vel := PackedVector3Array()
var _drop_color := PackedColorArray()
var _drop_logical := PackedInt32Array()
var _drop_age := PackedFloat32Array()
var _drop_count := 0
var _droplet_mm: MultiMesh

var _ray_query: PhysicsRayQueryParameters3D

# World-decal mirror for the dedup scan. Packed arrays, because walking 1024
# Decal object properties in GDScript cost 17-34 ms per worst-case queue
# drain; the packed mirror brings the same drain to 3.8-7.7 ms (measured
# 2026-08-03, 64 impacts between two walls against a ~400-decal pool).
var _slot_world := PackedByteArray()
var _slot_pos := PackedVector3Array()
var _slot_color := PackedColorArray()
var _slot_threshold_sq := PackedFloat32Array()
## 1 = already tinted by corrupt_radius — corruption applies once per decal.
var _slot_corrupt := PackedByteArray()


func _ready() -> void:
	_q_pos.resize(IMPACT_QUEUE_SIZE)
	_q_normal.resize(IMPACT_QUEUE_SIZE)
	_q_radius.resize(IMPACT_QUEUE_SIZE)
	_q_color.resize(IMPACT_QUEUE_SIZE)
	_q_logical.resize(IMPACT_QUEUE_SIZE)
	_q_collider.resize(IMPACT_QUEUE_SIZE)
	_follow_targets.resize(POOL_SIZE)
	_follow_offsets.resize(POOL_SIZE)
	_follow_ids.resize(POOL_SIZE)
	_slot_world.resize(POOL_SIZE)
	_slot_pos.resize(POOL_SIZE)
	_slot_color.resize(POOL_SIZE)
	_slot_threshold_sq.resize(POOL_SIZE)
	_slot_corrupt.resize(POOL_SIZE)
	_drop_pos.resize(MAX_DROPLETS)
	_drop_vel.resize(MAX_DROPLETS)
	_drop_color.resize(MAX_DROPLETS)
	_drop_logical.resize(MAX_DROPLETS)
	_drop_age.resize(MAX_DROPLETS)
	for i in POOL_SIZE:
		var decal := Decal.new()
		decal.visible = false
		decal.normal_fade = NORMAL_FADE
		add_child(decal)
		_decals.append(decal)
	_ray_query = PhysicsRayQueryParameters3D.new()
	_ray_query.collision_mask = SPLAT_COLLISION_MASK
	_setup_droplet_visual()


## The droplets the player sees are the simulated ones: one MultiMesh
## instance per live droplet, updated every physics frame.
func _setup_droplet_visual() -> void:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	material.vertex_color_use_as_albedo = true
	var quad := QuadMesh.new()
	quad.size = Vector2(DROPLET_VISUAL_SIZE, DROPLET_VISUAL_SIZE)
	quad.material = material
	_droplet_mm = MultiMesh.new()
	_droplet_mm.transform_format = MultiMesh.TRANSFORM_3D
	_droplet_mm.use_colors = true
	_droplet_mm.mesh = quad
	_droplet_mm.instance_count = MAX_DROPLETS
	_droplet_mm.visible_instance_count = 0
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = _droplet_mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)


## Record one paint impact. hit_normal ZERO means the surface is unknown
## (ground burst); a non-null hit_body that is an enemy gets an attached
## splat. logical_color is what droplet floor-landings write to the grid.
## Called by PaintManager.splatter()/stamp().
##
##   pool.queue_impact(pos, Color.RED, 2.0, PaintManager.PaintColor.RED, wall_normal, null)
func queue_impact(
	pos: Vector3, color: Color, radius: float, logical_color: int,
	hit_normal: Vector3, hit_body: Node
) -> void:
	if _q_count >= IMPACT_QUEUE_SIZE:
		return
	_q_pos[_q_count] = pos
	_q_normal[_q_count] = hit_normal
	_q_radius[_q_count] = radius
	_q_color[_q_count] = color
	_q_logical[_q_count] = logical_color
	_q_collider[_q_count] = hit_body.get_instance_id() if hit_body else 0
	_q_count += 1


## Hide every decal and drop all attachments and droplets — a new run
## starts on bare walls.
func clear_all() -> void:
	for i in POOL_SIZE:
		_decals[i].visible = false
		_slot_world[i] = 0
		_slot_corrupt[i] = 0
		_release_follow(i)
	_q_count = 0
	_next = 0
	_drop_count = 0
	if _droplet_mm:
		_droplet_mm.visible_instance_count = 0


## Hide every decal — wall, prop and enemy-attached — inside the XZ disc.
## Same footprint geometry as the grid ops: a disc in XZ, full height.
## PaintManager.erase_radius forwards here so paint removal (Megablob
## vacuum, boss erasure) reads on every surface, not just the floor (#103).
##
##   pool.erase_radius(megablob.global_position, vacuum_radius)
func erase_radius(center: Vector3, radius: float) -> void:
	var r_sq := radius * radius
	for i in POOL_SIZE:
		var decal := _decals[i]
		if not decal.visible:
			continue
		var dx := decal.global_position.x - center.x
		var dz := decal.global_position.z - center.z
		if dx * dx + dz * dz > r_sq:
			continue
		decal.visible = false
		_slot_world[i] = 0
		_slot_corrupt[i] = 0
		_release_follow(i)


## Tint every decal inside the XZ disc to the corrupted look, once per decal
## — corruption does not stack. Never spawns decals, matching the grid rule
## that corruption only inverts existing paint. PaintManager.corrupt_radius
## forwards here (M3 Corruptor inversion, #103).
##
##   pool.corrupt_radius(corruptor.global_position, invert_radius)
func corrupt_radius(center: Vector3, radius: float) -> void:
	var r_sq := radius * radius
	for i in POOL_SIZE:
		var decal := _decals[i]
		if not decal.visible or _slot_corrupt[i] == 1:
			continue
		var dx := decal.global_position.x - center.x
		var dz := decal.global_position.z - center.z
		if dx * dx + dz * dz > r_sq:
			continue
		var c := decal.modulate
		# Rec. 601 luma, matching the compositor shader.
		var luma := c.r * 0.299 + c.g * 0.587 + c.b * 0.114
		var sick := Color(
			lerpf(c.r, luma, CORRUPT_DESATURATE) * CORRUPT_DARKEN + CORRUPT_SHEEN.x,
			lerpf(c.g, luma, CORRUPT_DESATURATE) * CORRUPT_DARKEN + CORRUPT_SHEEN.y,
			lerpf(c.b, luma, CORRUPT_DESATURATE) * CORRUPT_DARKEN + CORRUPT_SHEEN.z,
			c.a
		)
		decal.modulate = sick
		_slot_corrupt[i] = 1
		# Dedup must track the tinted colour, so the original colour can be
		# painted back over the corrupted spot.
		if _slot_world[i] == 1:
			_slot_color[i] = sick


## Live decal count. Test/debug introspection.
func active_count() -> int:
	var count := 0
	for decal in _decals:
		if decal.visible:
			count += 1
	return count


## Droplets currently in flight. Test/debug introspection.
func droplet_count() -> int:
	return _drop_count


## Decals currently attached to the body. Test/debug introspection.
func follow_count(body: Node3D) -> int:
	return _follow_counts.get(body.get_instance_id(), 0)


## Decals attached to any body. Test/debug introspection.
func follow_total() -> int:
	var total := 0
	for id in _follow_counts:
		total += _follow_counts[id]
	return total


func _physics_process(delta: float) -> void:
	if _q_count > 0:
		for i in _q_count:
			_process_impact(
				_q_pos[i], _q_normal[i], _q_radius[i], _q_color[i],
				_q_logical[i], _q_collider[i]
			)
		_q_count = 0
	if _drop_count > 0:
		_step_droplets(get_world_3d().direct_space_state, delta)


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
	pos: Vector3, normal: Vector3, radius: float, color: Color,
	logical: int, collider_id: int
) -> void:
	# Direct hit the caller told us about.
	if collider_id != 0:
		var body := instance_from_id(collider_id) as Node3D
		if is_instance_valid(body) and body.is_in_group("enemies"):
			_attach_to_enemy(body, pos, color, ENEMY_SPLAT_MIN, ENEMY_SPLAT_MAX)
	var struck_wall := normal.length_squared() > 0.5 and normal.y < FLOOR_NORMAL_Y
	if struck_wall:
		# The impact point itself is real physics — the projectile stopped
		# here. One modest splat at the exact contact.
		var side := (
			randf_range(WORLD_SPLAT_MIN, WORLD_SPLAT_MAX)
			* clampf(radius * 0.5, 0.7, 1.3)
		)
		_place_world_decal(
			pos + normal * 0.01, _basis_from_normal(normal, PI),
			Vector3(side, WORLD_PROJECT_DEPTH, side), color
		)
	_spawn_droplets(pos, normal if struck_wall else Vector3.ZERO, radius, color, logical)


## Throw 6-12 droplets from the impact. A known surface sprays them off its
## normal; a ground burst throws them out and up.
func _spawn_droplets(
	pos: Vector3, surface_normal: Vector3, radius: float, color: Color, logical: int
) -> void:
	var off_surface := surface_normal != Vector3.ZERO
	var origin := pos + (
		surface_normal * DROPLET_SPAWN_LIFT if off_surface
		else Vector3.UP * DROPLET_SPAWN_LIFT
	)
	var speed_scale := clampf(radius * 0.5, 0.7, 1.6)
	var up_factor := DROPLET_WALL_UP_FACTOR if off_surface else 1.0
	for _i in randi_range(DROPLET_COUNT_MIN, DROPLET_COUNT_MAX):
		if _drop_count >= MAX_DROPLETS:
			return
		var dir: Vector3
		if off_surface:
			dir = (surface_normal + _random_unit() * 0.8).normalized()
		else:
			var angle := randf() * TAU
			dir = Vector3(cos(angle), 0.0, sin(angle))
		var vel := dir * randf_range(DROPLET_SPEED_MIN, DROPLET_SPEED_MAX) * speed_scale
		vel.y += randf_range(DROPLET_UP_MIN, DROPLET_UP_MAX) * speed_scale * up_factor
		var i := _drop_count
		_drop_pos[i] = origin
		_drop_vel[i] = vel
		_drop_color[i] = color
		_drop_logical[i] = logical
		_drop_age[i] = 0.0
		_droplet_mm.set_instance_color(i, color)
		_droplet_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, origin))
		_drop_count += 1


## Ballistic step: gravity, then one raycast along this frame's travel.
## Contact places exactly one small mark at the contact point.
func _step_droplets(space: PhysicsDirectSpaceState3D, delta: float) -> void:
	var i := 0
	while i < _drop_count:
		var vel := _drop_vel[i] + Vector3.DOWN * DROPLET_GRAVITY * delta
		var from := _drop_pos[i]
		var to := from + vel * delta
		_ray_query.from = from
		_ray_query.to = to
		var hit := space.intersect_ray(_ray_query)
		if not hit.is_empty():
			_land_droplet(hit, _drop_color[i], _drop_logical[i])
			_kill_droplet(i)
			continue
		var age := _drop_age[i] + delta
		if age >= DROPLET_MAX_LIFETIME:
			_kill_droplet(i)
			continue
		_drop_pos[i] = to
		_drop_vel[i] = vel
		_drop_age[i] = age
		_droplet_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, to))
		i += 1
	_droplet_mm.visible_instance_count = _drop_count


func _land_droplet(hit: Dictionary, color: Color, logical: int) -> void:
	var body := hit["collider"] as Node3D
	var contact := hit["position"] as Vector3
	if body and body.is_in_group("enemies"):
		_attach_to_enemy(body, contact, color, DROPLET_ENEMY_MIN, DROPLET_ENEMY_MAX)
		return
	var normal := hit["normal"] as Vector3
	if normal.y >= FLOOR_NORMAL_Y:
		# Floor belongs to the grid: a tiny logical stamp at the landing
		# point — the physics successor of splatter()'s flung droplets.
		PaintManager.droplet_land(
			contact, color, randf_range(DROPLET_STAMP_MIN, DROPLET_STAMP_MAX), logical
		)
		return
	var side := randf_range(DROPLET_DECAL_MIN, DROPLET_DECAL_MAX)
	_place_world_decal(
		contact + normal * 0.01, _basis_from_normal(normal, PI),
		Vector3(side, WORLD_PROJECT_DEPTH, side), color
	)


## Swap-with-last compaction. `last` is always unstepped this frame, so the
## moved droplet gets its step when the loop revisits index i.
func _kill_droplet(i: int) -> void:
	var last := _drop_count - 1
	_drop_pos[i] = _drop_pos[last]
	_drop_vel[i] = _drop_vel[last]
	_drop_color[i] = _drop_color[last]
	_drop_logical[i] = _drop_logical[last]
	_drop_age[i] = _drop_age[last]
	_droplet_mm.set_instance_color(i, _drop_color[i])
	_droplet_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, _drop_pos[i]))
	_drop_count = last


func _random_unit() -> Vector3:
	var v := Vector3(
		randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)
	)
	return Vector3.UP if v.length_squared() < 0.001 else v.normalized()


## Returns false when the spot is already covered (dedup) and nothing spawned.
func _place_world_decal(
	center: Vector3, orientation: Basis, size: Vector3, color: Color
) -> bool:
	if _covered_by_existing(center, color):
		return false
	var idx := _acquire()
	var decal := _decals[idx]
	decal.size = size
	decal.global_transform = Transform3D(orientation, center)
	_style(decal, color)
	var half := size.x * 0.5
	_slot_world[idx] = 1
	_slot_pos[idx] = center
	_slot_color[idx] = color
	_slot_threshold_sq[idx] = maxf(half * half * DEDUP_FACTOR, DEDUP_MIN_DIST_SQ)
	return true


func _covered_by_existing(pos: Vector3, color: Color) -> bool:
	for i in POOL_SIZE:
		if _slot_world[i] == 0:
			continue
		if _slot_color[i] != color:
			continue
		if _slot_pos[i].distance_squared_to(pos) < _slot_threshold_sq[i]:
			return true
	return false


func _attach_to_enemy(
	body: Node3D, hit_pos: Vector3, color: Color, size_lo: float, size_hi: float
) -> void:
	var id := body.get_instance_id()
	if _follow_counts.get(id, 0) >= MAX_PER_ENEMY:
		return
	var idx := _acquire()
	var decal := _decals[idx]
	var outward := hit_pos - body.global_position
	outward.y = 0.0
	outward = Vector3.BACK if outward.length_squared() < 0.001 else outward.normalized()
	var side := randf_range(size_lo, size_hi)
	decal.size = Vector3(side, ENEMY_PROJECT_DEPTH, side)
	var anchor := Vector3(
		hit_pos.x,
		maxf(hit_pos.y, body.global_position.y + ENEMY_ATTACH_MIN_HEIGHT),
		hit_pos.z
	)
	decal.global_transform = Transform3D(_basis_from_normal(outward, PI), anchor)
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
	_slot_world[idx] = 0
	_slot_corrupt[idx] = 0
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
## local +Y is the surface normal. spin_jitter rotates around the normal.
func _basis_from_normal(normal: Vector3, spin_jitter: float) -> Basis:
	var y := normal.normalized()
	var x := y.cross(Vector3.UP)
	x = Vector3.RIGHT if x.length_squared() < 0.001 else x.normalized()
	return Basis(x, y, x.cross(y)).rotated(y, randf_range(-spin_jitter, spin_jitter))


func _style(decal: Decal, color: Color) -> void:
	if brushes.is_empty():
		return
	decal.texture_albedo = brushes[randi() % brushes.size()]
	decal.modulate = color
	decal.visible = true
