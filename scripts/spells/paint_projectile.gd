extends Area3D

## World geometry layer. The stopping surface is looked up here only — enemies
## (layer 2) get an attached splat instead of a world decal.
const WORLD_LAYER := 4
## How far back along the flight line the surface probe starts. The Area3D
## overlap that ends the shot fires once the projectile is already inside the
## surface, so the probe has to begin behind it to find the face.
const SURFACE_PROBE_BACK := 1.0
## How far past the stopping point the probe still looks, for the frame where
## the overlap fires just short of contact.
const SURFACE_PROBE_AHEAD := 0.5

@export var speed: float = 15.0
@export var base_damage: float = 0.0
@export var lifetime: float = 3.0
@export var paint_color := Color(0.9, 0.1, 0.1, 1.0)
@export var paint_radius: float = 3.0
@export var apply_slow: bool = false
@export var apply_dot: bool = false

var _direction := Vector3.FORWARD
var _damage_multiplier: float = 1.0
var _age: float = 0.0
var _hit: bool = false


func setup(direction: Vector3, damage_multiplier: float = 1.0) -> void:
	_direction = direction.normalized()
	_damage_multiplier = damage_multiplier


func _ready() -> void:
	body_entered.connect(_on_body_entered)


func _physics_process(delta: float) -> void:
	if _hit:
		return

	global_position += _direction * speed * delta

	_age += delta
	if _age >= lifetime:
		ImpactVFX.burst(get_parent(), global_position, paint_color, 10, 1.0)
		if PaintManager:
			PaintManager.splatter(global_position, paint_color, paint_radius)
		if AudioManager:
			AudioManager.play_sfx("paint_splat", global_position)
		queue_free()
		return

	# Active overlap polling — backup for body_entered signal which can miss
	# with direct position changes on Area3D
	for body in get_overlapping_bodies():
		_handle_hit(body)
		return


func _on_body_entered(body: Node3D) -> void:
	_handle_hit(body)


func _handle_hit(body: Node3D) -> void:
	if _hit:
		return
	_hit = true

	# The shot must visibly die where it stops — without a pop at the contact
	# point the hit reads as a pass-through (owner playtests round 3 + 4).
	ImpactVFX.burst(get_parent(), global_position, paint_color, 14, 1.2)

	if body.is_in_group("enemies"):
		if base_damage > 0.0 and body.has_method("take_damage"):
			body.take_damage(base_damage * _damage_multiplier)
		if apply_slow and body.has_method("apply_slow"):
			body.apply_slow()
		if apply_dot and body.has_method("apply_dot"):
			body.apply_dot()
		if AudioManager:
			AudioManager.play_sfx("spell_impact", global_position)

	if PaintManager:
		# Paint where the shot actually stopped, on the surface that stopped
		# it: a real normal is what lets the splat pool wrap the prop instead
		# of leaving a speckle beside the floor blob (#464).
		var impact_pos := global_position
		var impact_normal := Vector3.ZERO
		# The struck body travels with the hit: the pool clamps the splat to
		# that body's top face so it cannot smear across it.
		var impact_body: Node = body
		if not body.is_in_group("enemies"):
			var surface := _probe_stopping_surface()
			if not surface.is_empty():
				impact_pos = surface["position"]
				impact_normal = surface["normal"]
				impact_body = surface["collider"]
		PaintManager.splatter(
			impact_pos, paint_color, paint_radius, -1, impact_normal, impact_body
		)
	if AudioManager:
		AudioManager.play_sfx("paint_splat", global_position)

	queue_free()


## Contact point and normal of the world surface that stopped the shot, or an
## empty Dictionary when the probe finds none (the shot died in the open).
## Runs once, at death — never in the flight loop.
func _probe_stopping_surface() -> Dictionary:
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(
		global_position - _direction * SURFACE_PROBE_BACK,
		global_position + _direction * SURFACE_PROBE_AHEAD,
		WORLD_LAYER
	)
	return space.intersect_ray(query)
