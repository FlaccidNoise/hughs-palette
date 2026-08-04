class_name SplatterMine
extends Area3D

## Splatter Mine deployable — implements Red T4 from spell-system-design.md.
##
## A glowing red paint puddle. Detonates when a corrupted enemy walks over
## it (body_entered, enemy layer 2) or when any player spell touches it:
## spell projectiles are Area3Ds on layer 8 and trip area_entered in flight,
## and AoE spells call trigger_in_radius() at their impact point. Detonation
## damages enemies, paints red, and chains nearby mines.
##
## Usage (SplatterMineSkill owns placement and the 3-mine cap):
##   var mine := scene.instantiate()
##   parent.add_child(mine)
##   mine.setup(skill.damage_scale(player))

const GROUP := &"spell_mines"

## Tier ladder T4 (docs/combat-math.md).
@export var blast_damage: float = 40.0
@export var blast_radius: float = 3.0
@export var paint_radius: float = 3.0
@export var paint_color := Color(1.0, 0.278, 0.341)

var _damage_multiplier := 1.0
var _detonated := false


## Detonate every live mine within an XZ radius of pos. AoE spells call this
## at their impact point; detonations call it again to chain.
static func trigger_in_radius(tree: SceneTree, pos: Vector3, radius: float) -> void:
	for mine in tree.get_nodes_in_group(GROUP):
		var dx: float = mine.global_position.x - pos.x
		var dz: float = mine.global_position.z - pos.z
		if dx * dx + dz * dz <= radius * radius:
			mine.detonate()


## Called by SplatterMineSkill to pass the player's damage stat.
func setup(damage_multiplier: float) -> void:
	_damage_multiplier = damage_multiplier


func _ready() -> void:
	add_to_group(GROUP)
	body_entered.connect(_on_body_entered)
	area_entered.connect(_on_area_entered)


func _on_body_entered(body: Node3D) -> void:
	if body.is_in_group("enemies"):
		detonate()


## Only player spell projectiles (layer 8) pass the collision mask —
## "shoot your own mines for on-demand detonation".
func _on_area_entered(_area: Area3D) -> void:
	detonate()


func detonate() -> void:
	if _detonated:
		return
	_detonated = true
	for enemy: Node in get_tree().get_nodes_in_group("enemies"):
		if not enemy is Node3D:
			continue
		if (enemy as Node3D).global_position.distance_to(global_position) <= blast_radius:
			if enemy.has_method("take_damage"):
				enemy.take_damage(blast_damage * _damage_multiplier)
	ImpactVFX.burst(get_parent(), global_position, paint_color, 16, 1.3)
	ImpactFeel.hit_shake(blast_damage)
	if PaintManager:
		PaintManager.splatter(global_position, paint_color, paint_radius)
	if AudioManager:
		AudioManager.play_sfx("paint_splat", global_position)
	# Chain: other mines inside the blast go off too.
	trigger_in_radius(get_tree(), global_position, blast_radius)
	queue_free()


## Quiet removal when a fourth mine replaces the oldest — no blast, no paint.
func fizzle() -> void:
	if _detonated:
		return
	_detonated = true
	ImpactVFX.burst(get_parent(), global_position, paint_color, 4, 0.6)
	queue_free()
