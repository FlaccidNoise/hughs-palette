class_name SplatDecalPool
extends Node3D

## Pooled Decal splats: paint lands on walls, pillars, props and enemies.
## Implements docs/paint-tech.md "OWNER RULING 2026-08-03" and the round-3
## owner direction: splat placement comes from real physics.
##
## One cast paints ONE splat per face it reaches (#464). The impact mark is
## sized to the same world diameter as the floor blob the same cast writes, so
## floor paint and prop paint read as one system, and it reaches below the
## prop's base to close the floor/prop seam.
##
## Every splat stays on the face it was aimed at. A splat is never allowed to
## bleed around a corner onto a perpendicular face (SURFACE_NORMAL_FADE) and
## never allowed to grow wider than the face it landed on (FACE_FILL), because
## both of those end the paint at a projector plane or a geometry edge — a
## straight line, which is the one thing paint must never draw. Corners are
## covered by giving each face its own splat instead (DEDUP_NORMAL_DOT).
##
## Every impact also throws 6-12 CPU droplets seeded from the hit direction.
## Each droplet is stepped with gravity and one raycast per physics frame;
## where a droplet actually lands it leaves one small accent mark — a decal on
## walls, props and enemies, or a tiny grid stamp on the floor. Ground and wall
## marks come from the same trajectories, so splash continuity across the
## floor/wall seam is automatic. A MultiMesh renders the droplets in flight, so
## the spray the player sees IS the simulation that places the marks — nothing
## is approximated.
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
## Ceiling on the dedup distance (squared). Impact splats are radius-sized
## now, and an uncapped threshold would let one big splat suppress the seam
## splat of a second prop a metre away — the exact gray gap #464 fixes.
const DEDUP_MAX_DIST_SQ := 1.0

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

# --- Mark sizes ---
# The round-3 "splotches much smaller" cap is overturned (owner 2026-08-13,
# #464): a fixed 0.3-0.7 u impact mark next to a floor blob of 2 * radius read
# as two unrelated paint systems. The impact mark is radius-driven now; only
# the droplet accents stay small.
#
## A single droplet landing on a wall or prop. 0.22 u is the legibility floor
## for the ortho size-20 camera (see DROPLET_VISUAL_SIZE); the max stays modest
## because droplets are spray, not the primary splat.
const DROPLET_DECAL_MIN := 0.22
const DROPLET_DECAL_MAX := 0.4
## A single droplet landing on the floor — logical grid stamp radius.
const DROPLET_STAMP_MIN := 0.12
const DROPLET_STAMP_MAX := 0.28
## Projection depth of a droplet mark along the surface normal. Shallow, so a
## droplet on a wall barely clips the floor at the wall base.
const WORLD_PROJECT_DEPTH := 0.8

# --- Impact splat: the mark the cast itself leaves on geometry (#464) ---
## Projection depth as a fraction of the splat's own width, clamped. Deep
## enough to reach a prop's side faces from its front face, tight enough that
## the AABB stays cheap to cluster (Forward+ buckets decals by AABB).
const IMPACT_DEPTH_FACTOR := 0.25
const IMPACT_DEPTH_MIN := 0.6
const IMPACT_DEPTH_MAX := 1.5
## Fraction of the projection depth that stays in FRONT of the struck surface.
## Slightly sunk, so the box still covers a curved face (barrel, pillar) that
## recedes away from the contact point.
const IMPACT_PROTRUDE := 0.4

# --- Silhouette fit (owner review round 2 of #464) ---
## Splat width as a fraction of the struck face, when the body's bounds are
## known. A splat wider than its face shows only its opaque middle and ends at
## the geometry, which reads as a straight cut down the corner. Capping the
## width keeps the organic silhouette edge ON the face where it can be seen.
const FACE_FILL := 0.92
## Widest a splat may get relative to its own height. The top clamp shortens a
## splat near a prop's top edge; past this ratio it narrows instead of
## flattening into a bar.
const MAX_ASPECT := 2.0
## Two same-colour splats closer than the dedup threshold still both spawn when
## their surfaces face this differently — a corner needs a splat on each face,
## and suppressing the second leaves one side bare and the corner reading as a
## hard straight edge. Same spot on the SAME plane still dedups.
const DEDUP_NORMAL_DOT := 0.7

# --- Ground-burst seam sweep (#464) ---
## Rays fanned out from a ground burst to find props standing in the blast.
## Rays, not a shape query: one intersect_ray returns the contact point AND the
## surface normal, which is exactly what placing a decal needs.
## 20, not 12: each ray is one splat, and a face needs several overlapping
## splats before its coverage reads as paint rather than as a lone blob beside
## a saturated floor. The union of overlapping organic silhouettes is still
## organic, so more rays buy coverage without buying a straight edge.
const SEAM_RAY_COUNT := 20
## Ray height above the burst, so the fan clears the floor and still crosses a
## prop near its base — where the gray seam shows.
const SEAM_PROBE_HEIGHT := 0.35
## Skip faces the burst only grazes; below this chord the splat is smaller than
## a droplet accent and not worth a pool slot.
const SEAM_MIN_SIDE := 0.35
## How far past the burst radius the rays probe. Painted floor is not just the
## main disc: splatter() throws satellites out to 1.8x the radius, each up to
## 0.45x wide, and they write the logical grid too (paint_manager.gd:392-408),
## so floor paint reaches ~2.25x. Probing only 1x left props standing in
## painted floor that the sweep never looked at, and saturated floor met a bare
## face along the prop's straight base edge.
const SEAM_REACH_FACTOR := 2.25
## Splat for a face the main blob's chord no longer reaches but whose foot
## stands in painted floor. Wide enough to read as a band at the base rather
## than a speckle.
const SEAM_BASE_BAND_SIDE := 0.9
## How far in front of a face to sample the floor when deciding whether that
## face needs a base band. Just clear of the surface.
const SEAM_FLOOR_PROBE := 0.15

# --- Top-face clamp (owner review of #464) ---
## Gap kept between the top of a splat's projection volume and the top face of
## the body it landed on. A projector that clears the top edge smears its edge
## texels along the projection direction across the horizontal face, clipped
## square by the projector's own AABB — the stretched square patch owner found
## on box obstacles. Only the top is clamped: the downward reach that blends
## into the floor paint keeps its full extent.
const TOP_CLEARANCE := 0.02
## Below this much rise per unit of the decal's up-axis the clamp is skipped —
## the axis is too flat for a vertical limit to mean anything.
const TOP_CLAMP_MIN_RISE := 0.001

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

## Cuts a world splat off completely once the receiving surface turns
## perpendicular to the projection. Godot fades a decal by
## smoothstep(normal_fade, 1, dot(surface, projection) * 0.5 + 0.5), so 0.5 is
## exactly the value at which a perpendicular face receives nothing.
##
## This is the fix for the orange strip owner circled: a splat aimed at one
## face used to bleed onto the face around the corner, and the region it bled
## onto was bounded by the projector's own depth planes — two straight parallel
## edges. Corners are covered by giving each face its own splat instead (see
## DEDUP_NORMAL_DOT), never by bleeding one splat across both.
const SURFACE_NORMAL_FADE := 0.5
## Enemy splats keep the softer cutoff: a blob body curves away from the hit
## point and would lose most of the splat at 0.5.
const ENEMY_NORMAL_FADE := 0.3
## Fade along the projection axis. Godot's Decal default; stated explicitly
## because the pool recycles decals and a slot must never inherit a stale
## value. Non-zero matters on curved props — it feathers the splat out where
## the surface leaves the box instead of cutting it off at the plane.
const AXIS_FADE := 0.3

## Corrupted-decal tint — the ground compositor's exact formula and defaults
## (shaders/canvas_paint_composite.gdshader): desaturate toward Rec. 601
## luma, darken, add the oily sheen. Decals and ground must read as the same
## corruption; change the shader, change these.
const CORRUPT_DESATURATE := 0.35
const CORRUPT_DARKEN := 0.45
const CORRUPT_SHEEN := Vector3(0.06, 0.03, 0.08)

## Kenney Splat Pack — white tintable silhouettes, one picked at random per
## splat and tinted through Decal.modulate (modulate multiplies the albedo
## texture). Loaded once at startup; nothing here allocates per impact.
const SPLAT_TEXTURE_PATH := "res://assets/textures/kenney_splat_pack/PNG/splat%02d.png"
const SPLAT_TEXTURE_COUNT := 36

## Debugger monitor (Monitors tab) for the live decal count. Paint never
## decays, so this is the number to watch against the Forward+ ceiling of 512
## clustered elements per view, shared with lights.
const MONITOR_LIVE_DECALS := &"paint/live_splat_decals"

var _splat_textures: Array[Texture2D] = []

var _decals: Array[Decal] = []
var _next := 0
## Maintained by _show/_hide. active_count() must stay O(1): the debugger
## monitor polls it every frame and the pool holds POOL_SIZE nodes.
var _live_count := 0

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
## Surface normal each world decal was placed against, so dedup can tell "same
## spot on this face" from "the other face of this corner".
var _slot_normal := PackedVector3Array()

# Body instance id -> world Y of its visual top, for the top-face clamp. Walked
# once per body: arena geometry does not move, and the scene walk would
# otherwise repeat for every splat of a whole run. Dropped on clear_all().
var _body_bounds_cache := {}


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
	_slot_normal.resize(POOL_SIZE)
	_drop_pos.resize(MAX_DROPLETS)
	_drop_vel.resize(MAX_DROPLETS)
	_drop_color.resize(MAX_DROPLETS)
	_drop_logical.resize(MAX_DROPLETS)
	_drop_age.resize(MAX_DROPLETS)
	for i in POOL_SIZE:
		var decal := Decal.new()
		decal.visible = false
		add_child(decal)
		_decals.append(decal)
	_ray_query = PhysicsRayQueryParameters3D.new()
	_ray_query.collision_mask = SPLAT_COLLISION_MASK
	_load_splat_textures()
	_setup_droplet_visual()
	if not Performance.has_custom_monitor(MONITOR_LIVE_DECALS):
		Performance.add_custom_monitor(MONITOR_LIVE_DECALS, active_count)


func _exit_tree() -> void:
	if Performance.has_custom_monitor(MONITOR_LIVE_DECALS):
		Performance.remove_custom_monitor(MONITOR_LIVE_DECALS)


func _load_splat_textures() -> void:
	for i in SPLAT_TEXTURE_COUNT:
		var path: String = SPLAT_TEXTURE_PATH % i
		var texture := load(path) as Texture2D
		if texture == null:
			push_error(
				"SplatDecalPool: cannot load splat texture %s. Run "
				% path
				+ "`godot --headless --import` from the project root so the "
				+ "Kenney splat pack is imported, then retry."
			)
			continue
		_splat_textures.append(texture)


## The droplets the player sees are the simulated ones: one MultiMesh
## instance per live droplet, updated every physics frame.
##
## The quad carries a splat silhouette with alpha. Untextured it rendered as a
## hard square — a billboarded QuadMesh is a box, and a spray of little boxes
## is exactly the artifact the paint must never show (owner review round 2 of
## #464). The texture makes each droplet read as a blob of paint.
func _setup_droplet_visual() -> void:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	material.vertex_color_use_as_albedo = true
	if not _splat_textures.is_empty():
		material.albedo_texture = _splat_textures[randi() % _splat_textures.size()]
		# Scissor, not blended alpha: droplets are opaque paint, and scissored
		# cutout needs no depth sorting between the hundreds of billboards.
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		material.alpha_scissor_threshold = 0.5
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
		_hide(i)
	_body_bounds_cache.clear()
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
		_hide(i)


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


## Live decal count. Test/debug introspection and the debugger monitor.
##
##   print(PaintManager.get_splat_pool().active_count())
func active_count() -> int:
	return _live_count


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
	if _q_count == 0 and _drop_count == 0:
		return
	var space := get_world_3d().direct_space_state
	if _q_count > 0:
		for i in _q_count:
			_process_impact(
				space, _q_pos[i], _q_normal[i], _q_radius[i], _q_color[i],
				_q_logical[i], _q_collider[i]
			)
		_q_count = 0
	if _drop_count > 0:
		_step_droplets(space, delta)


func _process(_delta: float) -> void:
	# Attached decals follow their body — position and rotation both, via the
	# stored local offset. A freed body releases its decals here.
	for i in POOL_SIZE:
		if _follow_ids[i] == 0:
			continue
		var target := _follow_targets[i]
		if not is_instance_valid(target):
			_hide(i)
			continue
		_decals[i].global_transform = target.global_transform * _follow_offsets[i]


func _process_impact(
	space: PhysicsDirectSpaceState3D, pos: Vector3, normal: Vector3, radius: float,
	color: Color, logical: int, collider_id: int
) -> void:
	# Direct hit the caller told us about.
	var body := instance_from_id(collider_id) as Node3D if collider_id != 0 else null
	if not is_instance_valid(body):
		body = null
	if body != null and body.is_in_group("enemies"):
		_attach_to_enemy(body, pos, color, ENEMY_SPLAT_MIN, ENEMY_SPLAT_MAX)
		# An enemy carries an attached splat, never a world decal, so its
		# bounds are not what a world splat would clamp against.
		body = null
	var struck_wall := normal.length_squared() > 0.5 and normal.y < FLOOR_NORMAL_Y
	if struck_wall:
		# The impact point itself is real physics — the projectile stopped
		# here. One splat at the exact contact, floor-blob sized.
		_place_impact_splat(pos, normal, _impact_side(radius), color, body)
	else:
		_paint_burst_seams(space, pos, radius, color, logical)
	_spawn_droplets(pos, normal if struck_wall else Vector3.ZERO, radius, color, logical)


## World diameter of the splat this impact writes, matched to the floor blob
## the same cast queues: PaintManager stamps a brush of world half-size
## radius * rand(BRUSH_MIN_SCALE, BRUSH_MAX_SCALE), so the geometry splat and
## the floor splat come from one distribution and read as one mark (#464).
func _impact_side(radius: float) -> float:
	return 2.0 * radius * randf_range(
		PaintManager.BRUSH_MIN_SCALE, PaintManager.BRUSH_MAX_SCALE
	)


## One splat on a known surface, sized to the floor blob but never wider than
## the face it landed on. Returns false when dedup covered the spot already.
func _place_impact_splat(
	surface_pos: Vector3, normal: Vector3, side: float, color: Color, body: Node3D
) -> bool:
	var orientation := _basis_from_normal(normal, 0.0)
	var fitted := _fit_to_face(side, orientation, body)
	var depth := clampf(fitted * IMPACT_DEPTH_FACTOR, IMPACT_DEPTH_MIN, IMPACT_DEPTH_MAX)
	return _place_surface_decal(
		surface_pos, normal, orientation, fitted, depth,
		depth * (0.5 - IMPACT_PROTRUDE), color, body, SURFACE_NORMAL_FADE
	)


## Shared placement for every splat that lands on world geometry. Owns the
## geometry all callers must agree on:
##
##   * Orientation. _basis_from_normal's third axis is the surface's own up
##     direction, so the decal's local Z IS vertical on a wall. That is what
##     lets the box be clamped vertically at all — the splat cannot also carry
##     a random spin around the normal, because a spun square has no vertical
##     axis to shorten. Variety comes from the 36 Kenney silhouettes instead.
##   * Top clamp. The upward half-extent shrinks to stop TOP_CLEARANCE below
##     the struck body's visual top; the downward half-extent keeps its full
##     side/2 reach, so the blend into the floor paint is untouched.
##   * Aspect floor. Past MAX_ASPECT the clamp narrows the splat rather than
##     flattening it into a bar.
##
## `sink` is how far the box centre sits behind the contact along the normal.
func _place_surface_decal(
	contact: Vector3, normal: Vector3, orientation: Basis, side: float,
	depth: float, sink: float, color: Color, body: Node3D, normal_fade: float
) -> bool:
	var up_axis := orientation.z
	var half := side * 0.5
	var up_half := half
	var bounds := _body_bounds(body)
	if bounds.size.y > 0.0 and up_axis.y > TOP_CLAMP_MIN_RISE:
		var top_y := bounds.position.y + bounds.size.y
		up_half = clampf((top_y - TOP_CLEARANCE - contact.y) / up_axis.y, 0.0, half)
	var tall := up_half + half
	var center := contact - normal * sink + up_axis * ((up_half - half) * 0.5)
	return _place_world_decal(
		center, orientation, Vector3(minf(side, tall * MAX_ASPECT), depth, tall),
		color, normal_fade, AXIS_FADE, normal
	)


## Shrink `side` so the splat's silhouette edge lands on the struck face rather
## than running off it. A splat wider than its face shows only its opaque
## middle and stops at the geometry — the straight cut down the corner owner
## circled. Bodies with no visual (bare collision) are left uncapped.
func _fit_to_face(side: float, orientation: Basis, body: Node3D) -> float:
	var bounds := _body_bounds(body)
	if bounds.size.length_squared() <= 0.0:
		return side
	# Width only, deliberately. Of the four edges of a face, only the two
	# vertical ones need the silhouette held inside: the top is handled by the
	# top clamp, and hanging BELOW the face is what meets the floor paint and
	# closes the seam. Capping by height as well as width starved the face —
	# saturated floor paint met a mostly bare face along the prop's straight
	# base line, which is the same straight-edge artifact by another route.
	return minf(side, _extent_along(bounds, orientation.x) * FACE_FILL)


## Width of `bounds` measured along `axis` — the box's support extent, so it is
## exact for any axis, not just the world ones.
func _extent_along(bounds: AABB, axis: Vector3) -> float:
	return (
		absf(axis.x) * bounds.size.x
		+ absf(axis.y) * bounds.size.y
		+ absf(axis.z) * bounds.size.z
	)


## World-space visual bounds of `body`, or a zero-size AABB when it has no
## visual and there is nothing to fit against. Cached per body.
func _body_bounds(body: Node3D) -> AABB:
	if body == null:
		return AABB()
	var id := body.get_instance_id()
	if _body_bounds_cache.has(id):
		return _body_bounds_cache[id]
	var bounds := _visual_bounds(body)
	_body_bounds_cache[id] = bounds
	return bounds


## Union of every VisualInstance3D's world AABB at or under `node`, or a
## zero-size AABB when the subtree holds none. A zero-size box is the "nothing
## here" signal and must never be merged — merging it would drag the union out
## to the world origin. Walks by index; get_children() would allocate.
func _visual_bounds(node: Node) -> AABB:
	var acc := AABB()
	var found := false
	var visual := node as VisualInstance3D
	if visual:
		acc = visual.global_transform * visual.get_aabb()
		found = acc.size.length_squared() > 0.0
	for i in node.get_child_count():
		var sub := _visual_bounds(node.get_child(i))
		if sub.size.length_squared() <= 0.0:
			continue
		acc = sub if not found else acc.merge(sub)
		found = true
	return acc if found else AABB()


## A ground burst paints the floor through the grid, but a prop standing in the
## blast keeps a gray side exactly where the floor blob ends. Fan rays across
## the whole painted footprint and splat every face they find, each sized by
## the burst sphere's chord at that face — so floor paint and prop paint meet
## at the seam with no gray gap (#464).
##
## Out past the main blob the chord runs out but the floor does not: satellites
## keep painting in patches. Any face standing in painted floor still gets a
## band at its base, decided by asking the grid what colour the floor actually
## carries at that face's foot. That is the guarantee — saturated floor never
## meets a bare face along a prop's straight base edge.
func _paint_burst_seams(
	space: PhysicsDirectSpaceState3D, pos: Vector3, radius: float, color: Color,
	logical: int
) -> void:
	var origin := pos + Vector3.UP * SEAM_PROBE_HEIGHT
	var r_sq := radius * radius
	var reach := radius * SEAM_REACH_FACTOR
	var spin := randf() * TAU
	for i in SEAM_RAY_COUNT:
		var angle := spin + TAU * float(i) / float(SEAM_RAY_COUNT)
		_ray_query.from = origin
		_ray_query.to = origin + Vector3(cos(angle), 0.0, sin(angle)) * reach
		var hit := space.intersect_ray(_ray_query)
		if hit.is_empty():
			continue
		# Enemies are painted by the direct-hit path and by droplets; a world
		# decal cannot follow a body that walks away.
		var body := hit["collider"] as Node3D
		if body and body.is_in_group("enemies"):
			continue
		var normal := hit["normal"] as Vector3
		if normal.y >= FLOOR_NORMAL_Y:
			continue
		var contact := hit["position"] as Vector3
		var gap_sq := origin.distance_squared_to(contact)
		# Chord of the burst sphere at this face: the width the floor blob
		# still has when it reaches the prop, so the two cannot disagree.
		var side := 2.0 * sqrt(maxf(r_sq - gap_sq, 0.0))
		if side < SEAM_MIN_SIDE:
			# Past the main blob. Ask the grid whether the floor at this face's
			# foot actually carries this cast's paint; if it does, the face gets
			# a base band rather than a straight bare line above painted floor.
			if PaintManager.get_cell_color(contact + normal * SEAM_FLOOR_PROBE) != logical:
				continue
			side = SEAM_BASE_BAND_SIDE
		_place_impact_splat(contact, normal, side, color, body)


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
	# Droplet marks go through the same fit and top clamp: they land as high as
	# the top of a face, and a 0.4 u mark with a 0.2 u half-extent overhangs a
	# prop's top edge exactly the way an impact splat does.
	var orientation := _basis_from_normal(normal, 0.0)
	var side := _fit_to_face(
		randf_range(DROPLET_DECAL_MIN, DROPLET_DECAL_MAX), orientation, body
	)
	_place_surface_decal(
		contact, normal, orientation, side, WORLD_PROJECT_DEPTH, -0.01, color, body,
		SURFACE_NORMAL_FADE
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
	center: Vector3, orientation: Basis, size: Vector3, color: Color,
	normal_fade: float, axis_fade: float, surface_normal: Vector3
) -> bool:
	if _covered_by_existing(center, color, surface_normal):
		return false
	var idx := _acquire()
	var decal := _decals[idx]
	decal.size = size
	decal.global_transform = Transform3D(orientation, center)
	decal.normal_fade = normal_fade
	decal.upper_fade = axis_fade
	decal.lower_fade = axis_fade
	_style(idx, color)
	var half := size.x * 0.5
	_slot_world[idx] = 1
	_slot_pos[idx] = center
	_slot_color[idx] = color
	_slot_normal[idx] = surface_normal
	_slot_threshold_sq[idx] = clampf(
		half * half * DEDUP_FACTOR, DEDUP_MIN_DIST_SQ, DEDUP_MAX_DIST_SQ
	)
	return true


## A spot counts as covered only by a splat on the SAME surface. Two splats
## meeting at a corner sit within a few centimetres of each other, and letting
## the first suppress the second leaves one face of the corner bare — which is
## what makes the painted face end in a hard straight line at the edge.
func _covered_by_existing(pos: Vector3, color: Color, surface_normal: Vector3) -> bool:
	for i in POOL_SIZE:
		if _slot_world[i] == 0:
			continue
		if _slot_color[i] != color:
			continue
		if _slot_normal[i].dot(surface_normal) < DEDUP_NORMAL_DOT:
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
	decal.normal_fade = ENEMY_NORMAL_FADE
	decal.upper_fade = AXIS_FADE
	decal.lower_fade = AXIS_FADE
	_style(idx, color)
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


func _style(idx: int, color: Color) -> void:
	if _splat_textures.is_empty():
		return
	var decal := _decals[idx]
	decal.texture_albedo = _splat_textures[randi() % _splat_textures.size()]
	decal.modulate = color
	if not decal.visible:
		decal.visible = true
		_live_count += 1


## The single place a decal goes dark. Keeps _live_count and the dedup mirror
## honest — a slot released anywhere else would drift the debugger monitor.
func _hide(idx: int) -> void:
	var decal := _decals[idx]
	if decal.visible:
		decal.visible = false
		_live_count -= 1
	_slot_world[idx] = 0
	_slot_corrupt[idx] = 0
	_release_follow(idx)
