class_name Skill
extends Resource

## Base class for all skills. Subclass and override activate().
## Implements: docs/audio-design.md — per-skill cast sound via cast_sound property.

@export var skill_name: String = "Unnamed"
@export var cooldown: float = 1.0
@export var icon_color: Color = Color.WHITE

## Sound key passed to AudioManager.play_sfx() when this skill fires.
## Set in each subclass _init(). Empty string = silent (no audio).
@export var cast_sound: String = ""


## Called by SkillManager when the skill fires.
## owner_node: the Player node. target_pos: world position (mouse projected to ground).
func activate(_owner_node: CharacterBody3D, _target_pos: Vector3) -> void:
	pass


## Play the cast sound at the owner's world position.
## Call this at the start of activate() in each subclass.
func _play_cast_sound(position: Vector3) -> void:
	if cast_sound != "" and AudioManager:
		AudioManager.play_sfx(cast_sound, position)
