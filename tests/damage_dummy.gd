extends CharacterBody3D

## Stationary test enemy: logs every take_damage call and nothing else.
## Suites that need exact per-hit numbers use this instead of a real enemy,
## whose AI movement and paint ticks would blur the assertion.

var hp := 1000.0
var damage_log: Array[float] = []


func take_damage(amount: float) -> void:
	hp -= amount
	damage_log.append(amount)
