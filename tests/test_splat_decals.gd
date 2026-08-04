extends Node3D

## Headless checks for the physics-droplet splat system (docs/paint-tech.md
## "OWNER RULING 2026-08-03", droplet v2 per owner playtest round 3). The
## pool throws ballistic droplets from every impact; where they land decides
## where marks appear. These checks cover droplet spawn/settle, wall marks
## from real trajectories, orientation, small-splotch sizing, floor grid
## stamps, enemy attach/follow, the per-enemy cap, release-on-free, dedup
## saturation under repeated same-spot impacts, and the erase/corrupt hook
## that keeps the decal layer coherent with paint removal and inversion
## (#103).

const RED := Color(1.0, 0.278, 0.341)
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
			# Act: three ground bursts near the wall — only real droplet
			# trajectories can carry paint onto it now (probes are gone).
			PaintManager.splatter(Vector3(4.5, 0.0, 0.0), RED, 2.0)
		8:
			_check(
				"test_splat_pool_impacts_throw_droplets",
				_pool.droplet_count() > 0,
				"no droplets in flight after three splatters"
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
			var oversized := ""
			for decal in decals:
				var n := decal.global_transform.basis.y
				if n.dot(Vector3(-1, 0, 0)) > 0.9:
					wall_facing = true
				if n.y > 0.85:
					floor_facing = true
				if decal.global_position.y < 1.0:
					low_anchor = true
				if decal.size.x > 0.95:
					oversized = "%s at %.2f" % [decal.name, decal.size.x]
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
			_check(
				"test_splat_pool_splotches_are_small",
				oversized == "",
				"oversized splotch: %s" % oversized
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
			PaintManager.erase_radius(Vector3(4.5, 0.0, 0.0), 12.0)
		263:
			# Assert: erase clears the decal layer, not just the grid (#103).
			_check(
				"test_splat_pool_erase_radius_clears_decals",
				_pool.active_count() == 0,
				"%d decals survive the erase" % _pool.active_count()
			)
		264, 265, 266:
			# Act: fresh bursts at the erased spot.
			PaintManager.splatter(Vector3(4.5, 0.0, 0.0), RED, 2.0)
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
				PaintManager.splatter(Vector3(4.5, 0.0, 0.0), RED, 2.0)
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
