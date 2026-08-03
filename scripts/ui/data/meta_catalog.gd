class_name MetaCatalog
extends RefCounted

## The shape of the meta-progression economy, in one place.
##
## Every number here is transcribed from docs/color-economy.md and every spell
## name from docs/spell-system-design.md. UI reads this table so that a price
## is never a literal buried in a layout.
##
## This lives under `scripts/ui/data/` because the meta systems that will
## eventually own it do not exist yet. When the save and economy modules land,
## move the tables there and leave this class as a thin reader — the screens
## only ever touch `MetaCatalog`, so nothing else has to change.

# ---------------------------------------------------------------------------
# Colours (docs/spell-system-design.md, Color Palette)
# ---------------------------------------------------------------------------

const COLORS: Array[Dictionary] = [
	{"id": &"red", "name_key": "COLOR_RED", "hex": "#FF4757"},
	{"id": &"orange", "name_key": "COLOR_ORANGE", "hex": "#FF9F43"},
	{"id": &"green", "name_key": "COLOR_GREEN", "hex": "#2ED573"},
	{"id": &"yellow", "name_key": "COLOR_YELLOW", "hex": "#FECA57"},
	{"id": &"blue", "name_key": "COLOR_BLUE", "hex": "#45AAF2"},
	{"id": &"purple", "name_key": "COLOR_PURPLE", "hex": "#A55EEA"},
]

const COLOR_COUNT := 6
const TIER_COUNT := 6

# ---------------------------------------------------------------------------
# Spell unlock costs (docs/color-economy.md, "Spell unlock costs")
# ---------------------------------------------------------------------------

## Indexed by tier - 1. One full colour line is 1,700 Color.
const TIER_COSTS: Array[int] = [40, 80, 150, 280, 450, 700]

# ---------------------------------------------------------------------------
# The 36 spells (docs/spell-system-design.md, Spell Progressions)
# ---------------------------------------------------------------------------

## Ordered colour-major, tier-ascending. Ids match the `profile.json` format in
## docs/save-and-settings.md §1.2, e.g. `red_t1_splat_shot`.
const SPELLS: Array[Dictionary] = [
	{"id": &"red_t1_splat_shot", "color": 0, "tier": 1, "name_key": "SPELL_SPLAT_SHOT"},
	{"id": &"red_t2_ricochet_bolt", "color": 0, "tier": 2, "name_key": "SPELL_RICOCHET_BOLT"},
	{"id": &"red_t3_crimson_meteor", "color": 0, "tier": 3, "name_key": "SPELL_CRIMSON_METEOR"},
	{"id": &"red_t4_splatter_mine", "color": 0, "tier": 4, "name_key": "SPELL_SPLATTER_MINE"},
	{"id": &"red_t5_eruption", "color": 0, "tier": 5, "name_key": "SPELL_ERUPTION"},
	{"id": &"red_t6_inferno_wave", "color": 0, "tier": 6, "name_key": "SPELL_INFERNO_WAVE"},

	{"id": &"orange_t1_quick_coat", "color": 1, "tier": 1, "name_key": "SPELL_QUICK_COAT"},
	{"id": &"orange_t2_blaze_mark", "color": 1, "tier": 2, "name_key": "SPELL_BLAZE_MARK"},
	{"id": &"orange_t3_war_banner", "color": 1, "tier": 3, "name_key": "SPELL_WAR_BANNER"},
	{"id": &"orange_t4_ember_volley", "color": 1, "tier": 4, "name_key": "SPELL_EMBER_VOLLEY"},
	{"id": &"orange_t5_amplify", "color": 1, "tier": 5, "name_key": "SPELL_AMPLIFY"},
	{"id": &"orange_t6_berserkers_canvas", "color": 1, "tier": 6, "name_key": "SPELL_BERSERKERS_CANVAS"},

	{"id": &"green_t1_mending_drop", "color": 2, "tier": 1, "name_key": "SPELL_MENDING_DROP"},
	{"id": &"green_t2_vine_tether", "color": 2, "tier": 2, "name_key": "SPELL_VINE_TETHER"},
	{"id": &"green_t3_verdant_shield", "color": 2, "tier": 3, "name_key": "SPELL_VERDANT_SHIELD"},
	{"id": &"green_t4_overgrowth", "color": 2, "tier": 4, "name_key": "SPELL_OVERGROWTH"},
	{"id": &"green_t5_thorn_mantle", "color": 2, "tier": 5, "name_key": "SPELL_THORN_MANTLE"},
	{"id": &"green_t6_life_canvas", "color": 2, "tier": 6, "name_key": "SPELL_LIFE_CANVAS"},

	{"id": &"yellow_t1_static_jolt", "color": 3, "tier": 1, "name_key": "SPELL_STATIC_JOLT"},
	{"id": &"yellow_t2_slick_trail", "color": 3, "tier": 2, "name_key": "SPELL_SLICK_TRAIL"},
	{"id": &"yellow_t3_flash_step", "color": 3, "tier": 3, "name_key": "SPELL_FLASH_STEP"},
	{"id": &"yellow_t4_gale_push", "color": 3, "tier": 4, "name_key": "SPELL_GALE_PUSH"},
	{"id": &"yellow_t5_overcharge", "color": 3, "tier": 5, "name_key": "SPELL_OVERCHARGE"},
	{"id": &"yellow_t6_velocity_storm", "color": 3, "tier": 6, "name_key": "SPELL_VELOCITY_STORM"},

	{"id": &"blue_t1_frost_spray", "color": 4, "tier": 1, "name_key": "SPELL_FROST_SPRAY"},
	{"id": &"blue_t2_ice_wall", "color": 4, "tier": 2, "name_key": "SPELL_ICE_WALL"},
	{"id": &"blue_t3_glacial_chain", "color": 4, "tier": 3, "name_key": "SPELL_GLACIAL_CHAIN"},
	{"id": &"blue_t4_shatter_snap", "color": 4, "tier": 4, "name_key": "SPELL_SHATTER_SNAP"},
	{"id": &"blue_t5_permafrost", "color": 4, "tier": 5, "name_key": "SPELL_PERMAFROST"},
	{"id": &"blue_t6_absolute_zero", "color": 4, "tier": 6, "name_key": "SPELL_ABSOLUTE_ZERO"},

	{"id": &"purple_t1_toxic_lob", "color": 5, "tier": 1, "name_key": "SPELL_TOXIC_LOB"},
	{"id": &"purple_t2_plague_creep", "color": 5, "tier": 2, "name_key": "SPELL_PLAGUE_CREEP"},
	{"id": &"purple_t3_contagion", "color": 5, "tier": 3, "name_key": "SPELL_CONTAGION"},
	{"id": &"purple_t4_miasma_cloud", "color": 5, "tier": 4, "name_key": "SPELL_MIASMA_CLOUD"},
	{"id": &"purple_t5_blight_bloom", "color": 5, "tier": 5, "name_key": "SPELL_BLIGHT_BLOOM"},
	{"id": &"purple_t6_blight_cascade", "color": 5, "tier": 6, "name_key": "SPELL_BLIGHT_CASCADE"},
]

## Owned from the first launch, free (docs/spell-system-design.md, Unlock Rules).
const STARTER_SPELLS: Array[StringName] = [
	&"red_t1_splat_shot",
	&"blue_t1_frost_spray",
	&"green_t1_mending_drop",
	&"yellow_t1_static_jolt",
]

const LOADOUT_SLOTS := 4

# ---------------------------------------------------------------------------
# Permanent stat ranks (docs/color-economy.md, "Permanent stat ranks")
# ---------------------------------------------------------------------------

## `costs.size()` is the rank count for that track. Total sink ≈ 4,300 Color.
const STAT_TRACKS: Array[Dictionary] = [
	{"id": &"vitality", "name_key": "STAT_VITALITY", "effect_key": "STAT_VITALITY_EFFECT",
		"costs": [50, 75, 100, 150, 200, 250]},
	{"id": &"brush_power", "name_key": "STAT_BRUSH_POWER", "effect_key": "STAT_BRUSH_POWER_EFFECT",
		"costs": [60, 90, 140, 200, 300]},
	{"id": &"fleet_foot", "name_key": "STAT_FLEET_FOOT", "effect_key": "STAT_FLEET_FOOT_EFFECT",
		"costs": [60, 90, 140, 200, 300]},
	{"id": &"second_coat", "name_key": "STAT_SECOND_COAT", "effect_key": "STAT_SECOND_COAT_EFFECT",
		"costs": [100, 150, 250]},
	{"id": &"magnetism", "name_key": "STAT_MAGNETISM", "effect_key": "STAT_MAGNETISM_EFFECT",
		"costs": [80, 120, 180]},
	{"id": &"fresh_start", "name_key": "STAT_FRESH_START", "effect_key": "STAT_FRESH_START_EFFECT",
		"costs": [150, 300]},
	{"id": &"clean_slate", "name_key": "STAT_CLEAN_SLATE", "effect_key": "STAT_CLEAN_SLATE_EFFECT",
		"costs": [120, 240]},
	{"id": &"quick_dash", "name_key": "STAT_QUICK_DASH", "effect_key": "STAT_QUICK_DASH_EFFECT",
		"costs": [120, 240]},
]

# ---------------------------------------------------------------------------
# Lookups
# ---------------------------------------------------------------------------

static func color_of(color_index: int) -> Color:
	return Color.html(COLORS[color_index]["hex"])


static func color_name_key(color_index: int) -> String:
	return COLORS[color_index]["name_key"]


## Index of a colour by its id (`&"red"`), or 0 when the id is unknown.
static func color_index_of(color_id: StringName) -> int:
	for i in COLORS.size():
		if COLORS[i]["id"] == color_id:
			return i
	return 0


static func tier_cost(tier: int) -> int:
	return TIER_COSTS[tier - 1]


## Spells of one colour, tier 1 first. The spend screen renders one column per
## colour and the loadout picker one row per colour.
static func spells_in_color(color_index: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for spell in SPELLS:
		if spell["color"] == color_index:
			out.append(spell)
	return out


static func spell_by_id(spell_id: StringName) -> Dictionary:
	for spell in SPELLS:
		if spell["id"] == spell_id:
			return spell
	return {}


static func stat_track(track_id: StringName) -> Dictionary:
	for track in STAT_TRACKS:
		if track["id"] == track_id:
			return track
	return {}


## Cost of moving a track from `owned_ranks` to the next rank, or -1 when the
## track is already maxed.
static func stat_rank_cost(track_id: StringName, owned_ranks: int) -> int:
	var track := stat_track(track_id)
	if track.is_empty():
		return -1
	var costs: Array = track["costs"]
	if owned_ranks >= costs.size():
		return -1
	return costs[owned_ranks]


## Purchase id for a stat rank, so `purchase_requested` carries one flat
## identifier for both spells and ranks. Underscores rather than colons because
## Godot strips `.`, `:`, `@`, `/`, `"` and `%` out of node names, and the
## spend screen names its buttons after these ids.
static func stat_purchase_id(track_id: StringName, rank: int) -> StringName:
	return StringName("stat_%s_%d" % [track_id, rank])
