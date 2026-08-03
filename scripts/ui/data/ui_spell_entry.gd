class_name UISpellEntry
extends Resource

## One spell as the loadout picker and the spend screen see it.
##
## The `state` is decided by whoever owns the save file and passed in. Neither
## screen reads the profile, so neither screen can disagree with it.

enum State {
	## Unlocked and equippable.
	OWNED,
	## Not owned, the tier below is owned, and the player can pay for it.
	AFFORDABLE,
	## Not owned, the tier below is owned, not enough Color.
	UNAFFORDABLE,
	## The tier below in this colour is not owned, so it cannot be bought at
	## any price (docs/color-economy.md sequential prerequisites).
	LOCKED,
}

@export var id: StringName = &""
@export var name_key: String = ""

## Index into `MetaCatalog.COLORS`.
@export var color_index: int = 0

## 1 through 6.
@export var tier: int = 1

@export var cost: int = 0
@export var state: State = State.LOCKED


func is_owned() -> bool:
	return state == State.OWNED


func is_buyable() -> bool:
	return state == State.AFFORDABLE
