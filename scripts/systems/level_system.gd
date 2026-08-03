class_name LevelSystem
extends Node

## In-run progression. Counts Thanks, fires a level-up on the canon curve, and
## applies the chosen card to the player's stat engine.
##
## Implements docs/thanks-system.md (curve, queued level-ups, 1 reroll and
## 1 banish per run) and docs/player-stats.md (pool rules: color cards appear
## only for colors in the equipped loadout, ~15 general cards, additive within
## a stat). Every value comes from data/level_cards.json.
##
## There is no UI in here. A screen listens to level_up_ready, shows the cards,
## and calls apply_card() with the dictionary the player picked.
##
## A card is a plain Dictionary. Presentation:
##   id         unique for the run, and the banish key
##   name_key   locale key for the title (locale/en.po owns the wording)
##   body_key   locale key for the body text
##   body_args  fills {0} in the body. A color card's body also takes {1} —
##              the UI appends tr(kind_key) for it
##   kind_key   CARD_KIND_STAT, or CARD_KIND_RED and friends
##   color      "" for a general card, otherwise the paint color it upgrades
## Mechanics:
##   stat       the player stat the card moves
##   mode       "add" for flat values, "percent" for a share of the stat's base
##   value      the amount, signed
##
## Usage (the main scene owns the wiring):
##   var levels := LevelSystem.new()
##   add_child(levels)
##   levels.configure(player)
##   levels.level_up_ready.connect(_on_level_up_ready)
##   # ...player picks one:
##   levels.apply_card(choices[index])

## Thanks changed. `into_level` is progress toward the next level-up and
## `needed` is what that level costs (0 once the curve is exhausted).
signal thanks_changed(total: int, into_level: int, needed: int)
## A threshold was crossed. Cards follow in level_up_ready.
signal level_gained(level: int)
## Cards are on the table. The run is waiting for apply_card().
signal level_up_ready(choices: Array)
## A card was taken and its modifier is live on the player.
signal card_applied(card: Dictionary)
signal charges_changed(rerolls: int, banishes: int)

var _player: CharacterBody3D
var _cfg: Dictionary = {}

var _thresholds: Array = []
var _post_curve_threshold: int = 0
var _draw_count: int = 3
var _rerolls: int = 0
var _banishes: int = 0

var _total_thanks: int = 0
var _level: int = 0
var _thanks_into_level: int = 0
## Level-ups earned but not yet spent. Two thresholds crossed by one pickup
## burst are presented back to back (docs/combat-math.md edge cases).
var _pending_levels: int = 0

## Cards on the table right now. Empty means no prompt is open.
var _choices: Array[Dictionary] = []
## Everything still drawable this run. Banish removes from here.
var _pool: Array[Dictionary] = []

var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()


## Wires the system to a player and builds the run's card pool. `colors`
## overrides loadout detection — pass it from a run setup screen, or leave it
## empty to read the equipped skills.
func configure(player: CharacterBody3D, colors: PackedStringArray = PackedStringArray()) -> void:
	_player = player
	_cfg = GameData.level_cards()

	_thresholds = _cfg.get("thresholds", [])
	_post_curve_threshold = int(_cfg.get("post_curve_threshold", 0))
	_draw_count = int(_cfg.get("draw_count", 3))
	_rerolls = int(_cfg.get("reroll_charges", 1))
	_banishes = int(_cfg.get("banish_charges", 1))

	if colors.is_empty():
		colors = _loadout_colors(player)
	_build_pool(colors)

	if ThanksOrbPool and not ThanksOrbPool.thanks_collected.is_connected(add_thanks):
		ThanksOrbPool.thanks_collected.connect(add_thanks)

	charges_changed.emit(_rerolls, _banishes)
	thanks_changed.emit(_total_thanks, _thanks_into_level, next_threshold())


## Deterministic draws for tests.
func set_seed(value: int) -> void:
	_rng.seed = value


# --- Thanks -----------------------------------------------------------------


## Credits collected Thanks. Wired to ThanksOrbPool.thanks_collected, which is
## the only route Thanks reach this system by.
func add_thanks(amount: int = 1) -> void:
	if amount <= 0:
		return

	_total_thanks += amount
	_thanks_into_level += amount

	var cost := next_threshold()
	while cost > 0 and _thanks_into_level >= cost:
		_thanks_into_level -= cost
		_level += 1
		_pending_levels += 1
		level_gained.emit(_level)
		cost = next_threshold()

	thanks_changed.emit(_total_thanks, _thanks_into_level, cost)
	_present_if_idle()


## Thanks the next level costs, or 0 when there are no more level-ups.
func next_threshold() -> int:
	if _level < _thresholds.size():
		return int(_thresholds[_level])
	return _post_curve_threshold


func get_level() -> int:
	return _level


func get_total_thanks() -> int:
	return _total_thanks


func get_thanks_into_level() -> int:
	return _thanks_into_level


func get_rerolls() -> int:
	return _rerolls


func get_banishes() -> int:
	return _banishes


## Cards currently on the table. Empty when no prompt is open.
func get_choices() -> Array[Dictionary]:
	return _choices.duplicate()


func is_choice_open() -> bool:
	return not _choices.is_empty()


## [rerolls_left, banishes_left] — for the card overlay and suspend snapshot.
func charges() -> Array[int]:
	return [_rerolls, _banishes]


# --- Cards ------------------------------------------------------------------


## Takes `card` — which must be one of the cards currently on the table — and
## applies its modifier to the player. Presents the next queued level-up, if
## any, immediately after.
func apply_card(card: Dictionary) -> void:
	if _choices.is_empty():
		push_warning("LevelSystem: apply_card() with no level-up open — ignored")
		return
	if _index_of(_choices, card) < 0:
		push_warning(
			"LevelSystem: card '%s' was not on the table — pass back one of the "
			% card.get("id", "?")
			+ "dictionaries from level_up_ready"
		)
		return

	_apply_to_player(card)
	_choices.clear()
	_pending_levels = maxi(_pending_levels - 1, 0)
	card_applied.emit(card)
	_present_if_idle()


## Rebuilds mid-run state from a suspend snapshot: re-applies every picked
## card's effect and restores counters without presenting choices
## (docs/save-and-settings.md §2.5 — cards replay through the normal path).
func restore(total_thanks: int, picked_cards: Array, rerolls: int, banishes: int) -> void:
	for card in picked_cards:
		_apply_to_player(card)
	_total_thanks = total_thanks
	_level = 0
	_thanks_into_level = total_thanks
	var cost := next_threshold()
	while cost > 0 and _thanks_into_level >= cost:
		_thanks_into_level -= cost
		_level += 1
		cost = next_threshold()
	_pending_levels = 0
	_choices.clear()
	_rerolls = rerolls
	_banishes = banishes
	charges_changed.emit(_rerolls, _banishes)
	thanks_changed.emit(_total_thanks, _thanks_into_level, cost)


## Permanent meta ranks (Fresh Start / Clean Slate) add charges on top of the
## per-run base (docs/color-economy.md stat tracks).
func add_bonus_charges(rerolls: int, banishes: int) -> void:
	_rerolls += rerolls
	_banishes += banishes
	charges_changed.emit(_rerolls, _banishes)


## Redraws the open prompt. One charge per run (docs/player-stats.md).
## Returns false when there is nothing to reroll or no charge left.
func reroll() -> bool:
	if _choices.is_empty() or _rerolls <= 0:
		return false
	_rerolls -= 1
	_choices = _draw(_draw_count, [])
	charges_changed.emit(_rerolls, _banishes)
	level_up_ready.emit(_choices.duplicate())
	return true


## Removes `card` from the pool for the rest of the run and replaces it on the
## table. One charge per run. Returns false when there is nothing to banish or
## no charge left.
func banish(card: Dictionary) -> bool:
	if _choices.is_empty() or _banishes <= 0:
		return false
	var index := _index_of(_choices, card)
	if index < 0:
		return false

	_banishes -= 1
	var banished_id: String = card.get("id", "")
	var pool_index := _index_of(_pool, card)
	if pool_index >= 0:
		_pool.remove_at(pool_index)

	# Only the banished slot is redrawn — the other offers stand.
	var replacement := _draw(1, _choices)
	if replacement.is_empty():
		_choices.remove_at(index)
	else:
		_choices[index] = replacement[0]

	charges_changed.emit(_rerolls, _banishes)
	level_up_ready.emit(_choices.duplicate())
	if banished_id == "":
		push_warning("LevelSystem: banished a card with no id — check data/level_cards.json")
	return true


func _present_if_idle() -> void:
	if not _choices.is_empty() or _pending_levels <= 0:
		return
	_choices = _draw(_draw_count, [])
	if _choices.is_empty():
		push_warning("LevelSystem: card pool is empty — level %d has nothing to offer" % _level)
		_pending_levels = 0
		return
	level_up_ready.emit(_choices.duplicate())


## Picks up to `count` distinct cards, skipping anything already in `exclude`.
func _draw(count: int, exclude: Array[Dictionary]) -> Array[Dictionary]:
	var candidates: Array[Dictionary] = []
	for card in _pool:
		if _index_of(exclude, card) < 0:
			candidates.append(card)

	var drawn: Array[Dictionary] = []
	for i in mini(count, candidates.size()):
		var pick := _rng.randi_range(0, candidates.size() - 1)
		drawn.append(candidates[pick])
		candidates.remove_at(pick)
	return drawn


func _apply_to_player(card: Dictionary) -> void:
	var stat := StringName(card.get("stat", ""))
	var value: float = card.get("value", 0.0)
	if card.get("mode", "add") == "percent":
		value *= _player.get_base_stat(stat)

	# Cards are additive within a stat and the player caps them at +100% per run
	# (docs/combat-math.md stacking rules). The source is unique per pick, so
	# taking the same card twice stacks instead of replacing.
	_player.add_modifier(
		stat, StringName("card_%s_%d" % [card.get("id", "card"), _level]), &"add", value
	)


# --- Pool -------------------------------------------------------------------


func _build_pool(colors: PackedStringArray) -> void:
	_pool.clear()

	for entry: Dictionary in _cfg.get("general_cards", []):
		var card := entry.duplicate()
		card["color"] = ""
		card["kind_key"] = "CARD_KIND_STAT"
		if _validate(card):
			_pool.append(card)

	var kind_keys: Dictionary = _cfg.get("color_kind_keys", {})
	for color in colors:
		for template: Dictionary in _cfg.get("color_card_templates", []):
			var card := template.duplicate()
			card["id"] = "%s_%s" % [color, template.get("id", "card")]
			card["stat"] = String(template.get("stat", "")).replace("{color}", color)
			card["color"] = color
			card["kind_key"] = kind_keys.get(color, "CARD_KIND_STAT")
			if _validate(card):
				_pool.append(card)

	if _pool.is_empty():
		push_error(
			"LevelSystem: built an empty card pool — check general_cards and "
			+ "color_card_templates in data/level_cards.json"
		)


## A card whose stat the player does not know would apply nothing, so it never
## enters the pool and the mismatch is reported at configure time.
func _validate(card: Dictionary) -> bool:
	var stat := StringName(card.get("stat", ""))
	if _player and not _player.has_stat(stat):
		push_error(
			"LevelSystem: card '%s' targets unknown stat '%s' — fix the stat name "
			% [card.get("id", "?"), stat]
			+ "in data/level_cards.json or add the stat to player.gd"
		)
		return false
	return true


## Colors of the equipped loadout. Color cards are filtered to these, so a
## mono-red player never draws a green card (docs/player-stats.md pool rules).
func _loadout_colors(player: CharacterBody3D) -> PackedStringArray:
	var colors := PackedStringArray()
	var skill_colors: Dictionary = _cfg.get("skill_colors", {})
	var manager := player.get_node_or_null(^"SkillManager")

	if not manager:
		push_warning(
			"LevelSystem: player has no SkillManager, cannot read the loadout — "
			+ "offering every color instead of the equipped ones"
		)
		for color: String in skill_colors.values():
			if color not in colors:
				colors.append(color)
		return colors

	for skill: Skill in manager.skills:
		if not skill:
			continue
		var class_id: String = skill.get_script().get_global_name()
		if not skill_colors.has(class_id):
			push_warning(
				"LevelSystem: no color for skill '%s' — add it to skill_colors in "
				% class_id
				+ "data/level_cards.json or its color cards will never appear"
			)
			continue
		var color: String = skill_colors[class_id]
		if color not in colors:
			colors.append(color)
	return colors


func _index_of(cards: Array, card: Dictionary) -> int:
	var wanted: String = card.get("id", "")
	for i in cards.size():
		if (cards[i] as Dictionary).get("id", "") == wanted:
			return i
	return -1
