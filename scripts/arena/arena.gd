class_name Arena
extends Node3D

## The single run arena. Owns world bounds and the player spawn point.
## Per-boss dressing variants attach here in M3 (see master implementation plan).

const WORLD_SIZE := 50.0

@onready var player_spawn: Marker3D = $PlayerSpawn


## Axis-aligned bounds of the playable area, matching the old LevelBuilder contract.
func get_world_bounds() -> AABB:
	return AABB(
		Vector3(-WORLD_SIZE * 0.5, 0.0, -WORLD_SIZE * 0.5),
		Vector3(WORLD_SIZE, 3.0, WORLD_SIZE)
	)


## World size plus padding — sizes the paint coverage decal.
func get_world_size() -> float:
	return WORLD_SIZE + 4.0


func get_player_spawn() -> Vector3:
	return player_spawn.global_position
