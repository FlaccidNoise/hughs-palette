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
