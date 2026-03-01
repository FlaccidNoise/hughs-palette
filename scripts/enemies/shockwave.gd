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
