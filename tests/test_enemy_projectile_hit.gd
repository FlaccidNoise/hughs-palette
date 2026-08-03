extends Node3D

## Regression test: an enemy projectile must hit and damage the player.

const PLAYER := preload("res://scenes/player/player.tscn")
const EPROJ := preload("res://scenes/enemies/enemy_projectile.tscn")

var _frames := 0
var _player: CharacterBody3D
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

	_player = PLAYER.instantiate()
	add_child(_player)
	_player.global_position = Vector3(3, 0, 0)
	_start_hp = _player.hp

	var proj := EPROJ.instantiate()
	add_child(proj)
	proj.global_position = Vector3(0, 0.5, 0)
	proj.setup(Vector3.RIGHT)


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames < 40:
		return
	if _player.hp < _start_hp:
		print("PASS enemy shot hit — hp %s -> %s" % [_start_hp, _player.hp])
	else:
		print("FAIL enemy shot missed — hp unchanged at %s" % _player.hp)
	get_tree().quit()
