extends BaseEnemy

## Megablob — Wave 1 boss.
## Three attacks: Stalk & Lunge, Seismic Hop, Color Drain.
## Three phases: 100-60% HP, 60-30% HP, 30-0% HP (enrage).

# --- Attack enum ---
enum Attack { LUNGE, HOP, DRAIN }


## The inherited default is &"blob" — the boss must report its own identity
## (thanks lookup in enemy_lifecycle.json, DevTools state.enemies type).
func _init() -> void:
	enemy_id = &"megablob"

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

	# Channel rule (combat-math.md): ground-paint ticks are 90% reduced while
	# channeling Color Drain; direct spell damage stays full.
	channel_paint_resistance = 0.1 if _state == State.COLOR_DRAIN else 1.0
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
	# A boss slamming the arena floor shakes the screen, hit or miss.
	ImpactFeel.shake(0.6)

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
	ImpactFeel.hit_shake(amount)
	_update_phase()
	if hp <= 0.0:
		_die()


## Boss ticks are quiet: hp and phase move and the boss health bar shows it.
## The flash stays on take_damage (real hits), never on per-frame sources.
func take_tick_damage(amount: float) -> void:
	if _dying or _state == State.DEAD:
		return
	hp -= amount
	_update_phase()
	if hp <= 0.0:
		_die()


func _die() -> void:
	_state = State.DEAD
	_dying = true
	velocity = Vector3.ZERO
	remove_from_group("enemies")
	enemy_restored.emit(self)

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

	# Spawn Thanks orbs (pooled — ThanksOrbPool pre-allocates and reuses)
	for i in DEATH_ORB_COUNT:
		var angle := randf() * TAU
		var dist := randf_range(2.0, 8.0)
		var orb_pos := global_position + Vector3(cos(angle) * dist, 0.0, sin(angle) * dist)
		ThanksOrbPool.spawn_orb(orb_pos)

	# Death tween: flash, freeze, scale down
	if _boss_mesh:
		var mat := _boss_mesh.get_active_material(0) as StandardMaterial3D
		if mat:
			mat.albedo_color = Color.WHITE
	var tw := create_tween()
	tw.tween_interval(0.5)  # freeze frame
	tw.tween_property(self, "scale", Vector3.ZERO, 0.5).set_ease(Tween.EASE_IN)
	tw.tween_callback(queue_free)
