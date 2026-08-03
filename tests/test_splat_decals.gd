extends Node3D

## Headless checks for the pooled Decal splat system (docs/paint-tech.md
## "OWNER RULING 2026-08-03"). The pool is visual-only: these checks cover
## wall probing, orientation, enemy attach/follow, the per-enemy cap,
## release-on-free, and recycle-oldest under load.

const RED := Color(1.0, 0.278, 0.341)
const SATURATE_START := 30
const SATURATE_IMPACTS := 30

var _frame := 0
var _passed := 0
var _failed := 0
var _pool: SplatDecalPool
var _enemy: CharacterBody3D
var _positions_before_move := {}
var _count_at_10 := -1


func _ready() -> void:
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
		5:
			# Act: splat on the ground near the wall — the probe must find it.
			PaintManager.splatter(Vector3(4.5, 0.0, 0.0), RED, 2.0)
		9:
			var decals := _visible_decals()
			_check(
				"test_splat_pool_wall_probe_spawns_decal",
				decals.size() >= 1,
				"no decals after wall-adjacent splatter"
			)
			var wall_facing := false
			var floor_facing := false
			for decal in decals:
				var n := decal.global_transform.basis.y
				if n.dot(Vector3(-1, 0, 0)) > 0.9:
					wall_facing = true
				if n.y > 0.85:
					floor_facing = true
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
			var stretched := false
			var anchored := false
			for decal in decals:
				if decal.size.z > decal.size.x * 1.2:
					stretched = true
				if decal.global_position.y < 1.0:
					anchored = true
			_check(
				"test_splat_pool_wall_splash_stretched_up_surface",
				stretched,
				"no decal elongated along the up-surface axis"
			)
			_check(
				"test_splat_pool_wall_splash_anchored_at_impact_plane",
				anchored,
				"no decal near the impact plane — splash floats mid-wall"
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
		10:
			# Act: direct enemy hit passed through splatter's hit_body arg.
			PaintManager.splatter(
				_enemy.global_position + Vector3(0.3, 0.2, 0.0), RED, 1.5, -1,
				Vector3.ZERO, _enemy
			)
		14:
			_check(
				"test_splat_pool_enemy_direct_hit_attaches_one_decal",
				_pool.follow_count(_enemy) == 1,
				"follow_count = %d, expected 1" % _pool.follow_count(_enemy)
			)
			for decal in _visible_decals():
				_positions_before_move[decal] = decal.global_position
			_enemy.global_position.x += 2.0
		18:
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
		19:
			for i in 10:
				PaintManager.splatter(
					_enemy.global_position + Vector3(0.2, 0.3, 0.1 * i), RED, 1.0, -1,
					Vector3.ZERO, _enemy
				)
		24:
			_check(
				"test_splat_pool_per_enemy_cap_holds",
				_pool.follow_count(_enemy) == SplatDecalPool.MAX_PER_ENEMY,
				"follow_count = %d, expected %d"
				% [_pool.follow_count(_enemy), SplatDecalPool.MAX_PER_ENEMY]
			)
		25:
			_enemy.queue_free()
		29:
			_check(
				"test_splat_pool_freed_body_releases_decals",
				_pool.follow_total() == 0,
				"follow_total = %d after enemy freed" % _pool.follow_total()
			)
		_:
			var n := _frame - SATURATE_START
			if n >= 0 and n < SATURATE_IMPACTS:
				# Hammer the exact same spot — dedup must saturate coverage,
				# not churn the pool (splats visibly vanishing mid-run).
				PaintManager.splatter(Vector3(4.5, 0.0, 0.0), RED, 2.0)
				if n == 10:
					_count_at_10 = _pool.active_count()
			elif _frame == SATURATE_START + SATURATE_IMPACTS + 5:
				var active := _pool.active_count()
				_check(
					"test_splat_pool_same_spot_impacts_saturate_not_churn",
					active <= _count_at_10 + 8 and active <= SplatDecalPool.POOL_SIZE,
					"active %d vs %d after 10 impacts — pool churns"
					% [active, _count_at_10]
				)
				print("SPLAT DECALS: %d/%d checks passed" % [_passed, _passed + _failed])
				get_tree().quit(0 if _failed == 0 else 1)
