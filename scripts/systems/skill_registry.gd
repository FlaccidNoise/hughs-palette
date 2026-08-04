class_name SkillRegistry
extends RefCounted

## Maps canonical spell IDs (docs/save-and-settings.md §1.2 format, matching
## MetaCatalog.SPELLS) to the implemented skill scripts. A spell absent here is
## designed but not yet built — the loadout picker should show it as such.

const SKILLS: Dictionary = {
	&"red_t1_splat_shot": preload("res://scripts/skills/splat_shot_skill.gd"),
	&"red_t2_ricochet_bolt": preload("res://scripts/skills/ricochet_bolt_skill.gd"),
	&"red_t3_crimson_meteor": preload("res://scripts/skills/crimson_meteor_skill.gd"),
	&"red_t4_splatter_mine": preload("res://scripts/skills/splatter_mine_skill.gd"),
	&"red_t5_eruption": preload("res://scripts/skills/eruption_skill.gd"),
	&"red_t6_inferno_wave": preload("res://scripts/skills/inferno_wave_skill.gd"),
	&"blue_t1_frost_spray": preload("res://scripts/skills/frost_spray_skill.gd"),
	&"blue_t2_ice_wall": preload("res://scripts/skills/ice_wall_skill.gd"),
	&"green_t1_mending_drop": preload("res://scripts/skills/mending_drop_skill.gd"),
	&"green_t2_vine_tether": preload("res://scripts/skills/vine_tether_skill.gd"),
	&"yellow_t1_static_jolt": preload("res://scripts/skills/static_jolt_skill.gd"),
	&"yellow_t3_flash_step": preload("res://scripts/skills/flash_step_skill.gd"),
	&"purple_t1_toxic_lob": preload("res://scripts/skills/toxic_lob_skill.gd"),
	&"purple_t2_plague_creep": preload("res://scripts/skills/plague_creep_skill.gd"),
	&"orange_t1_quick_coat": preload("res://scripts/skills/quick_coat_skill.gd"),
	&"orange_t4_ember_volley": preload("res://scripts/skills/ember_volley_skill.gd"),
}


static func is_implemented(spell_id: StringName) -> bool:
	return SKILLS.has(spell_id)


## Builds Skill instances for a loadout of spell IDs. Unknown IDs produce an
## empty slot and a loud error — a save pointing at a removed spell must not
## crash the run start.
static func build_loadout(spell_ids: Array) -> Array[Skill]:
	var result: Array[Skill] = []
	for id in spell_ids:
		var script: GDScript = SKILLS.get(StringName(id))
		if script:
			result.append(script.new())
		else:
			push_error("SkillRegistry: no implementation for spell '%s' — check MetaCatalog/SaveManager IDs" % id)
			result.append(null)
	return result


## The colors present in a loadout, for LevelSystem card filtering.
static func loadout_colors(spell_ids: Array) -> PackedStringArray:
	var colors := PackedStringArray()
	for id in spell_ids:
		var color := String(id).get_slice("_", 0)
		if not colors.has(color):
			colors.append(color)
	return colors
