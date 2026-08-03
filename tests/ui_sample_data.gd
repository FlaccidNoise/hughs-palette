extends RefCounted

## Sample payloads for the UI screens, shared by the headless harness and the
## visual preview. Nothing here ships — it stands in for the level-up system,
## the save system and the economy until those own the real data.

## Three level-up cards in the exact Dictionary shape `LevelSystem` deals out
## (`scripts/systems/level_system.gd`, "A card is a plain Dictionary").
static func cards() -> Array:
	return [
		{"id": "max_hp_15", "name_key": "CARD_MAX_HP_UP",
			"body_key": "CARD_MAX_HP_UP_BODY", "body_args": [15],
			"kind_key": "CARD_KIND_STAT", "color": "",
			"stat": "max_hp", "mode": "add", "value": 15.0},
		{"id": "power_up_15", "name_key": "CARD_POWER_UP",
			"body_key": "CARD_POWER_UP_BODY", "body_args": [15],
			"kind_key": "CARD_KIND_STAT", "color": "",
			"stat": "base_damage", "mode": "percent", "value": 0.15},
		{"id": "red_potency", "name_key": "CARD_COLOR_POTENCY",
			"body_key": "CARD_COLOR_POTENCY_BODY", "body_args": [15],
			"kind_key": "CARD_KIND_RED", "color": "red",
			"stat": "red_potency", "mode": "percent", "value": 0.15},
	]


static func run_summary(variant: RunSummaryData.Variant) -> RunSummaryData:
	var data := RunSummaryData.new()
	data.variant = variant
	data.wave_reached = 7
	data.wave_total = 9

	var restorations := UISummaryRow.make("SUMMARY_ROW_RESTORATIONS", 214)
	restorations.emphasis = true
	data.stat_rows = [
		restorations,
		UISummaryRow.make("SUMMARY_ROW_THANKS", 288),
		UISummaryRow.make("SUMMARY_ROW_WAVES", 6),
		UISummaryRow.make_text("SUMMARY_ROW_TIME", "8:32"),
	]

	data.color_rows = [
		UISummaryRow.make("SUMMARY_COLOR_ROW_RESTORATIONS", 53),
		UISummaryRow.make("SUMMARY_COLOR_ROW_WAVES", 30),
	]
	data.color_total = 83
	data.new_balance = 1046

	match variant:
		RunSummaryData.Variant.DEATH:
			data.killer_name = "Megablob"
			data.killer_ability = "Seismic Slam"
			data.killing_damage = 30
			data.highlight_key = "SUMMARY_HIGHLIGHT_PERSONAL_BEST"
			data.highlight_args = [214]
			data.highlight_sub_key = "SUMMARY_HIGHLIGHT_PREVIOUS"
			data.highlight_sub_args = [186]
			data.teaser_key = "SUMMARY_TEASER"
			data.teaser_args = ["Frost Spray II", 1200, 154]
		RunSummaryData.Variant.VICTORY:
			data.boss_name = "Megablob"
			data.color_rows.append(UISummaryRow.make("SUMMARY_COLOR_ROW_BOSS", 25))
			data.color_rows.append(UISummaryRow.make("SUMMARY_COLOR_ROW_FIRST_CLEAR", 150))
			data.color_total = 258
			data.new_balance = 1221
			data.highlight_key = "SUMMARY_HIGHLIGHT_FIRST_CLEAR"
			data.highlight_args = ["Megablob"]
			data.ladder_key = "SUMMARY_LADDER"
			data.ladder_args = ["The Sketch"]
			data.secondary_button_key = "SUMMARY_CHOOSE_NEXT_BOSS"
		RunSummaryData.Variant.ABANDON:
			data.highlight_key = "SUMMARY_HIGHLIGHT_BIGGEST_HIT"
			data.highlight_args = [340]
	return data


## Ownership states under the sequential rule: a tier is buyable only when the
## tier below it in the same colour is owned (docs/color-economy.md).
static func spell_entries(balance: int, owned: Array[StringName]) -> Array[UISpellEntry]:
	var out: Array[UISpellEntry] = []
	for color_index in MetaCatalog.COLOR_COUNT:
		var previous_owned := true
		for spell in MetaCatalog.spells_in_color(color_index):
			var entry := UISpellEntry.new()
			entry.id = spell["id"]
			entry.name_key = spell["name_key"]
			entry.color_index = color_index
			entry.tier = spell["tier"]
			entry.cost = MetaCatalog.tier_cost(entry.tier)
			var is_owned: bool = owned.has(entry.id)
			if is_owned:
				entry.state = UISpellEntry.State.OWNED
			elif not previous_owned:
				entry.state = UISpellEntry.State.LOCKED
			elif entry.cost <= balance:
				entry.state = UISpellEntry.State.AFFORDABLE
			else:
				entry.state = UISpellEntry.State.UNAFFORDABLE
			previous_owned = is_owned
			out.append(entry)
	return out


static func starter_owned() -> Array[StringName]:
	return MetaCatalog.STARTER_SPELLS.duplicate()


static func stat_ranks() -> Dictionary:
	return {&"vitality": 3, &"brush_power": 1, &"fleet_foot": 0, &"second_coat": 0,
		&"magnetism": 0, &"fresh_start": 0, &"clean_slate": 0, &"quick_dash": 0}
