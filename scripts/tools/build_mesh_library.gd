@tool
extends EditorScript

## EditorScript that scans KayKit dungeon assets, builds a MeshLibrary for
## floor tiles, and writes an asset_catalog.json mapping string IDs to GLB paths.
##
## Run via: Editor → File → Run (Ctrl+Shift+X) with this script open.

const ASSET_DIR := "res://addons/kaykit_dungeon_remastered/Assets/gltf/"
const MESHLIB_PATH := "res://resources/dungeon_floor_meshlib.tres"
const CATALOG_PATH := "res://data/asset_catalog.json"
const GRID_CELL_SIZE := 2.0


func _run() -> void:
	print("=== Building MeshLibrary + Asset Catalog ===")

	var dir := DirAccess.open(ASSET_DIR)
	if not dir:
		printerr("Cannot open asset directory: ", ASSET_DIR)
		return

	# Collect all GLB files
	var glb_files: Array[String] = []
	dir.list_dir_begin()
	var file_name := dir.get_next()
	while file_name != "":
		if not dir.current_is_dir() and (file_name.ends_with(".gltf.glb") or (file_name.ends_with(".glb") and not file_name.ends_with(".gltf.glb"))):
			glb_files.append(file_name)
		file_name = dir.get_next()
	dir.list_dir_end()
	glb_files.sort()

	print("Found %d GLB files" % glb_files.size())

	# Categorize assets
	var floors: Dictionary = {}
	var walls: Dictionary = {}
	var props: Dictionary = {}

	for glb in glb_files:
		var asset_id := _glb_to_id(glb)
		var glb_path := ASSET_DIR + glb
		var entry := {"glb": glb_path}

		if asset_id.begins_with("floor"):
			floors[asset_id] = entry
		elif asset_id.begins_with("wall"):
			walls[asset_id] = entry
		else:
			props[asset_id] = entry

	print("Floors: %d, Walls: %d, Props: %d" % [floors.size(), walls.size(), props.size()])

	# Build MeshLibrary from floor assets
	var mesh_lib := MeshLibrary.new()
	var mesh_id := 0

	var floor_ids_sorted: Array = floors.keys()
	floor_ids_sorted.sort()

	for asset_id in floor_ids_sorted:
		var glb_path: String = floors[asset_id]["glb"]
		var scene: PackedScene = load(glb_path) as PackedScene
		if not scene:
			printerr("Failed to load: ", glb_path)
			continue

		var instance := scene.instantiate()
		var mesh: Mesh = _find_mesh_in_node(instance)
		if mesh:
			mesh_lib.create_item(mesh_id)
			mesh_lib.set_item_mesh(mesh_id, mesh)
			mesh_lib.set_item_name(mesh_id, asset_id)
			floors[asset_id]["mesh_lib_id"] = mesh_id
			mesh_id += 1
		else:
			printerr("No mesh found in: ", glb_path)

		instance.queue_free()

	print("MeshLibrary items: %d" % mesh_id)

	# Save MeshLibrary
	var err := ResourceSaver.save(mesh_lib, MESHLIB_PATH)
	if err != OK:
		printerr("Failed to save MeshLibrary: ", error_string(err))
	else:
		print("Saved: ", MESHLIB_PATH)

	# Build and save asset catalog JSON
	var catalog := {
		"version": 1,
		"grid_cell_size": GRID_CELL_SIZE,
		"floors": floors,
		"walls": walls,
		"props": props,
	}

	var json_string := JSON.stringify(catalog, "\t")
	var f := FileAccess.open(CATALOG_PATH, FileAccess.WRITE)
	if not f:
		printerr("Failed to write catalog: ", CATALOG_PATH)
		return
	f.store_string(json_string)
	f.close()
	print("Saved: ", CATALOG_PATH)
	print("=== Done ===")


func _glb_to_id(glb_filename: String) -> String:
	# "floor_tile_small.gltf.glb" → "floor_tile_small"
	# "chest_gold.glb" → "chest_gold"
	var id := glb_filename
	if id.ends_with(".gltf.glb"):
		id = id.substr(0, id.length() - 9)
	elif id.ends_with(".glb"):
		id = id.substr(0, id.length() - 4)
	return id


func _find_mesh_in_node(node: Node) -> Mesh:
	if node is MeshInstance3D:
		return (node as MeshInstance3D).mesh
	for child in node.get_children():
		var mesh := _find_mesh_in_node(child)
		if mesh:
			return mesh
	return null
