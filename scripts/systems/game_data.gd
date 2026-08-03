class_name GameData
extends RefCounted

## Parsed access to the JSON tuning files under data/. Every gameplay value
## these files hold is a designer knob (.claude/rules/gameplay-code.md — no
## hardcoded gameplay values), so nothing here interprets them; callers read
## the dictionary and supply their own fallback.
##
## Files are read once and cached for the process. They are tuning data, not
## save data — reloading a scene must not re-parse them.
##
## Usage:
##   var cfg := GameData.enemy_lifecycle()
##   var stagger: float = float(cfg.get("awakening_duration", 0.5))

const ENEMY_LIFECYCLE_PATH := "res://data/enemy_lifecycle.json"
const LEVEL_CARDS_PATH := "res://data/level_cards.json"

static var _cache := {}


## Restoration lifecycle timings, tint, and Thanks payouts.
## Implements docs/enemy-design.md "Enemy Lifecycle".
static func enemy_lifecycle() -> Dictionary:
	return load_file(ENEMY_LIFECYCLE_PATH)


## Level-up curve and the card pool.
## Implements docs/thanks-system.md and docs/player-stats.md.
static func level_cards() -> Dictionary:
	return load_file(LEVEL_CARDS_PATH)


## Reads and caches a JSON object. Returns an empty dictionary on any failure,
## after a push_error naming the file and the fix — a missing tuning file must
## be loud, never a silent set of zeroes.
static func load_file(path: String) -> Dictionary:
	if _cache.has(path):
		return _cache[path]

	var file := FileAccess.open(path, FileAccess.READ)
	if not file:
		push_error(
			"GameData: cannot open %s (error %d) — restore the file or fix the path"
				% [path, FileAccess.get_open_error()]
		)
		_cache[path] = {}
		return _cache[path]

	var json := JSON.new()
	if json.parse(file.get_as_text()) != OK:
		push_error(
			"GameData: bad JSON in %s line %d: %s — fix the syntax at that line"
				% [path, json.get_error_line(), json.get_error_message()]
		)
		_cache[path] = {}
		return _cache[path]

	if typeof(json.data) != TYPE_DICTIONARY:
		push_error(
			"GameData: %s must hold a JSON object at the top level, got %s"
				% [path, type_string(typeof(json.data))]
		)
		_cache[path] = {}
		return _cache[path]

	_cache[path] = json.data
	return _cache[path]
