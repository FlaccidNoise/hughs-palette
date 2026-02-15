@tool
class_name LevelBuilder
extends Node3D

## Builds a multi-room dungeon scene tree from a JSON level file.
## Uses GridMap for floor tiles and free-positioned Node3D instances for walls/props.
## Supports round-trip editing: load JSON → edit in Godot → export back to JSON.

const GRID_CELL_SIZE := 2.0
const CATALOG_PATH := "res://data/asset_catalog.json"
const MESHLIB_PATH := "res://resources/dungeon_floor_meshlib.tres"

# GridMap orthogonal index for Y-axis rotation
const ROTATION_MAP := {0: 0, 90: 10, 180: 16, 270: 22}

@export_file("*.json") var level_file: String
@export var _load_level: bool:
	set(value):
		if value:
			build_from_file(level_file)
@export var _save_level: bool:
	set(value):
		if value:
			export_to_file(level_file)

var _catalog: Dictionary = {}
var _mesh_library: MeshLibrary
var _world_bounds: AABB
var _player_spawn: Vector3
var _level_data: Dictionary = {}


func build_from_file(path: String) -> bool:
	if path.is_empty():
		push_error("LevelBuilder: No level file specified")
		return false

	var f := FileAccess.open(path, FileAccess.READ)
	if not f:
		push_error("LevelBuilder: Cannot open file: %s" % path)
		return false

	var json := JSON.new()
	var err := json.parse(f.get_as_text())
	f.close()
	if err != OK:
		push_error("LevelBuilder: JSON parse error at line %d: %s" % [json.get_error_line(), json.get_error_message()])
		return false

	return build_from_dict(json.data)


func build_from_dict(data: Dictionary) -> bool:
	clear_level()
	_level_data = data

	# Load catalog
	if not _load_catalog():
		return false

	# Load MeshLibrary
	_mesh_library = load(MESHLIB_PATH) as MeshLibrary
	if not _mesh_library:
		push_error("LevelBuilder: Cannot load MeshLibrary: %s" % MESHLIB_PATH)
		return false

	# Validate
	var errors := _validate(data)
	if errors.size() > 0:
		for e in errors:
			push_error("LevelBuilder: %s" % e)
		return false

	# Build rooms
	var rooms_node := Node3D.new()
	rooms_node.name = "Rooms"
	add_child(rooms_node)
	if Engine.is_editor_hint():
		rooms_node.owner = get_tree().edited_scene_root

	var grid_cell_size: float = _catalog.get("grid_cell_size", GRID_CELL_SIZE)

	for room_data in data.get("rooms", []):
		_build_room(room_data, rooms_node, grid_cell_size)

	# Build connections
	var connections_data: Array = data.get("connections", [])
	if connections_data.size() > 0:
		var connections_node := Node3D.new()
		connections_node.name = "Connections"
		add_child(connections_node)
		if Engine.is_editor_hint():
			connections_node.owner = get_tree().edited_scene_root

		for i in connections_data.size():
			_build_connection(connections_data[i], connections_node, i, data, grid_cell_size)

	# Compute world bounds
	_compute_world_bounds(data, grid_cell_size)

	# Set player spawn
	var spawn_settings: Dictionary = data.get("settings", {}).get("player_spawn", {})
	var spawn_room_id: String = spawn_settings.get("room", "")
	var spawn_x: float = spawn_settings.get("x", 0.0)
	var spawn_z: float = spawn_settings.get("z", 0.0)
	var spawn_origin := _get_room_origin(data, spawn_room_id)
	_player_spawn = Vector3(spawn_origin.x + spawn_x, 0.0, spawn_origin.y + spawn_z)

	print("LevelBuilder: Built level '%s' — %d rooms, %d connections" % [
		data.get("metadata", {}).get("name", "unnamed"),
		data.get("rooms", []).size(),
		connections_data.size(),
	])
	return true


func export_to_dict() -> Dictionary:
	if _level_data.is_empty():
		push_warning("LevelBuilder: No level data loaded for export")
		return {}
	# For full round-trip, rebuild from scene tree
	# For now, return the loaded data (positions are set via meta on nodes)
	return _level_data.duplicate(true)


func export_to_file(path: String) -> bool:
	if path.is_empty():
		push_error("LevelBuilder: No file path for export")
		return false

	var data := export_to_dict()
	if data.is_empty():
		return false

	var json_string := JSON.stringify(data, "\t")
	var f := FileAccess.open(path, FileAccess.WRITE)
	if not f:
		push_error("LevelBuilder: Cannot write file: %s" % path)
		return false
	f.store_string(json_string)
	f.close()
	print("LevelBuilder: Exported to %s" % path)
	return true


func clear_level() -> void:
	for child in get_children():
		child.queue_free()
	_world_bounds = AABB()
	_player_spawn = Vector3.ZERO
	_level_data = {}


func get_world_size() -> float:
	return maxf(_world_bounds.size.x, _world_bounds.size.z) + 4.0  # padding


func get_world_bounds() -> AABB:
	return _world_bounds


func get_player_spawn() -> Vector3:
	return _player_spawn


# --- Private ---


func _load_catalog() -> bool:
	var f := FileAccess.open(CATALOG_PATH, FileAccess.READ)
	if not f:
		push_error("LevelBuilder: Cannot open catalog: %s" % CATALOG_PATH)
		return false
	var json := JSON.new()
	var err := json.parse(f.get_as_text())
	f.close()
	if err != OK:
		push_error("LevelBuilder: Catalog parse error: %s" % json.get_error_message())
		return false
	_catalog = json.data
	return true


func _validate(data: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	var all_assets := {}
	for category in ["floors", "walls", "props"]:
		var cat: Dictionary = _catalog.get(category, {})
		for key in cat:
			all_assets[key] = true

	var room_ids := {}
	var rooms: Array = data.get("rooms", [])
	for room in rooms:
		var rid: String = room.get("id", "")
		if rid.is_empty():
			errors.append("Room missing 'id'")
			continue
		if rid in room_ids:
			errors.append("Duplicate room id: '%s'" % rid)
		room_ids[rid] = true

		var room_floors: Array = room.get("floors", [])
		if room_floors.size() == 0:
			errors.append("Room '%s' has no floor tiles" % rid)

		for floor_entry in room_floors:
			var asset: String = floor_entry.get("asset", "")
			if asset not in all_assets:
				errors.append("Room '%s': unknown floor asset '%s'" % [rid, asset])
			var rot: int = int(floor_entry.get("rotation", 0))
			if rot not in [0, 90, 180, 270]:
				errors.append("Room '%s': invalid floor rotation %d" % [rid, rot])

		for wall_entry in room.get("walls", []):
			var asset: String = wall_entry.get("asset", "")
			if asset not in all_assets:
				errors.append("Room '%s': unknown wall asset '%s'" % [rid, asset])

		for prop_entry in room.get("props", []):
			var asset: String = prop_entry.get("asset", "")
			if asset not in all_assets:
				errors.append("Room '%s': unknown prop asset '%s'" % [rid, asset])

	var spawn_settings: Dictionary = data.get("settings", {}).get("player_spawn", {})
	var spawn_room: String = spawn_settings.get("room", "")
	if not spawn_room.is_empty() and spawn_room not in room_ids:
		errors.append("player_spawn references unknown room '%s'" % spawn_room)

	for conn in data.get("connections", []):
		var from_room: String = conn.get("from_room", "")
		var to_room: String = conn.get("to_room", "")
		if from_room not in room_ids:
			errors.append("Connection references unknown from_room '%s'" % from_room)
		if to_room not in room_ids:
			errors.append("Connection references unknown to_room '%s'" % to_room)

	return errors


func _build_room(room_data: Dictionary, parent: Node3D, cell_size: float) -> void:
	var room_id: String = room_data.get("id", "room")
	var origin_arr: Array = room_data.get("origin", [0.0, 0.0])
	var origin := Vector3(float(origin_arr[0]), 0.0, float(origin_arr[1]))

	var room_node := Node3D.new()
	room_node.name = room_id
	room_node.position = origin
	parent.add_child(room_node)
	if Engine.is_editor_hint():
		room_node.owner = get_tree().edited_scene_root

	# --- Floors (GridMap) ---
	var grid_map := GridMap.new()
	grid_map.name = "FloorGridMap"
	grid_map.mesh_library = _mesh_library
	grid_map.cell_size = Vector3(cell_size, 0.1, cell_size)
	room_node.add_child(grid_map)
	if Engine.is_editor_hint():
		grid_map.owner = get_tree().edited_scene_root

	var floor_min := Vector2(INF, INF)
	var floor_max := Vector2(-INF, -INF)

	for floor_entry in room_data.get("floors", []):
		var asset_id: String = floor_entry.get("asset", "")
		var gx: int = int(floor_entry.get("grid_x", 0))
		var gz: int = int(floor_entry.get("grid_z", 0))
		var rot: int = int(floor_entry.get("rotation", 0))

		var mesh_lib_id := _get_floor_mesh_lib_id(asset_id)
		if mesh_lib_id < 0:
			push_warning("LevelBuilder: Floor asset '%s' not in MeshLibrary" % asset_id)
			continue

		var orientation: int = ROTATION_MAP.get(rot, 0)
		grid_map.set_cell_item(Vector3i(gx, 0, gz), mesh_lib_id, orientation)

		var wx := float(gx) * cell_size
		var wz := float(gz) * cell_size
		floor_min.x = minf(floor_min.x, wx)
		floor_min.y = minf(floor_min.y, wz)
		floor_max.x = maxf(floor_max.x, wx + cell_size)
		floor_max.y = maxf(floor_max.y, wz + cell_size)

	# --- Floor Collision ---
	if floor_min.x < INF:
		var floor_body := StaticBody3D.new()
		floor_body.name = "FloorCollision"
		floor_body.collision_layer = 4
		floor_body.collision_mask = 0
		room_node.add_child(floor_body)
		if Engine.is_editor_hint():
			floor_body.owner = get_tree().edited_scene_root

		var box := BoxShape3D.new()
		var size_x := floor_max.x - floor_min.x
		var size_z := floor_max.y - floor_min.y
		box.size = Vector3(size_x, 0.1, size_z)

		var col_shape := CollisionShape3D.new()
		col_shape.shape = box
		col_shape.position = Vector3(
			floor_min.x + size_x * 0.5,
			-0.05,
			floor_min.y + size_z * 0.5,
		)
		floor_body.add_child(col_shape)
		if Engine.is_editor_hint():
			col_shape.owner = get_tree().edited_scene_root

	# --- Walls ---
	var walls_node := Node3D.new()
	walls_node.name = "Walls"
	room_node.add_child(walls_node)
	if Engine.is_editor_hint():
		walls_node.owner = get_tree().edited_scene_root

	for i in room_data.get("walls", []).size():
		var wall_entry: Dictionary = room_data["walls"][i]
		_build_placed_asset(wall_entry, walls_node, "Wall_%d" % i, true)

	# --- Props ---
	var props_node := Node3D.new()
	props_node.name = "Props"
	room_node.add_child(props_node)
	if Engine.is_editor_hint():
		props_node.owner = get_tree().edited_scene_root

	for i in room_data.get("props", []).size():
		var prop_entry: Dictionary = room_data["props"][i]
		var blocking: bool = prop_entry.get("blocking", false)
		_build_placed_asset(prop_entry, props_node, "Prop_%d" % i, blocking)


func _build_placed_asset(entry: Dictionary, parent: Node3D, node_name: String, add_collision: bool) -> void:
	var asset_id: String = entry.get("asset", "")
	var glb_path := _get_glb_path(asset_id)
	if glb_path.is_empty():
		push_warning("LevelBuilder: Unknown asset '%s'" % asset_id)
		return

	var scene: PackedScene = load(glb_path) as PackedScene
	if not scene:
		push_warning("LevelBuilder: Failed to load '%s'" % glb_path)
		return

	var instance := scene.instantiate()
	instance.name = node_name
	instance.position = Vector3(
		float(entry.get("x", 0.0)),
		float(entry.get("y", 0.0)),
		float(entry.get("z", 0.0)),
	)
	var rot_deg: float = float(entry.get("rotation", 0.0))
	instance.rotation_degrees.y = rot_deg

	instance.set_meta("asset_id", asset_id)
	parent.add_child(instance)
	if Engine.is_editor_hint():
		_set_owner_recursive(instance, get_tree().edited_scene_root)

	# Add collision for walls / blocking props
	if add_collision:
		var col_body := StaticBody3D.new()
		col_body.name = "Collision"
		col_body.collision_layer = 4
		col_body.collision_mask = 0

		var box := BoxShape3D.new()
		# Default collision size for a 2m wall segment
		box.size = Vector3(2.0, 3.0, 0.5)

		var col_shape := CollisionShape3D.new()
		col_shape.shape = box
		col_shape.position = Vector3(0.0, 1.5, 0.0)
		col_body.add_child(col_shape)

		instance.add_child(col_body)
		if Engine.is_editor_hint():
			col_body.owner = get_tree().edited_scene_root
			col_shape.owner = get_tree().edited_scene_root


func _build_connection(conn_data: Dictionary, parent: Node3D, index: int, level_data: Dictionary, cell_size: float) -> void:
	var conn_node := Node3D.new()
	conn_node.name = "Connection_%d" % index
	parent.add_child(conn_node)
	if Engine.is_editor_hint():
		conn_node.owner = get_tree().edited_scene_root

	# Compute hallway origin — midpoint between the two connected rooms' gap positions
	var from_room_id: String = conn_data.get("from_room", "")
	var to_room_id: String = conn_data.get("to_room", "")
	var from_origin := _get_room_origin(level_data, from_room_id)
	var to_origin := _get_room_origin(level_data, to_room_id)

	var from_gap: Dictionary = conn_data.get("from_wall_gap", {})
	var to_gap: Dictionary = conn_data.get("to_wall_gap", {})

	# Hallway floor tiles are positioned relative to the from_room's gap position in world space
	var gap_world_x: float = from_origin.x + float(from_gap.get("x", 0.0))
	var gap_world_z: float = from_origin.y + float(from_gap.get("z", 0.0))

	var hallway_floors: Array = conn_data.get("hallway_floors", [])
	if hallway_floors.size() > 0:
		var grid_map := GridMap.new()
		grid_map.name = "FloorGridMap"
		grid_map.mesh_library = _mesh_library
		grid_map.cell_size = Vector3(cell_size, 0.1, cell_size)
		grid_map.position = Vector3(gap_world_x, 0.0, gap_world_z)
		conn_node.add_child(grid_map)
		if Engine.is_editor_hint():
			grid_map.owner = get_tree().edited_scene_root

		var h_floor_min := Vector2(INF, INF)
		var h_floor_max := Vector2(-INF, -INF)

		for floor_entry in hallway_floors:
			var asset_id: String = floor_entry.get("asset", "")
			var gx: int = int(floor_entry.get("grid_x", 0))
			var gz: int = int(floor_entry.get("grid_z", 0))
			var rot: int = int(floor_entry.get("rotation", 0))

			var mesh_lib_id := _get_floor_mesh_lib_id(asset_id)
			if mesh_lib_id < 0:
				continue

			var orientation: int = ROTATION_MAP.get(rot, 0)
			grid_map.set_cell_item(Vector3i(gx, 0, gz), mesh_lib_id, orientation)

			var wx := float(gx) * cell_size
			var wz := float(gz) * cell_size
			h_floor_min.x = minf(h_floor_min.x, wx)
			h_floor_min.y = minf(h_floor_min.y, wz)
			h_floor_max.x = maxf(h_floor_max.x, wx + cell_size)
			h_floor_max.y = maxf(h_floor_max.y, wz + cell_size)

		# Hallway floor collision
		if h_floor_min.x < INF:
			var floor_body := StaticBody3D.new()
			floor_body.name = "FloorCollision"
			floor_body.collision_layer = 4
			floor_body.collision_mask = 0
			floor_body.position = Vector3(gap_world_x, 0.0, gap_world_z)
			conn_node.add_child(floor_body)
			if Engine.is_editor_hint():
				floor_body.owner = get_tree().edited_scene_root

			var box := BoxShape3D.new()
			var size_x := h_floor_max.x - h_floor_min.x
			var size_z := h_floor_max.y - h_floor_min.y
			box.size = Vector3(size_x, 0.1, size_z)

			var col_shape := CollisionShape3D.new()
			col_shape.shape = box
			col_shape.position = Vector3(
				h_floor_min.x + size_x * 0.5,
				-0.05,
				h_floor_min.y + size_z * 0.5,
			)
			floor_body.add_child(col_shape)
			if Engine.is_editor_hint():
				col_shape.owner = get_tree().edited_scene_root


func _compute_world_bounds(data: Dictionary, cell_size: float) -> void:
	var min_pos := Vector3(INF, 0.0, INF)
	var max_pos := Vector3(-INF, 3.0, -INF)

	for room_data in data.get("rooms", []):
		var origin_arr: Array = room_data.get("origin", [0.0, 0.0])
		var ox: float = float(origin_arr[0])
		var oz: float = float(origin_arr[1])

		for floor_entry in room_data.get("floors", []):
			var gx: int = int(floor_entry.get("grid_x", 0))
			var gz: int = int(floor_entry.get("grid_z", 0))
			var wx := ox + float(gx) * cell_size
			var wz := oz + float(gz) * cell_size
			min_pos.x = minf(min_pos.x, wx)
			min_pos.z = minf(min_pos.z, wz)
			max_pos.x = maxf(max_pos.x, wx + cell_size)
			max_pos.z = maxf(max_pos.z, wz + cell_size)

	if min_pos.x < INF:
		_world_bounds = AABB(min_pos, max_pos - min_pos)
	else:
		_world_bounds = AABB(Vector3.ZERO, Vector3(50.0, 3.0, 50.0))


func _get_room_origin(data: Dictionary, room_id: String) -> Vector2:
	for room in data.get("rooms", []):
		if room.get("id", "") == room_id:
			var arr: Array = room.get("origin", [0.0, 0.0])
			return Vector2(float(arr[0]), float(arr[1]))
	return Vector2.ZERO


func _get_floor_mesh_lib_id(asset_id: String) -> int:
	var floors: Dictionary = _catalog.get("floors", {})
	if asset_id in floors:
		var entry: Dictionary = floors[asset_id]
		if "mesh_lib_id" in entry:
			return int(entry["mesh_lib_id"])
	return -1


func _get_glb_path(asset_id: String) -> String:
	for category in ["floors", "walls", "props"]:
		var cat: Dictionary = _catalog.get(category, {})
		if asset_id in cat:
			return cat[asset_id].get("glb", "")
	return ""


func _set_owner_recursive(node: Node, owner_node: Node) -> void:
	node.owner = owner_node
	for child in node.get_children():
		_set_owner_recursive(child, owner_node)
