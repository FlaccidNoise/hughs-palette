class_name RunSummaryData
extends Resource

## Everything the run summary screen shows (docs/save-and-settings.md §5).
##
## The screen computes nothing. Color is already awarded and banked before the
## orchestrator builds this object (§5.5 write order), so the screen only has
## to reveal numbers that are already true.

enum Variant { DEATH, VICTORY, ABANDON }

@export var variant: Variant = Variant.DEATH

## Boss name for the victory headline `<Boss> restored.`
@export var boss_name: String = ""

@export var wave_reached: int = 0
@export var wave_total: int = 0

## Townspeople restored, Thanks collected, waves cleared, run time
## (docs/save-and-settings.md §5.2 item 2).
@export var stat_rows: Array[UISummaryRow] = []

## Death variant only. Empty `killer_name` hides the row, which is how the
## abandon variant drops it (§5.4).
@export var killer_name: String = ""
@export var killer_ability: String = ""
@export var killing_damage: int = 0

## Itemized Color sources in reveal order. Every value in these rows belongs to
## docs/color-economy.md; this screen owns only the order (§5.2 item 4).
@export var color_rows: Array[UISummaryRow] = []
@export var color_total: int = 0
@export var new_balance: int = 0

## Exactly one earned callout, chosen by the orchestrator's priority order
## (§5.2 item 5). Empty `highlight_key` hides the block.
@export var highlight_key: String = ""
@export var highlight_args: Array = []
## Sub-line under the highlight, e.g. `PB — previous 42`.
@export var highlight_sub_key: String = ""
@export var highlight_sub_args: Array = []

## The cheapest thing the player cannot yet afford (§5.2 item 6). At most one,
## omitted when everything is unlocked.
@export var teaser_key: String = ""
@export var teaser_args: Array = []

## Victory only: `The Sketch is now available.` Replaces the unlock teaser
## when the boss ladder advanced (§5.3).
@export var ladder_key: String = ""
@export var ladder_args: Array = []

## Overrides the secondary button label. `Choose Next Boss` on a victory that
## advanced the ladder, otherwise `Change Loadout` (§5.3).
@export var secondary_button_key: String = ""

## Non-blocking banner when the profile write failed. The buttons still work —
## a failed save must never trap a player on a screen they cannot leave (§5.5).
@export var save_error_key: String = ""
@export var save_error_args: Array = []


func headline_key() -> String:
	match variant:
		Variant.VICTORY:
			return "SUMMARY_HEADLINE_VICTORY"
		Variant.ABANDON:
			return "SUMMARY_HEADLINE_ABANDON"
		_:
			return "SUMMARY_HEADLINE_DEATH"


func has_cause_of_death() -> bool:
	return variant == Variant.DEATH and not killer_name.is_empty()
