extends Node3D

## Regression test: a paint projectile must mechanically hit and damage a blob.

const BLOB := preload("res://scenes/enemies/blob_enemy.tscn")
const PROJECTILE := preload("res://scenes/spells/red_projectile.tscn")

var _frames := 0
var _blob: CharacterBody3D
var _start_hp := 0.0


func _ready() -> void:
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = 4
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(50, 0.1, 50)
	shape.shape = box
	shape.position.y = -0.05
	floor_body.add_child(shape)
	add_child(floor_body)

	var player_stub := CharacterBody3D.new()
	var stub_script := GDScript.new()
	stub_script.source_code = (
		"extends CharacterBody3D\n"
		+ "var is_dead := false\n"
		+ "func add_modifier(_stat, _source, _op, _value) -> void: pass\n"
		+ "func remove_modifiers(_source) -> void: pass\n"
	)
	stub_script.reload()
	player_stub.set_script(stub_script)
	player_stub.add_to_group("player")
	player_stub.position = Vector3(-20, 0, 0)
	add_child(player_stub)

	_blob = BLOB.instantiate()
	add_child(_blob)
	_blob.global_position = Vector3(3, 0, 0)
	_start_hp = _blob.hp

	var proj := PROJECTILE.instantiate()
	add_child(proj)
	proj.global_position = Vector3(0, 0.5, 0)
	proj.setup(Vector3.RIGHT)


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames < 40:
		return
	var alive := is_instance_valid(_blob)
	var hp_now: float = _blob.hp if alive else -1.0
	if not alive or hp_now < _start_hp:
		print("PASS hit registered — hp %s -> %s" % [_start_hp, hp_now])
	else:
		print("FAIL no hit — hp unchanged at %s, blob pos %s" % [hp_now, _blob.global_position])
	get_tree().quit()
