extends StaticBody3D

## Ice Wall construct — spawned by IceWallSkill (Blue T2).
## Physically blocks enemy movement via StaticBody3D collision.
## Despawns after [duration] seconds via a shrink tween.
##
## TODO: Wall HP — enemies should be able to attack and destroy the wall.
## Blocked by enemy AI only targeting the player. Requires ai-programmer
## coordination to add wall as a targetable entity. (docs/spell-system-design.md)

var _duration: float = 5.0
var _timer: float = 0.0
var _dying: bool = false


## Call immediately after add_child(). Sets how long the wall persists.
func setup(duration: float) -> void:
	_duration = duration


func _process(delta: float) -> void:
	if _dying:
		return
	_timer += delta
	if _timer >= _duration:
		_shatter()


func _shatter() -> void:
	_dying = true
	# Disable collision immediately so enemies are no longer blocked
	for child in get_children():
		if child is CollisionShape3D:
			(child as CollisionShape3D).disabled = true

	var tween := create_tween()
	tween.tween_property(self, "scale", Vector3.ZERO, 0.25).set_ease(Tween.EASE_IN)
	tween.tween_callback(queue_free)
