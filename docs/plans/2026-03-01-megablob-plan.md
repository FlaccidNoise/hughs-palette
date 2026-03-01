# Megablob Boss Implementation Plan

> **For Claude:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task.

**Goal:** Implement the Megablob boss fight with a full wave system, three attack patterns, phase progression, paint erasure, shockwave AoE, Thanks orbs, and boss UI.

**Architecture:** Megablob extends `BaseEnemy` for free HP/damage/paint-debuff handling. New `WaveManager` node drives game flow (SPAWNING → CLEARING → BOSS → VICTORY → NEXT_WAVE). Paint erasure via two new `PaintManager` methods. Shockwave and Thanks orbs as standalone disposable scenes.

**Tech Stack:** Godot 4.6, GDScript. No test framework — validate with `make run-headless` (parse errors) and `make run` (gameplay). Commit after each task.

**Design doc:** `docs/plans/2026-03-01-megablob-boss-design.md`

**Key reference files:**
- `scripts/enemies/base_enemy.gd` — parent class for Megablob
- `scripts/enemies/blob_enemy.gd` — state machine pattern to follow
- `scripts/enemies/enemy_spawner.gd` — WaveManager will control this
- `scripts/systems/paint_manager.gd` — adding erase methods
- `scripts/main.gd` — wiring changes
- `scenes/main.tscn` — scene tree changes
- `scenes/enemies/blob_enemy.tscn` — .tscn format reference

---

### Task 1: PaintManager — erase_radius and erase_line

**Files:**
- Modify: `scripts/systems/paint_manager.gd`

**Step 1: Add `erase_radius()` method**

Add after the `splatter()` method (after line 118):

```gdscript
## Erase all paint within a circle, returning it to unpainted state.
func erase_radius(world_pos: Vector3, radius: float) -> void:
	var uv := world_to_uv(world_pos)
	if uv.x < 0.0 or uv.x > 1.0 or uv.y < 0.0 or uv.y > 1.0:
		return
	var center := Vector2(uv.x * PAINT_RESOLUTION, uv.y * PAINT_RESOLUTION)
	var pixel_radius := (radius / world_size) * PAINT_RESOLUTION
	_erase_circle(center, pixel_radius)
	_dirty = true


func _erase_circle(center: Vector2, radius: float) -> void:
	if radius < 0.5:
		return
	var min_x := maxi(int(center.x - radius), 0)
	var max_x := mini(int(center.x + radius), PAINT_RESOLUTION - 1)
	var min_y := maxi(int(center.y - radius), 0)
	var max_y := mini(int(center.y + radius), PAINT_RESOLUTION - 1)
	var clear_color := Color(0, 0, 0, 0)
	for y in range(min_y, max_y + 1):
		for x in range(min_x, max_x + 1):
			var dx := float(x) - center.x
			var dy := float(y) - center.y
			if dx * dx + dy * dy <= radius * radius:
				paint_image.set_pixel(x, y, clear_color)
```

**Step 2: Add `erase_line()` method**

Add directly after `_erase_circle()`:

```gdscript
## Erase paint along a line segment with given width.
func erase_line(start: Vector3, end_pos: Vector3, width: float) -> void:
	var uv_start := world_to_uv(start)
	var uv_end := world_to_uv(end_pos)
	var p0 := Vector2(uv_start.x * PAINT_RESOLUTION, uv_start.y * PAINT_RESOLUTION)
	var p1 := Vector2(uv_end.x * PAINT_RESOLUTION, uv_end.y * PAINT_RESOLUTION)
	var pixel_width := (width / world_size) * PAINT_RESOLUTION

	var dir := p1 - p0
	var seg_len := dir.length()
	if seg_len < 0.5:
		return
	dir = dir / seg_len  # normalize

	var min_x := maxi(int(minf(p0.x, p1.x) - pixel_width), 0)
	var max_x := mini(int(maxf(p0.x, p1.x) + pixel_width), PAINT_RESOLUTION - 1)
	var min_y := maxi(int(minf(p0.y, p1.y) - pixel_width), 0)
	var max_y := mini(int(maxf(p0.y, p1.y) + pixel_width), PAINT_RESOLUTION - 1)
	var clear_color := Color(0, 0, 0, 0)
	for y in range(min_y, max_y + 1):
		for x in range(min_x, max_x + 1):
			var px := Vector2(float(x), float(y))
			var to_px := px - p0
			var proj := to_px.dot(dir)
			proj = clampf(proj, 0.0, seg_len)
			var closest := p0 + dir * proj
			var dist := px.distance_to(closest)
			if dist <= pixel_width * 0.5:
				paint_image.set_pixel(x, y, clear_color)

	_dirty = true
```

**Step 3: Validate**

Run: `make run-headless`
Expected: No parse/load errors mentioning `paint_manager.gd`.

**Step 4: Commit**

```bash
git add scripts/systems/paint_manager.gd
git commit -m "Add paint erasure methods to PaintManager"
```

---

### Task 2: EnemySpawner — stop/start control

**Files:**
- Modify: `scripts/enemies/enemy_spawner.gd`

**Step 1: Add stop/start methods and active enemy tracking**

Add these methods to the script:

```gdscript
func stop() -> void:
	set_process(false)


func start() -> void:
	_spawn_timer = initial_spawn_interval
	_current_interval = initial_spawn_interval
	set_process(true)


func get_active_enemy_count() -> int:
	return _active_enemies


func clear_all_enemies() -> void:
	var enemies := get_tree().get_nodes_in_group("enemies")
	for enemy in enemies:
		if is_instance_valid(enemy) and enemy.has_method("take_damage"):
			enemy.take_damage(99999.0)
	_active_enemies = 0
```

**Step 2: Validate**

Run: `make run-headless`
Expected: No parse errors.

**Step 3: Commit**

```bash
git add scripts/enemies/enemy_spawner.gd
git commit -m "Add stop/start/clear methods to EnemySpawner"
```

---

### Task 3: Shockwave scene

**Files:**
- Create: `scripts/enemies/shockwave.gd`
- Create: `scenes/enemies/shockwave.tscn`

**Step 1: Write the shockwave script**

```gdscript
extends Area3D

## Expanding shockwave ring spawned by Megablob Seismic Hop.
## Deals damage to the player based on distance from impact center.
## Self-destructs after expansion completes.

const INNER_RADIUS := 2.0
const OUTER_RADIUS := 4.0
const INNER_DAMAGE := 30.0
const OUTER_DAMAGE := 15.0
const EXPAND_DURATION := 0.3
const LINGER_DURATION := 0.2

var _max_radius := OUTER_RADIUS
var _hit_player := false

@onready var _collision: CollisionShape3D = $Collider
@onready var _mesh: MeshInstance3D = $RingMesh


func _ready() -> void:
	body_entered.connect(_on_body_entered)
	# Start at zero scale, expand outward
	_mesh.scale = Vector3.ZERO
	var shape := _collision.shape as CylinderShape3D
	shape.radius = 0.1

	var tw := create_tween()
	tw.tween_method(_set_ring_radius, 0.1, _max_radius, EXPAND_DURATION)
	tw.tween_callback(func() -> void:
		await get_tree().create_timer(LINGER_DURATION).timeout
		queue_free()
	)


func _set_ring_radius(r: float) -> void:
	var shape := _collision.shape as CylinderShape3D
	shape.radius = r
	_mesh.scale = Vector3(r / _max_radius, 1.0, r / _max_radius)


func _on_body_entered(body: Node3D) -> void:
	if _hit_player:
		return
	if not body.is_in_group("player"):
		return
	_hit_player = true
	var dist := global_position.distance_to(body.global_position)
	var dmg := 0.0
	if dist <= INNER_RADIUS:
		dmg = INNER_DAMAGE
	elif dist <= OUTER_RADIUS:
		dmg = OUTER_DAMAGE
	if dmg > 0.0 and body.has_method("take_damage"):
		body.take_damage(dmg)
```

**Step 2: Write the shockwave scene file**

```
[gd_scene load_steps=4 format=3]

[ext_resource type="Script" path="res://scripts/enemies/shockwave.gd" id="1_shock"]

[sub_resource type="CylinderMesh" id="CylinderMesh_ring"]
top_radius = 4.0
bottom_radius = 4.0
height = 0.1

[sub_resource type="StandardMaterial3D" id="Mat_ring"]
albedo_color = Color(0.5, 0.5, 0.5, 0.6)
transparency = 1

[sub_resource type="CylinderShape3D" id="CylinderShape3D_ring"]
radius = 0.1
height = 1.0

[node name="Shockwave" type="Area3D"]
collision_layer = 0
collision_mask = 1
script = ExtResource("1_shock")

[node name="RingMesh" type="MeshInstance3D" parent="."]
mesh = SubResource("CylinderMesh_ring")
surface_material_override/0 = SubResource("Mat_ring")

[node name="Collider" type="CollisionShape3D" parent="."]
shape = SubResource("CylinderShape3D_ring")
```

Note: The load_steps count in the header must match the total number of ext_resource + sub_resource entries + 1. Count after writing and fix if needed. Here: 1 ext + 3 sub = 4, but the header says 4, which in Godot format means 4 resources loaded. Verify by running `make run-headless` — Godot will warn if the count is wrong but will still load.

**Step 3: Validate**

Run: `make run-headless`
Expected: No errors related to `shockwave.gd` or `shockwave.tscn`.

**Step 4: Commit**

```bash
git add scripts/enemies/shockwave.gd scenes/enemies/shockwave.tscn
git commit -m "Add shockwave AoE scene for Seismic Hop"
```

---

### Task 4: Thanks orb scene

**Files:**
- Create: `scripts/pickups/thanks_orb.gd`
- Create: `scenes/pickups/thanks_orb.tscn`

**Step 1: Create the pickups script directory**

```bash
mkdir -p scripts/pickups scenes/pickups
```

**Step 2: Write the Thanks orb script**

```gdscript
extends Area3D

## Collectible Thanks orb. Drifts toward the player when within pickup range.
## Currently cosmetic — no XP system to feed into yet.

const PICKUP_RANGE := 3.0
const DRIFT_SPEED := 8.0
const FLOAT_HEIGHT := 0.5
const BOB_SPEED := 2.0
const BOB_AMPLITUDE := 0.15

var _player: Node3D
var _collected := false
var _base_y: float


func _ready() -> void:
	_base_y = global_position.y + FLOAT_HEIGHT
	global_position.y = _base_y
	body_entered.connect(_on_body_entered)
	await get_tree().process_frame
	var players := get_tree().get_nodes_in_group("player")
	if players.size() > 0:
		_player = players[0]


func _physics_process(delta: float) -> void:
	if _collected or not _player or not is_instance_valid(_player):
		return

	# Bob up and down
	_base_y = global_position.y
	global_position.y = _base_y + sin(Time.get_ticks_msec() * 0.001 * BOB_SPEED) * BOB_AMPLITUDE

	# Drift toward player when close
	var dist := global_position.distance_to(_player.global_position)
	if dist < PICKUP_RANGE:
		var dir := (_player.global_position - global_position).normalized()
		global_position += dir * DRIFT_SPEED * delta


func _on_body_entered(body: Node3D) -> void:
	if _collected:
		return
	if not body.is_in_group("player"):
		return
	_collected = true
	# Pickup tween: scale down and free
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector3.ZERO, 0.15).set_ease(Tween.EASE_IN)
	tw.tween_callback(queue_free)
```

**Step 3: Write the Thanks orb scene file**

```
[gd_scene load_steps=4 format=3]

[ext_resource type="Script" path="res://scripts/pickups/thanks_orb.gd" id="1_orb"]

[sub_resource type="SphereMesh" id="SphereMesh_orb"]
radius = 0.15
height = 0.3

[sub_resource type="StandardMaterial3D" id="Mat_orb"]
albedo_color = Color(0.95, 0.8, 0.2, 1)
emission_enabled = true
emission = Color(1.0, 0.85, 0.3, 1)
emission_energy_multiplier = 1.5

[sub_resource type="SphereShape3D" id="SphereShape3D_orb"]
radius = 0.3

[node name="ThanksOrb" type="Area3D"]
collision_layer = 0
collision_mask = 1
script = ExtResource("1_orb")

[node name="OrbMesh" type="MeshInstance3D" parent="."]
mesh = SubResource("SphereMesh_orb")
surface_material_override/0 = SubResource("Mat_orb")

[node name="Collider" type="CollisionShape3D" parent="."]
shape = SubResource("SphereShape3D_orb")
```

**Step 4: Validate**

Run: `make run-headless`
Expected: No errors related to `thanks_orb`.

**Step 5: Commit**

```bash
git add scripts/pickups/thanks_orb.gd scenes/pickups/thanks_orb.tscn
git commit -m "Add Thanks orb collectible scene"
```

---

### Task 5: Megablob boss script and scene

**Files:**
- Create: `scripts/enemies/megablob.gd`
- Create: `scenes/enemies/megablob.tscn`

This is the largest task. The script implements the full boss AI.

**Step 1: Write the Megablob script**

```gdscript
extends BaseEnemy

## Megablob — Wave 1 boss.
## Three attacks: Stalk & Lunge, Seismic Hop, Color Drain.
## Three phases: 100-60% HP, 60-30% HP, 30-0% HP (enrage).

# --- Attack enum ---
enum Attack { LUNGE, HOP, DRAIN }

# --- Top-level state ---
enum State { IDLE, CHOOSING, STALK_LUNGE, SEISMIC_HOP, COLOR_DRAIN, DEAD }

# --- Sub-states ---
enum LungeState { APPROACH, WINDUP, LUNGE, COOLDOWN }
enum HopState { CROUCH, AIRBORNE, SLAM, EXHAUSTION }
enum DrainState { TELEGRAPH, DRAINING, EXHALE }

# --- Phase definitions ---
var _phases := [
	{
		"hp_threshold": 0.6,
		"weights": { Attack.LUNGE: 60, Attack.HOP: 30, Attack.DRAIN: 10 },
		"windup": 0.6, "cooldown": 1.5,
		"hop_count_min": 2, "hop_count_max": 3,
		"drain_radius": 10.0,
	},
	{
		"hp_threshold": 0.3,
		"weights": { Attack.LUNGE: 40, Attack.HOP: 35, Attack.DRAIN: 25 },
		"windup": 0.4, "cooldown": 1.0,
		"hop_count_min": 4, "hop_count_max": 6,
		"drain_radius": 15.0,
	},
	{
		"hp_threshold": 0.0,
		"weights": { Attack.LUNGE: 30, Attack.HOP: 35, Attack.DRAIN: 35 },
		"windup": 0.3, "cooldown": 0.7,
		"hop_count_min": 6, "hop_count_max": 8,
		"drain_radius": 20.0,
	},
]

# --- Preloads ---
var _shockwave_scene: PackedScene = preload("res://scenes/enemies/shockwave.tscn")
var _thanks_orb_scene: PackedScene = preload("res://scenes/pickups/thanks_orb.tscn")

# --- Stalk & Lunge params ---
const APPROACH_SPEED := 1.5
const LUNGE_SPEED := 12.0
const LUNGE_RANGE := 7.0
const LUNGE_DURATION := 0.5
const LUNGE_TRAIL_WIDTH := 1.0

# --- Seismic Hop params ---
const HOP_CROUCH_TIME := 0.4
const HOP_AIRBORNE_TIME := 0.6
const HOP_PEAK_HEIGHT := 4.0
const HOP_TRACKING_STRENGTH := 0.3
const HOP_EXHAUSTION_TIME := 2.0

# --- Color Drain params ---
const DRAIN_TELEGRAPH_TIME := 1.0
const DRAIN_ACTIVE_TIME := 3.0
const DRAIN_EXHALE_TIME := 1.0
const DRAIN_SWELL_SCALE := 1.2

# --- Idle ---
const IDLE_MIN := 0.5
const IDLE_MAX := 1.0

# --- Death ---
const DEATH_ORB_COUNT := 18
const DEATH_SPLATTER_COUNT := 12
const DEATH_SPLATTER_RADIUS := 3.0

# --- State ---
var _state: State = State.IDLE
var _state_timer: float = 0.0
var _current_phase: Dictionary
var _last_attack: Attack = Attack.LUNGE

# Lunge sub-state
var _lunge_sub: LungeState = LungeState.APPROACH
var _lunge_direction: Vector3 = Vector3.ZERO
var _lunge_start_pos: Vector3 = Vector3.ZERO

# Hop sub-state
var _hop_sub: HopState = HopState.CROUCH
var _hops_remaining: int = 0
var _hop_target_pos: Vector3 = Vector3.ZERO
var _hop_start_pos: Vector3 = Vector3.ZERO
var _hop_start_y: float = 0.0

# Drain sub-state
var _drain_sub: DrainState = DrainState.TELEGRAPH
var _drain_elapsed: float = 0.0

# Keep track of mesh for visual tweens
var _boss_mesh: MeshInstance3D


func _on_ready() -> void:
	_current_phase = _phases[0]
	_boss_mesh = _find_mesh()
	_state = State.IDLE
	_state_timer = 1.0  # brief pause before first attack


func _physics_process(delta: float) -> void:
	if _state == State.DEAD:
		return
	if _dying:
		return
	if not _target or not is_instance_valid(_target):
		return

	_check_paint_debuffs(delta)

	match _state:
		State.IDLE:
			_process_idle(delta)
		State.CHOOSING:
			_choose_attack()
		State.STALK_LUNGE:
			_process_stalk_lunge(delta)
		State.SEISMIC_HOP:
			_process_seismic_hop(delta)
		State.COLOR_DRAIN:
			_process_color_drain(delta)


# ---------------------------------------------------------------
# Phase management
# ---------------------------------------------------------------

func _update_phase() -> void:
	var hp_pct := hp / max_hp
	for phase: Dictionary in _phases:
		if hp_pct > phase["hp_threshold"]:
			_current_phase = phase
			return
	_current_phase = _phases[-1]


# ---------------------------------------------------------------
# IDLE
# ---------------------------------------------------------------

func _process_idle(delta: float) -> void:
	_state_timer -= delta
	velocity = Vector3.ZERO
	if _state_timer <= 0.0:
		_state = State.CHOOSING


# ---------------------------------------------------------------
# CHOOSING — weighted random attack selection
# ---------------------------------------------------------------

func _choose_attack() -> void:
	var weights: Dictionary = _current_phase["weights"]
	var total := 0.0
	for w: float in weights.values():
		total += w

	var attack := _roll_attack(weights, total)
	# Reroll once if same as last attack
	if attack == _last_attack:
		attack = _roll_attack(weights, total)
	_last_attack = attack

	match attack:
		Attack.LUNGE:
			_enter_stalk_lunge()
		Attack.HOP:
			_enter_seismic_hop()
		Attack.DRAIN:
			_enter_color_drain()


func _roll_attack(weights: Dictionary, total: float) -> Attack:
	var roll := randf() * total
	var cumulative := 0.0
	for attack_type: Attack in weights:
		cumulative += weights[attack_type]
		if roll <= cumulative:
			return attack_type
	return Attack.LUNGE


# ---------------------------------------------------------------
# STALK & LUNGE
# ---------------------------------------------------------------

func _enter_stalk_lunge() -> void:
	_state = State.STALK_LUNGE
	_lunge_sub = LungeState.APPROACH


func _process_stalk_lunge(delta: float) -> void:
	match _lunge_sub:
		LungeState.APPROACH:
			_sl_approach(delta)
		LungeState.WINDUP:
			_sl_windup(delta)
		LungeState.LUNGE:
			_sl_lunge(delta)
		LungeState.COOLDOWN:
			_sl_cooldown(delta)


func _sl_approach(delta: float) -> void:
	var to_target := _target.global_position - global_position
	to_target.y = 0.0
	var dist := to_target.length()
	velocity = to_target.normalized() * APPROACH_SPEED * _paint_speed_multiplier
	move_and_slide()
	if dist <= LUNGE_RANGE:
		_sl_enter_windup()


func _sl_enter_windup() -> void:
	_lunge_sub = LungeState.WINDUP
	_state_timer = _current_phase["windup"]
	velocity = Vector3.ZERO
	var to_target := _target.global_position - global_position
	to_target.y = 0.0
	_lunge_direction = to_target.normalized()
	_lunge_start_pos = global_position
	if _boss_mesh:
		var tw := create_tween()
		tw.tween_property(_boss_mesh, "scale", Vector3(1.3, 0.6, 1.3), _state_timer)


func _sl_windup(delta: float) -> void:
	_state_timer -= delta
	velocity = Vector3.ZERO
	if _state_timer <= 0.0:
		_sl_enter_lunge()


func _sl_enter_lunge() -> void:
	_lunge_sub = LungeState.LUNGE
	_state_timer = LUNGE_DURATION
	_lunge_start_pos = global_position
	if _boss_mesh:
		_boss_mesh.scale = Vector3(0.7, 1.0, 1.4)
		if _lunge_direction.length() > 0.01:
			_boss_mesh.rotation.y = atan2(_lunge_direction.x, _lunge_direction.z)


func _sl_lunge(delta: float) -> void:
	_state_timer -= delta
	velocity = _lunge_direction * LUNGE_SPEED * _paint_speed_multiplier
	move_and_slide()
	if _state_timer <= 0.0:
		# Draw erase trail from start to current position
		PaintManager.erase_line(_lunge_start_pos, global_position, LUNGE_TRAIL_WIDTH)
		_sl_enter_cooldown()


func _sl_enter_cooldown() -> void:
	_lunge_sub = LungeState.COOLDOWN
	_state_timer = _current_phase["cooldown"]
	velocity = Vector3.ZERO
	if _boss_mesh:
		var tw := create_tween()
		tw.tween_property(_boss_mesh, "scale", Vector3.ONE, 0.2)
		tw.parallel().tween_property(_boss_mesh, "rotation", Vector3.ZERO, 0.2)


func _sl_cooldown(delta: float) -> void:
	_state_timer -= delta
	if _state_timer <= 0.0:
		_enter_idle()


# ---------------------------------------------------------------
# SEISMIC HOP
# ---------------------------------------------------------------

func _enter_seismic_hop() -> void:
	_state = State.SEISMIC_HOP
	_hop_sub = HopState.CROUCH
	_state_timer = HOP_CROUCH_TIME
	_hops_remaining = randi_range(
		_current_phase["hop_count_min"],
		_current_phase["hop_count_max"]
	)
	_hop_start_y = global_position.y
	velocity = Vector3.ZERO
	# Crouch visual
	if _boss_mesh:
		var tw := create_tween()
		tw.tween_property(_boss_mesh, "scale", Vector3(1.2, 0.5, 1.2), HOP_CROUCH_TIME)


func _process_seismic_hop(delta: float) -> void:
	match _hop_sub:
		HopState.CROUCH:
			_hop_crouch(delta)
		HopState.AIRBORNE:
			_hop_airborne(delta)
		HopState.SLAM:
			_hop_slam(delta)
		HopState.EXHAUSTION:
			_hop_exhaustion(delta)


func _hop_crouch(delta: float) -> void:
	_state_timer -= delta
	velocity = Vector3.ZERO
	if _state_timer <= 0.0:
		_hop_launch()


func _hop_launch() -> void:
	_hop_sub = HopState.AIRBORNE
	_state_timer = HOP_AIRBORNE_TIME
	_hop_start_pos = global_position
	_hop_target_pos = _target.global_position
	_hop_target_pos.y = _hop_start_y
	if _boss_mesh:
		_boss_mesh.scale = Vector3.ONE


func _hop_airborne(delta: float) -> void:
	_state_timer -= delta
	var t := 1.0 - (_state_timer / HOP_AIRBORNE_TIME)
	t = clampf(t, 0.0, 1.0)

	# Horizontal: lerp toward target with tracking
	var target_xz := _hop_start_pos.lerp(_hop_target_pos, t)
	# Slight tracking toward current player position
	var track_offset := (_target.global_position - _hop_target_pos) * HOP_TRACKING_STRENGTH * t
	track_offset.y = 0.0
	target_xz += track_offset
	global_position.x = target_xz.x
	global_position.z = target_xz.z

	# Vertical: parabolic arc
	var arc_height := 4.0 * HOP_PEAK_HEIGHT * t * (1.0 - t)
	global_position.y = _hop_start_y + arc_height

	velocity = Vector3.ZERO  # using direct position, not velocity

	if _state_timer <= 0.0:
		_hop_land()


func _hop_land() -> void:
	_hop_sub = HopState.SLAM
	global_position.y = _hop_start_y
	_state_timer = 0.15  # brief slam freeze

	# Spawn shockwave
	var shockwave := _shockwave_scene.instantiate() as Area3D
	get_tree().current_scene.add_child(shockwave)
	shockwave.global_position = global_position
	shockwave.global_position.y = 0.1

	# Visual slam
	if _boss_mesh:
		_boss_mesh.scale = Vector3(1.3, 0.7, 1.3)

	_hops_remaining -= 1


func _hop_slam(delta: float) -> void:
	_state_timer -= delta
	velocity = Vector3.ZERO
	if _state_timer <= 0.0:
		if _hops_remaining > 0:
			# Chain into next hop
			_hop_sub = HopState.CROUCH
			_state_timer = 0.15  # quick crouch between chained hops
			if _boss_mesh:
				var tw := create_tween()
				tw.tween_property(_boss_mesh, "scale", Vector3(1.2, 0.5, 1.2), 0.15)
		else:
			_hop_enter_exhaustion()


func _hop_enter_exhaustion() -> void:
	_hop_sub = HopState.EXHAUSTION
	_state_timer = HOP_EXHAUSTION_TIME
	velocity = Vector3.ZERO
	if _boss_mesh:
		var tw := create_tween()
		tw.tween_property(_boss_mesh, "scale", Vector3.ONE, 0.3)


func _hop_exhaustion(delta: float) -> void:
	_state_timer -= delta
	if _state_timer <= 0.0:
		_enter_idle()


# ---------------------------------------------------------------
# COLOR DRAIN
# ---------------------------------------------------------------

func _enter_color_drain() -> void:
	_state = State.COLOR_DRAIN
	_drain_sub = DrainState.TELEGRAPH
	_state_timer = DRAIN_TELEGRAPH_TIME
	_drain_elapsed = 0.0
	velocity = Vector3.ZERO
	# Swell up visual
	if _boss_mesh:
		var tw := create_tween()
		tw.tween_property(_boss_mesh, "scale", Vector3.ONE * DRAIN_SWELL_SCALE, DRAIN_TELEGRAPH_TIME)


func _process_color_drain(delta: float) -> void:
	match _drain_sub:
		DrainState.TELEGRAPH:
			_drain_telegraph(delta)
		DrainState.DRAINING:
			_drain_active(delta)
		DrainState.EXHALE:
			_drain_exhale(delta)


func _drain_telegraph(delta: float) -> void:
	_state_timer -= delta
	velocity = Vector3.ZERO
	if _state_timer <= 0.0:
		_drain_sub = DrainState.DRAINING
		_state_timer = DRAIN_ACTIVE_TIME
		_drain_elapsed = 0.0


func _drain_active(delta: float) -> void:
	_state_timer -= delta
	_drain_elapsed += delta
	velocity = Vector3.ZERO
	# Progressive erase: radius grows from 30% to 100% over the drain duration
	var progress := clampf(_drain_elapsed / DRAIN_ACTIVE_TIME, 0.0, 1.0)
	var current_radius: float = _current_phase["drain_radius"] * lerpf(0.3, 1.0, progress)
	PaintManager.erase_radius(global_position, current_radius)
	if _state_timer <= 0.0:
		_drain_enter_exhale()


func _drain_enter_exhale() -> void:
	_drain_sub = DrainState.EXHALE
	_state_timer = DRAIN_EXHALE_TIME
	# Shrink back
	if _boss_mesh:
		var tw := create_tween()
		tw.tween_property(_boss_mesh, "scale", Vector3.ONE, DRAIN_EXHALE_TIME)


func _drain_exhale(delta: float) -> void:
	_state_timer -= delta
	velocity = Vector3.ZERO
	if _state_timer <= 0.0:
		_enter_idle()


# ---------------------------------------------------------------
# Shared helpers
# ---------------------------------------------------------------

func _enter_idle() -> void:
	_state = State.IDLE
	_state_timer = randf_range(IDLE_MIN, IDLE_MAX)
	velocity = Vector3.ZERO


func take_damage(amount: float) -> void:
	if _dying or _state == State.DEAD:
		return
	hp -= amount
	_flash_hit()
	_update_phase()
	if hp <= 0.0:
		_die()


func _die() -> void:
	_state = State.DEAD
	_dying = true
	velocity = Vector3.ZERO
	remove_from_group("enemies")
	enemy_died.emit(self)

	# Paint eruption: splatter in all directions
	var colors := [
		Color(0.9, 0.2, 0.1),  # red
		Color(0.1, 0.8, 0.2),  # green
		Color(0.2, 0.3, 0.9),  # blue
		Color(0.95, 0.85, 0.1),  # yellow
		Color(0.95, 0.5, 0.05),  # orange
		Color(0.6, 0.2, 0.8),  # purple
	]
	for i in DEATH_SPLATTER_COUNT:
		var angle := (float(i) / DEATH_SPLATTER_COUNT) * TAU
		var dist := randf_range(2.0, 8.0)
		var splat_pos := global_position + Vector3(cos(angle) * dist, 0.0, sin(angle) * dist)
		var color: Color = colors[i % colors.size()]
		PaintManager.splatter(splat_pos, color, DEATH_SPLATTER_RADIUS)

	# Spawn Thanks orbs
	for i in DEATH_ORB_COUNT:
		var orb := _thanks_orb_scene.instantiate() as Area3D
		get_tree().current_scene.add_child(orb)
		var angle := randf() * TAU
		var dist := randf_range(2.0, 8.0)
		orb.global_position = global_position + Vector3(cos(angle) * dist, 0.0, sin(angle) * dist)

	# Death tween: flash, freeze, scale down
	if _boss_mesh:
		var mat := _boss_mesh.get_active_material(0) as StandardMaterial3D
		if mat:
			mat.albedo_color = Color.WHITE
	var tw := create_tween()
	tw.tween_interval(0.5)  # freeze frame
	tw.tween_property(self, "scale", Vector3.ZERO, 0.5).set_ease(Tween.EASE_IN)
	tw.tween_callback(queue_free)
```

**Step 2: Write the Megablob scene file**

The boss is a 3-4x scaled blob. Use a sphere mesh scaled up with a dark charcoal color.

```
[gd_scene load_steps=4 format=3]

[ext_resource type="Script" path="res://scripts/enemies/megablob.gd" id="1_mega"]

[sub_resource type="SphereMesh" id="SphereMesh_mega"]
radius = 1.5
height = 1.8

[sub_resource type="StandardMaterial3D" id="Mat_mega"]
albedo_color = Color(0.15, 0.15, 0.18, 1)

[sub_resource type="SphereShape3D" id="SphereShape3D_mega"]
radius = 1.5

[node name="Megablob" type="CharacterBody3D"]
collision_layer = 2
collision_mask = 5
script = ExtResource("1_mega")
max_hp = 400.0
contact_damage = 25.0

[node name="BlobMesh" type="MeshInstance3D" parent="."]
transform = Transform3D(1, 0, 0, 0, 0.6, 0, 0, 0, 1, 0, 0.9, 0)
mesh = SubResource("SphereMesh_mega")
surface_material_override/0 = SubResource("Mat_mega")

[node name="Collider" type="CollisionShape3D" parent="."]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0.9, 0)
shape = SubResource("SphereShape3D_mega")
```

**Step 3: Validate**

Run: `make run-headless`
Expected: No parse/load errors. The scene won't be spawned yet (no WaveManager), but it should load cleanly.

**Step 4: Commit**

```bash
git add scripts/enemies/megablob.gd scenes/enemies/megablob.tscn
git commit -m "Add Megablob boss with 3 attacks and phase system"
```

---

### Task 6: WaveManager

**Files:**
- Create: `scripts/systems/wave_manager.gd`

**Step 1: Write the WaveManager script**

```gdscript
extends Node

## Drives the wave → boss → wave game loop.
## Add as a child of the main scene. Call configure() after level is loaded.

signal wave_started(wave_num: int)
signal boss_spawned(boss: Node)
signal boss_defeated
signal wave_completed(wave_num: int)
signal all_waves_completed

enum WaveState { IDLE, SPAWNING, CLEARING, BOSS, VICTORY, NEXT_WAVE }

@export var clear_timeout: float = 5.0  # seconds before force-killing stragglers
@export var victory_pause: float = 3.0  # seconds to collect orbs after boss

var _state: WaveState = WaveState.IDLE
var _state_timer: float = 0.0
var _current_wave: int = 0
var _spawner: Node3D
var _player: Node3D
var _boss: Node = null
var _level_bounds: AABB

var waves := [
	{
		"duration": 120.0,
		"max_enemies": 15,
		"spawn_interval": 3.0,
		"min_interval": 0.8,
		"spawn_acceleration": 0.95,
		"boss_scene": preload("res://scenes/enemies/megablob.tscn"),
	},
	{
		"duration": 120.0,
		"max_enemies": 20,
		"spawn_interval": 2.5,
		"min_interval": 0.6,
		"spawn_acceleration": 0.93,
		"boss_scene": null,  # placeholder for future bosses
	},
]


func configure(spawner: Node3D, player: Node3D, bounds: AABB) -> void:
	_spawner = spawner
	_player = player
	_level_bounds = bounds
	start_wave(0)


func start_wave(wave_index: int) -> void:
	if wave_index >= waves.size():
		all_waves_completed.emit()
		return

	_current_wave = wave_index
	var wave_def: Dictionary = waves[_current_wave]

	# Configure and start spawner
	_spawner.configure(8.0, 12.0, wave_def["max_enemies"], _level_bounds)
	_spawner.initial_spawn_interval = wave_def["spawn_interval"]
	_spawner.min_spawn_interval = wave_def["min_interval"]
	_spawner.spawn_acceleration = wave_def["spawn_acceleration"]
	_spawner.start()

	_state = WaveState.SPAWNING
	_state_timer = wave_def["duration"]
	wave_started.emit(_current_wave + 1)


func get_current_wave() -> int:
	return _current_wave + 1


func get_state() -> WaveState:
	return _state


func _process(delta: float) -> void:
	match _state:
		WaveState.SPAWNING:
			_process_spawning(delta)
		WaveState.CLEARING:
			_process_clearing(delta)
		WaveState.BOSS:
			_process_boss(delta)
		WaveState.VICTORY:
			_process_victory(delta)
		WaveState.NEXT_WAVE:
			_advance_wave()


func _process_spawning(delta: float) -> void:
	_state_timer -= delta
	if _state_timer <= 0.0:
		_spawner.stop()
		_state = WaveState.CLEARING
		_state_timer = clear_timeout


func _process_clearing(delta: float) -> void:
	_state_timer -= delta
	var enemy_count := get_tree().get_nodes_in_group("enemies").size()
	if enemy_count == 0 or _state_timer <= 0.0:
		# Force clear any remaining
		if enemy_count > 0:
			_spawner.clear_all_enemies()
		_spawn_boss()


func _spawn_boss() -> void:
	var wave_def: Dictionary = waves[_current_wave]
	var boss_scene: PackedScene = wave_def.get("boss_scene")
	if not boss_scene:
		# No boss for this wave, skip to victory
		_state = WaveState.VICTORY
		_state_timer = victory_pause
		wave_completed.emit(_current_wave + 1)
		return

	_state = WaveState.BOSS

	_boss = boss_scene.instantiate()
	get_tree().current_scene.add_child(_boss)

	# Spawn boss at a distance from the player
	var spawn_offset := Vector3(10.0, 0.0, 10.0)
	if _player and is_instance_valid(_player):
		_boss.global_position = _player.global_position + spawn_offset
	_boss.global_position.y = 0.0

	# Clamp to level bounds
	if _level_bounds.size.length() > 0.0:
		_boss.global_position.x = clampf(
			_boss.global_position.x, _level_bounds.position.x + 2.0, _level_bounds.end.x - 2.0
		)
		_boss.global_position.z = clampf(
			_boss.global_position.z, _level_bounds.position.z + 2.0, _level_bounds.end.z - 2.0
		)

	_boss.enemy_died.connect(_on_boss_died)
	boss_spawned.emit(_boss)


func _on_boss_died(_enemy: CharacterBody3D) -> void:
	_boss = null
	boss_defeated.emit()
	_state = WaveState.VICTORY
	_state_timer = victory_pause
	wave_completed.emit(_current_wave + 1)


func _process_boss(_delta: float) -> void:
	# Just wait for boss_died signal
	if _boss and not is_instance_valid(_boss):
		_boss = null
		boss_defeated.emit()
		_state = WaveState.VICTORY
		_state_timer = victory_pause
		wave_completed.emit(_current_wave + 1)


func _process_victory(delta: float) -> void:
	_state_timer -= delta
	if _state_timer <= 0.0:
		_state = WaveState.NEXT_WAVE


func _advance_wave() -> void:
	start_wave(_current_wave + 1)
```

**Step 2: Validate**

Run: `make run-headless`
Expected: No parse errors. WaveManager isn't wired into the scene yet, so it won't run.

**Step 3: Commit**

```bash
git add scripts/systems/wave_manager.gd
git commit -m "Add WaveManager with full wave state machine"
```

---

### Task 7: Wire everything into the main scene

**Files:**
- Modify: `scripts/main.gd`
- Modify: `scenes/main.tscn`

**Step 1: Update `scenes/main.tscn`**

Add the WaveManager node, boss health bar, and wave label to the scene. Add these nodes to the .tscn file:

After the `EnemySpawner` node (after line 60), add:
```
[ext_resource type="Script" path="res://scripts/systems/wave_manager.gd" id="14_wavemanager"]
```
(Add this line in the ext_resource block at the top of the file, adjusting load_steps count.)

Add these nodes at the end of the file, before the closing:
```
[node name="WaveManager" type="Node" parent="."]
script = ExtResource("14_wavemanager")

[node name="WaveLabel" type="Label" parent="UILayer"]
offset_left = 540.0
offset_top = 20.0
offset_right = 740.0
offset_bottom = 50.0
horizontal_alignment = 1
text = "Wave 1"

[node name="BossHealthBar" type="ProgressBar" parent="UILayer"]
visible = false
offset_left = 340.0
offset_top = 680.0
offset_right = 940.0
offset_bottom = 705.0
max_value = 400.0
value = 400.0
show_percentage = false

[node name="BossLabel" type="Label" parent="UILayer"]
visible = false
offset_left = 340.0
offset_top = 655.0
offset_right = 940.0
offset_bottom = 678.0
horizontal_alignment = 1
text = "MEGABLOB"
```

Update `load_steps` at the top of the file: increment by 1 (for the new ext_resource).

**Step 2: Update `scripts/main.gd`**

Replace the entire file with the updated version that uses WaveManager:

```gdscript
extends Node3D

## Main scene controller. Wires up UI, contact damage, wave system, and game-over state.

@onready var player: CharacterBody3D = $Player
@onready var health_bar: ProgressBar = $UILayer/HealthBar
@onready var buff_indicator: Label = $UILayer/BuffIndicator
@onready var game_over_label: Label = $UILayer/GameOverLabel
@onready var damage_area: Area3D = $Player/DamageArea
@onready var level_builder: LevelBuilder = $LevelBuilder
@onready var enemy_spawner: Node3D = $EnemySpawner
@onready var wave_manager: Node = $WaveManager
@onready var wave_label: Label = $UILayer/WaveLabel
@onready var boss_health_bar: ProgressBar = $UILayer/BossHealthBar
@onready var boss_label: Label = $UILayer/BossLabel

var _contact_enemies: Dictionary = {}  # enemy -> timer
var _contact_damage_interval: float = 0.5
var _current_boss: Node = null


func _ready() -> void:
	player.health_changed.connect(_on_health_changed)
	player.player_died.connect(_on_player_died)
	damage_area.body_entered.connect(_on_damage_area_body_entered)
	damage_area.body_exited.connect(_on_damage_area_body_exited)

	# Wave manager signals
	wave_manager.wave_started.connect(_on_wave_started)
	wave_manager.boss_spawned.connect(_on_boss_spawned)
	wave_manager.boss_defeated.connect(_on_boss_defeated)
	wave_manager.all_waves_completed.connect(_on_all_waves_completed)

	# Load level
	level_builder.build_from_file("res://data/levels/level_01_sunken_gallery.json")

	# Resize paint decal to computed world bounds
	var bounds := level_builder.get_world_bounds()
	var ws := level_builder.get_world_size()
	var center := Vector2(bounds.position.x + bounds.size.x * 0.5, bounds.position.z + bounds.size.z * 0.5)
	PaintManager.set_world_bounds(center, ws)
	$PaintDecal.size = Vector3(ws, 5, ws)
	$PaintDecal.global_position = Vector3(center.x, 2.5, center.y)

	# Move player to spawn
	player.global_position = level_builder.get_player_spawn()

	# Configure and start wave system
	wave_manager.configure(enemy_spawner, player, bounds)


func _process(delta: float) -> void:
	_process_contact_damage(delta)
	_update_buff_indicator()
	_update_boss_health_bar()

	if player.is_dead and Input.is_physical_key_pressed(KEY_R):
		get_tree().reload_current_scene()


func _process_contact_damage(delta: float) -> void:
	if player.is_dead:
		return

	var to_remove := []
	for enemy in _contact_enemies:
		if not is_instance_valid(enemy):
			to_remove.append(enemy)
			continue
		_contact_enemies[enemy] -= delta
		if _contact_enemies[enemy] <= 0.0:
			var dmg := 10.0
			if "contact_damage" in enemy:
				dmg = enemy.contact_damage
			player.take_damage(dmg)
			_contact_enemies[enemy] = _contact_damage_interval

	for enemy in to_remove:
		_contact_enemies.erase(enemy)


func _on_damage_area_body_entered(body: Node3D) -> void:
	if body.is_in_group("enemies"):
		_contact_enemies[body] = 0.0


func _on_damage_area_body_exited(body: Node3D) -> void:
	_contact_enemies.erase(body)


func _on_health_changed(current_hp: float, max_hp: float) -> void:
	health_bar.max_value = max_hp
	health_bar.value = current_hp


func _on_player_died() -> void:
	game_over_label.visible = true


func _update_buff_indicator() -> void:
	if player.has_modifier_from(&"paint_yellow"):
		buff_indicator.text = "SPEED x%.1f" % player.get_stat(&"speed")
		buff_indicator.add_theme_color_override("font_color", Color(0.95, 0.85, 0.1))
	elif player.has_modifier_from(&"paint_orange"):
		buff_indicator.text = "ATTACK SPEED x%.1f" % player.get_stat(&"attack_speed")
		buff_indicator.add_theme_color_override("font_color", Color(0.95, 0.5, 0.05))
	else:
		buff_indicator.text = ""


# --- Wave system callbacks ---

func _on_wave_started(wave_num: int) -> void:
	wave_label.text = "Wave %d" % wave_num


func _on_boss_spawned(boss: Node) -> void:
	_current_boss = boss
	wave_label.text = "BOSS!"
	boss_health_bar.visible = true
	boss_label.visible = true
	if "max_hp" in boss:
		boss_health_bar.max_value = boss.max_hp
		boss_health_bar.value = boss.hp


func _on_boss_defeated() -> void:
	_current_boss = null
	boss_health_bar.visible = false
	boss_label.visible = false


func _on_all_waves_completed() -> void:
	wave_label.text = "Victory!"


func _update_boss_health_bar() -> void:
	if _current_boss and is_instance_valid(_current_boss):
		boss_health_bar.value = _current_boss.hp
```

**Step 3: Validate**

Run: `make run-headless`
Expected: No parse/load errors. If the .tscn edits have formatting issues, Godot will report them here.

**Step 4: Smoke test**

Run: `make run`
Expected: Game starts, "Wave 1" label visible, enemies spawn. After ~2 minutes (or reduce `duration` temporarily to 10s for faster testing), enemies clear, Megablob spawns. Boss health bar appears. Boss attacks the player with Stalk & Lunge, Seismic Hop, and Color Drain. On death: paint erupts, Thanks orbs scatter, boss health bar hides, "Wave 2" starts.

**Step 5: Commit**

```bash
git add scripts/main.gd scenes/main.tscn
git commit -m "Wire WaveManager and boss UI into main scene"
```

---

### Task 8: Playtest and tune

This is not a code task — it's a manual validation pass.

**Step 1: Reduce wave 1 duration for testing**

Temporarily change `"duration": 120.0` to `"duration": 15.0` in `wave_manager.gd` line for wave 0. This lets you reach the boss quickly.

**Step 2: Run the game and verify each boss behavior**

Run: `make run`

Checklist:
- [ ] Wave label shows "Wave 1" on start
- [ ] Enemies spawn and can be killed normally
- [ ] After wave timer expires, remaining enemies are cleared
- [ ] Megablob spawns, "BOSS!" label appears, boss health bar shows
- [ ] Stalk & Lunge: boss walks slowly, squashes on windup, lunges, leaves erase trail, sits in cooldown
- [ ] Seismic Hop: boss crouches, hops in arc toward player, shockwave on each landing deals damage, exhaustion window after final hop
- [ ] Color Drain: boss swells, erases paint in expanding radius, shrinks back
- [ ] Phases: attacks get faster/more aggressive as HP drops (60%, 30% thresholds)
- [ ] Death: paint splatters outward in all colors, Thanks orbs scatter, boss disappears
- [ ] After boss death: boss UI hides, "Wave 2" starts after brief pause
- [ ] Contact damage works on the boss (walking into it hurts)
- [ ] Paint debuffs work on the boss (blue ground slows it, red/purple damages it)

**Step 3: Revert wave duration**

Change `"duration": 15.0` back to `"duration": 120.0`.

**Step 4: Commit any tuning adjustments**

```bash
git add -u
git commit -m "Tune Megablob and wave parameters after playtest"
```
