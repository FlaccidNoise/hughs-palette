extends Node3D

## Headless checks for the physics-droplet splat system (docs/paint-tech.md
## "OWNER RULING 2026-08-03", droplet v2 per owner playtest round 3, impact
## splat sizing per #464). The pool throws ballistic droplets from every
## impact; where they land decides where the accent marks appear, while the
## impact itself lands one splat sized to the floor blob. These checks cover
## droplet spawn/settle, wall marks from real trajectories, orientation,
## radius-driven impact sizing, the ground-burst seam sweep, floor grid stamps,
## enemy attach/follow, the per-enemy cap, release-on-free, dedup saturation
## under repeated same-spot impacts, and the erase/corrupt hook that keeps the
## decal layer coherent with paint removal and inversion (#103).

const RED := Color(1.0, 0.278, 0.341)
const BURST_RADIUS := 2.0
## Bare stretch of the test wall, clear of every other phase's paint.
const DIRECT_HIT := Vector3(5.5, 1.0, -6.0)
const DIRECT_RADIUS := 1.5

# Short box prop for the top-face clamp, in its own corner of the arena. It is
# the only test body with a visual mesh — the wall has collision only, so the
# clamp has nothing to read there and leaves the earlier phases alone.
const CLAMP_BOX_CENTER := Vector3(-14.0, 0.0, -14.0)
const CLAMP_BOX_SIZE := Vector3(2.0, 1.0, 2.0)
const CLAMP_BOX_TOP := 1.0
## Burst 0.5 u off the box's +X face, so the seam sweep lands a chord far taller
## than the 1 u box and the clamp has to do real work.
const CLAMP_BURST := Vector3(-12.5, 0.0, -14.0)
## XZ window that selects the decals belonging to the box.
const CLAMP_BOX_REACH := 3.0
## Tucked 0.3 u diagonally off the box's south-west corner. At that distance
## the arc that sees each face is 36 degrees wide, comfortably more than the 30
## degrees between seam rays, so both faces get a ray whatever the fan's spin.
const CORNER_BURST := Vector3(-15.3, 0.0, -15.3)

# Base-band case: floor paint reaching a prop the burst's own chord cannot.
# Its own box, in a corner of the arena no other phase paints, so the check
# cannot pass on a decal some earlier burst left behind.
const BAND_BOX_CENTER := Vector3(10.0, 0.0, -16.0)
## East face of that box, at x = 11.
const BAND_FACE_X := 11.0
## Painted straight onto the grid (no impact queued), covering the floor at the
## box's east face. Stands in for the satellite paint a real burst throws past
## its main disc, without depending on satellite randomness.
const BAND_FLOOR := Vector3(12.0, 0.0, -16.0)
const BAND_FLOOR_RADIUS := 1.5
## 4 u from that face: outside the old 1.0x sweep reach of 2 u, inside the new
## 2.25x reach of 4.5 u.
const BAND_BURST := Vector3(15.0, 0.0, -16.0)
const BAND_BURST_RADIUS := 2.0
## Erase disc for the vacuum phase, centred on the wall bursts. Must reach
## every spot this file paints — the box corner is 23.2 u from that centre.
const ERASE_ALL_RADIUS := 30.0
const SATURATE_START := 130
const SATURATE_IMPACTS := 30
const SATURATE_CHECK := 205

var _frame := 0
var _passed := 0
var _failed := 0
var _pool: SplatDecalPool
var _enemy: CharacterBody3D
var _positions_before_move := {}
var _count_at_mid := -1


func _ready() -> void:
	seed(1234)
	_pool = PaintManager.get_splat_pool()

	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = 4
	var floor_shape := CollisionShape3D.new()
	var floor_box := BoxShape3D.new()
	floor_box.size = Vector3(50, 0.1, 50)
	floor_shape.shape = floor_box
	floor_shape.position.y = -0.05
	floor_body.add_child(floor_shape)
	add_child(floor_body)

	# Wall along z at x=6; inner face at x=5.5.
	var wall := StaticBody3D.new()
	wall.collision_layer = 4
	var wall_shape := CollisionShape3D.new()
	var wall_box := BoxShape3D.new()
	wall_box.size = Vector3(1, 3, 20)
	wall_shape.shape = wall_box
	wall_shape.position = Vector3(6, 1.5, 0)
	wall.add_child(wall_shape)
	add_child(wall)

	# Short box prop WITH a visual mesh — the top-face clamp reads its bounds.
	var box := StaticBody3D.new()
	box.collision_layer = 4
	box.position = CLAMP_BOX_CENTER
	var box_shape := CollisionShape3D.new()
	var box_box := BoxShape3D.new()
	box_box.size = CLAMP_BOX_SIZE
	box_shape.shape = box_box
	box_shape.position.y = CLAMP_BOX_SIZE.y * 0.5
	box.add_child(box_shape)
	var box_mesh := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = CLAMP_BOX_SIZE
	box_mesh.mesh = mesh
	box_mesh.position.y = CLAMP_BOX_SIZE.y * 0.5
	box.add_child(box_mesh)
	add_child(box)

	# Second box, for the base-band case, in untouched arena.
	var band_box := StaticBody3D.new()
	band_box.collision_layer = 4
	band_box.position = BAND_BOX_CENTER
	var band_shape := CollisionShape3D.new()
	var band_box_shape := BoxShape3D.new()
	band_box_shape.size = CLAMP_BOX_SIZE
	band_shape.shape = band_box_shape
	band_shape.position.y = CLAMP_BOX_SIZE.y * 0.5
	band_box.add_child(band_shape)
	var band_mesh_node := MeshInstance3D.new()
	var band_mesh := BoxMesh.new()
	band_mesh.size = CLAMP_BOX_SIZE
	band_mesh_node.mesh = band_mesh
	band_mesh_node.position.y = CLAMP_BOX_SIZE.y * 0.5
	band_box.add_child(band_mesh_node)
	add_child(band_box)

	_enemy = CharacterBody3D.new()
	_enemy.collision_layer = 2
	_enemy.add_to_group("enemies")
	var enemy_shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	enemy_shape.shape = capsule
	_enemy.add_child(enemy_shape)
	_enemy.position = Vector3(0, 0.5, -8)
	add_child(_enemy)


func _check(name: String, ok: bool, detail: String = "") -> void:
	if ok:
		_passed += 1
		print("PASS %s" % name)
	else:
		_failed += 1
		print("FAIL %s — %s" % [name, detail])


func _visible_decals() -> Array[Decal]:
	var out: Array[Decal] = []
	for child in _pool.get_children():
		var decal := child as Decal
		if decal and decal.visible:
			out.append(decal)
	return out


## Top of a decal's projection volume in world space — the highest of the eight
## corners of its size box. This is the volume that smears paint across a
## horizontal face when it overhangs one.
func _decal_top_y(decal: Decal) -> float:
	var t := decal.global_transform
	var h: Vector3 = decal.size * 0.5
	var top := -INF
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				top = maxf(top, (t * Vector3(h.x * sx, h.y * sy, h.z * sz)).y)
	return top


## Widest visible decal whose +Y (projection axis) faces -X, i.e. one lying on
## the test wall's inner face. Returns null when nothing painted the wall.
func _widest_wall_decal() -> Decal:
	var widest: Decal = null
	for decal in _visible_decals():
		if decal.global_transform.basis.y.dot(Vector3(-1, 0, 0)) < 0.9:
			continue
		if widest == null or decal.size.x > widest.size.x:
			widest = decal
	return widest


func _physics_process(_delta: float) -> void:
	_frame += 1
	match _frame:
		4:
			# The in-flight spray is the only visible sim — it must stay
			# legible at the ortho size-20 camera (owner playtest round 4).
			_check(
				"test_splat_droplet_flight_quads_stay_legible",
				SplatDecalPool.DROPLET_VISUAL_SIZE >= 0.2,
				"flight quad %.2f u renders sub-legible below 0.2 u"
					% SplatDecalPool.DROPLET_VISUAL_SIZE
			)
		5, 6, 7:
			# Act: three ground bursts 1 u from the wall's inner face.
			PaintManager.splatter(Vector3(4.5, 0.0, 0.0), RED, BURST_RADIUS)
		8:
			_check(
				"test_splat_pool_impacts_throw_droplets",
				_pool.droplet_count() > 0,
				"no droplets in flight after three splatters"
			)
			# A droplet tops out at 5 u/s, so nothing thrown at frame 5 can
			# have crossed the 1 u gap by now: a wall decal this early can
			# only be the ground burst's seam sweep (#464).
			var seam := _widest_wall_decal()
			_check(
				"test_splat_pool_ground_burst_paints_prop_seam",
				seam != null,
				"burst %.1f u from the wall left it gray" % BURST_RADIUS
			)
			# Sized by the burst sphere's chord at the face it struck, so the
			# prop paint meets the floor blob instead of speckling beside it.
			var chord := 2.0 * sqrt(BURST_RADIUS * BURST_RADIUS - 1.0)
			_check(
				"test_splat_pool_seam_splat_matches_burst_chord",
				seam != null and absf(seam.size.x - chord) < 0.5,
				"seam splat %.2f u, expected ~%.2f u"
					% [seam.size.x if seam else 0.0, chord]
			)
		100:
			_check(
				"test_splat_pool_droplets_all_settle",
				_pool.droplet_count() == 0,
				"%d droplets still alive after 1.5s lifetime cap"
					% _pool.droplet_count()
			)
			var decals := _visible_decals()
			_check(
				"test_splat_pool_droplets_mark_the_wall",
				decals.size() >= 1,
				"no decals — no droplet reached the wall"
			)
			var wall_facing := false
			var floor_facing := false
			var low_anchor := false
			var accent := INF
			for decal in decals:
				var n := decal.global_transform.basis.y
				if n.dot(Vector3(-1, 0, 0)) > 0.9:
					wall_facing = true
				if n.y > 0.85:
					floor_facing = true
				if decal.global_position.y < 1.0:
					low_anchor = true
				accent = minf(accent, decal.size.x)
			_check(
				"test_splat_pool_decal_oriented_to_wall_normal",
				wall_facing,
				"no decal with +Y facing -X (wall normal)"
			)
			_check(
				"test_splat_pool_floor_hits_skipped",
				not floor_facing,
				"found an upward-facing decal — floor belongs to the grid"
			)
			_check(
				"test_splat_pool_droplet_marks_stay_near_impact_plane",
				low_anchor,
				"every wall mark floats above y=1 — ballistics broken"
			)
			# Droplet accents stay above the ortho size-20 legibility floor.
			# They are the only small marks left — the impact splat itself is
			# radius-driven now (#464).
			_check(
				"test_splat_pool_droplet_accents_stay_legible",
				accent >= SplatDecalPool.DROPLET_DECAL_MIN,
				"smallest mark %.2f u is under the %.2f u floor"
					% [accent, SplatDecalPool.DROPLET_DECAL_MIN]
			)
			var sample := decals[0].modulate if decals.size() > 0 else Color.BLACK
			_check(
				"test_splat_pool_decal_carries_paint_color",
				sample.r > 0.9,
				"modulate %s is not the cast color" % sample
			)
			_check(
				"test_splat_pool_grid_still_written",
				PaintManager.get_cell_color(Vector3(4.5, 0.0, 0.0)) == PaintManager.PaintColor.RED,
				"grid cell under splatter is not RED"
			)
			# And a droplet floor landing writes the grid at the contact point.
			var land := Vector3(-10.0, 0.0, 5.0)
			PaintManager.droplet_land(land, RED, 0.2, PaintManager.PaintColor.RED)
			_check(
				"test_splat_pool_droplet_floor_landing_stamps_grid",
				PaintManager.get_cell_color(land) == PaintManager.PaintColor.RED,
				"droplet_land left no logical paint"
			)
		101:
			# Act: direct enemy hit passed through splatter's hit_body arg.
			PaintManager.splatter(
				_enemy.global_position + Vector3(0.3, 0.2, 0.0), RED, 1.5, -1,
				Vector3.ZERO, _enemy
			)
		105:
			# Droplets from the same burst may add strays — the direct decal
			# must be there and the cap must hold.
			var count := _pool.follow_count(_enemy)
			_check(
				"test_splat_pool_enemy_direct_hit_attaches",
				count >= 1 and count <= SplatDecalPool.MAX_PER_ENEMY,
				"follow_count = %d" % count
			)
			for decal in _visible_decals():
				_positions_before_move[decal] = decal.global_position
			_enemy.global_position.x += 2.0
		109:
			var followed := false
			for decal in _visible_decals():
				if not _positions_before_move.has(decal):
					continue
				var delta_x: float = decal.global_position.x - _positions_before_move[decal].x
				if absf(delta_x - 2.0) < 0.1:
					followed = true
			_check(
				"test_splat_pool_attached_decal_follows_body",
				followed,
				"no decal tracked the enemy's +2x move"
			)
		110:
			for i in 10:
				PaintManager.splatter(
					_enemy.global_position + Vector3(0.2, 0.3, 0.1 * i), RED, 1.0, -1,
					Vector3.ZERO, _enemy
				)
		115:
			_check(
				"test_splat_pool_per_enemy_cap_holds",
				_pool.follow_count(_enemy) == SplatDecalPool.MAX_PER_ENEMY,
				"follow_count = %d, expected %d"
				% [_pool.follow_count(_enemy), SplatDecalPool.MAX_PER_ENEMY]
			)
		116:
			_enemy.queue_free()
		120:
			_check(
				"test_splat_pool_freed_body_releases_decals",
				_pool.follow_total() == 0,
				"follow_total = %d after enemy freed" % _pool.follow_total()
			)
		121:
			# Act: a direct hit on a bare stretch of wall, with the real
			# surface normal the caller now passes.
			PaintManager.splatter(
				DIRECT_HIT, RED, DIRECT_RADIUS, PaintManager.PaintColor.RED,
				Vector3(-1, 0, 0)
			)
		123:
			# Assert: the impact splat matches the floor blob the same cast
			# writes — 2 * radius inside PaintManager's own brush wobble band
			# (#464 overturns the fixed 0.3-0.7 u splotch cap). Droplets from
			# this burst are still airborne and travel away from the wall, so
			# the only mark at the contact is the impact splat.
			var impact: Decal = null
			for decal in _visible_decals():
				if decal.global_position.distance_to(DIRECT_HIT) > 1.5:
					continue
				if impact == null or decal.size.x > impact.size.x:
					impact = decal
			var lo := 2.0 * DIRECT_RADIUS * PaintManager.BRUSH_MIN_SCALE
			var hi := 2.0 * DIRECT_RADIUS * PaintManager.BRUSH_MAX_SCALE
			_check(
				"test_splat_pool_direct_impact_splat_is_radius_sized",
				impact != null and impact.size.x >= lo and impact.size.x <= hi,
				"impact splat %.2f u outside the floor blob band %.2f-%.2f u"
					% [impact.size.x if impact else 0.0, lo, hi]
			)
			# It has to reach around the corner to close the floor/prop seam,
			# which means projecting past the face it landed on.
			_check(
				"test_splat_pool_impact_splat_projects_past_the_face",
				impact != null and impact.size.y >= SplatDecalPool.IMPACT_DEPTH_MIN,
				"projection depth %.2f u under the %.2f u minimum"
					% [impact.size.y if impact else 0.0, SplatDecalPool.IMPACT_DEPTH_MIN]
			)
		125:
			# Act: ground burst beside the short box. The seam chord here runs
			# ~3.9 u, so an unclamped splat would reach y=2.3 over a 1 u box.
			PaintManager.splatter(
				CLAMP_BURST, RED, BURST_RADIUS, PaintManager.PaintColor.RED
			)
		127:
			# Act: burst tucked into the box's south-west corner, inside the
			# reach of BOTH faces that meet there.
			PaintManager.splatter(
				CORNER_BURST, RED, BURST_RADIUS, PaintManager.PaintColor.RED
			)
		129:
			# Assert: both faces of the corner carry their own splat. Dedup used
			# to suppress the second one because it sits centimetres from the
			# first, leaving that face bare — and a painted face beside a bare
			# one ends in a hard straight line down the corner edge (owner
			# review of #464). Droplets from frame 127 are still airborne, so
			# only the seam sweep can have painted anything here yet.
			var west := false
			var south := false
			for decal in _visible_decals():
				if decal.global_position.distance_to(CORNER_BURST) > BURST_RADIUS:
					continue
				var facing := decal.global_transform.basis.y
				if facing.dot(Vector3.LEFT) > 0.9:
					west = true
				if facing.dot(Vector3.FORWARD) > 0.9:
					south = true
			_check(
				"test_splat_pool_corner_burst_paints_both_faces",
				west and south,
				"west face painted: %s, south face painted: %s" % [west, south]
			)
		200:
			# Arrange: paint the floor at the box's east face directly through
			# the grid, so the face stands in saturated floor. droplet_land
			# writes grid + brush without queueing an impact, so this arranges
			# the floor without painting the box.
			PaintManager.droplet_land(
				BAND_FLOOR, RED, BAND_FLOOR_RADIUS, PaintManager.PaintColor.RED
			)
		202:
			# Act: burst 4 u from that face. Its own chord dies well short —
			# the face is 2x the burst radius away — so only the widened sweep
			# plus the floor-colour check can reach it.
			PaintManager.splatter(
				BAND_BURST, RED, BAND_BURST_RADIUS, PaintManager.PaintColor.RED
			)
		204:
			# Assert: the face standing in painted floor got its base band.
			# Without it, saturated floor meets a bare face along the box's
			# straight base edge — the residual from owner review round 2.
			var band: Decal = null
			for decal in _visible_decals():
				if decal.global_transform.basis.y.dot(Vector3.RIGHT) < 0.9:
					continue
				if decal.global_position.distance_to(BAND_BOX_CENTER) > 3.0:
					continue
				band = decal
			_check(
				"test_splat_pool_face_in_painted_floor_gets_a_base_band",
				band != null,
				"east face stands in painted floor but carries no splat"
			)
		259:
			# Assert: nothing the burst left on the box — seam splat or droplet
			# mark — has a projection volume clearing the box's top face. An
			# overhanging projector smears its edge texels along the projection
			# direction across the horizontal face and is clipped into a square
			# patch (owner review of #464). Checked this late so every droplet
			# thrown at frame 125 has long since settled.
			var overhang := ""
			var too_wide := ""
			var on_box := 0
			# Every side face of this box is 2 u across, and the fit caps a
			# splat by face WIDTH — height is the top clamp's job.
			var face_cap: float = CLAMP_BOX_SIZE.x * SplatDecalPool.FACE_FILL
			for decal in _visible_decals():
				var offset := decal.global_position - CLAMP_BOX_CENTER
				if absf(offset.x) > CLAMP_BOX_REACH or absf(offset.z) > CLAMP_BOX_REACH:
					continue
				on_box += 1
				var top := _decal_top_y(decal)
				if top > CLAMP_BOX_TOP:
					overhang = "%s reaches %.3f" % [decal.name, top]
				if decal.size.x > face_cap + 0.001:
					too_wide = "%s is %.3f u" % [decal.name, decal.size.x]
			_check(
				"test_splat_pool_decals_stay_under_the_prop_top_face",
				on_box > 0 and overhang == "",
				"%d decals on the box, overhang: %s" % [on_box, overhang]
			)
			# A splat wider than its face shows only its opaque middle and ends
			# at the geometry edge — a straight cut, not a splat silhouette.
			_check(
				"test_splat_pool_splat_never_outgrows_the_face_it_landed_on",
				on_box > 0 and too_wide == "",
				"face cap %.3f u, over: %s" % [face_cap, too_wide]
			)
		260:
			# Saturate droplets are long dead (last burst frame 159 + 1.5s cap).
			_check(
				"test_splat_pool_droplets_dead_before_corrupt_phase",
				_pool.droplet_count() == 0,
				"%d droplets alive — phase timing broken" % _pool.droplet_count()
			)
			# Act: corrupt a disc covering the wall splats near z=0.
			PaintManager.corrupt_radius(Vector3(4.5, 0.0, 0.0), 3.0)
		261:
			# Assert: RED (r=1.0) tints to r≈0.43 under the compositor formula.
			var tinted := 0
			for decal in _visible_decals():
				if decal.modulate.r < 0.6:
					tinted += 1
			_check(
				"test_splat_pool_corrupt_radius_tints_decals_in_disc",
				tinted >= 1,
				"no decal darkened below r=0.6"
			)
			# Act: corrupt the same disc again.
			PaintManager.corrupt_radius(Vector3(4.5, 0.0, 0.0), 3.0)
		262:
			# Assert: corruption applies once — a double-tinted RED falls
			# below r=0.3.
			var stacked := ""
			for decal in _visible_decals():
				if decal.modulate.r < 0.3:
					stacked = "%s at r=%.2f" % [decal.name, decal.modulate.r]
			_check(
				"test_splat_pool_corrupt_applies_once_per_decal",
				stacked == "",
				"stacked tint: %s" % stacked
			)
			# Act: vacuum the whole splat field.
			PaintManager.erase_radius(Vector3(4.5, 0.0, 0.0), ERASE_ALL_RADIUS)
		263:
			# Assert: erase clears the decal layer, not just the grid (#103).
			_check(
				"test_splat_pool_erase_radius_clears_decals",
				_pool.active_count() == 0,
				"%d decals survive the erase" % _pool.active_count()
			)
		264, 265, 266:
			# Act: fresh bursts at the erased spot.
			PaintManager.splatter(Vector3(4.5, 0.0, 0.0), RED, BURST_RADIUS)
		360:
			# Assert: erased slots accept fresh paint — the dedup mirror was
			# released with the decals.
			_check(
				"test_splat_pool_erased_wall_accepts_fresh_paint",
				_pool.active_count() > 0,
				"no decal after three fresh bursts — dedup mirror stale"
			)
			print("SPLAT DECALS: %d/%d checks passed" % [_passed, _passed + _failed])
			get_tree().quit(0 if _failed == 0 else 1)
		_:
			var n := _frame - SATURATE_START
			if n >= 0 and n < SATURATE_IMPACTS:
				# Hammer the exact same spot — dedup must saturate coverage,
				# not churn the pool (splats visibly vanishing mid-run).
				PaintManager.splatter(Vector3(4.5, 0.0, 0.0), RED, BURST_RADIUS)
				if n == 10:
					_count_at_mid = _pool.active_count()
			elif _frame == SATURATE_CHECK:
				var active := _pool.active_count()
				_check(
					"test_splat_pool_same_spot_impacts_saturate_not_churn",
					active <= _count_at_mid + 24 and active < SplatDecalPool.POOL_SIZE,
					"active %d vs %d at 10 impacts — pool churns"
					% [active, _count_at_mid]
				)
