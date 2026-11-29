extends Node
## Static game content: items, appearance options, mini-game registry and level configs.
## Everything here is read from JSON in res://data so content changes need no code changes.

const SLOTS: Array[String] = ["head", "top", "bottom", "shoes"]
const SLOT_NAMES := {"head": "Голова", "top": "Верх", "bottom": "Низ", "shoes": "Обувь"}

var items: Dictionary = {}          # id -> item dict
var item_order: Array[String] = []
var skins: Array = []
var hair_styles: Array = []
var hair_colors: Array = []
var minigames: Array = []           # registry entries
var _minigame_by_id: Dictionary = {}
var _level_cache: Dictionary = {}   # "game:index" -> generated level


func _init() -> void:
	load_all()


func load_all() -> void:
	items.clear()
	item_order.clear()
	for it in _read_json("res://data/items.json").get("items", []):
		items[it.id] = it
		item_order.append(it.id)
	var app: Dictionary = _read_json("res://data/appearance.json")
	skins = app.get("skins", [])
	hair_styles = app.get("hair_styles", [])
	hair_colors = app.get("hair_colors", [])
	minigames = []
	_minigame_by_id.clear()
	_level_cache.clear()
	for mg in _read_json("res://data/minigames.json").get("minigames", []):
		# a game has either a fixed list ("levels") or a procedural generator
		if mg.has("levels"):
			mg["levels_data"] = _read_json(mg.levels).get("levels", [])
		if mg.has("generator"):
			mg["generator_script"] = load(mg.generator.script)
			mg["generator_config"] = _read_json(mg.generator.config)
		minigames.append(mg)
		_minigame_by_id[mg.id] = mg


func get_item(id: String) -> Dictionary:
	return items.get(id, {})


func items_for_slot(slot: String) -> Array[String]:
	var out: Array[String] = []
	for id in item_order:
		if items[id].slot == slot:
			out.append(id)
	return out


func starter_items() -> Array[String]:
	var out: Array[String] = []
	for id in item_order:
		if items[id].get("starter", false):
			out.append(id)
	return out


func get_minigame(id: String) -> Dictionary:
	return _minigame_by_id.get(id, {})


## Endless games generate level N on demand; there is always a next level.
func is_endless(game_id: String) -> bool:
	return get_minigame(game_id).has("generator")


## Fixed level list (empty for endless games).
func get_levels(game_id: String) -> Array:
	return get_minigame(game_id).get("levels_data", [])


func level_count(game_id: String) -> int:
	return -1 if is_endless(game_id) else get_levels(game_id).size()


## index is 0-based (level number = index + 1). Generated levels are cached and are
## identical on every call and every device.
func get_level(game_id: String, index: int) -> Dictionary:
	if index < 0:
		return {}
	var mg := get_minigame(game_id)
	if mg.has("generator"):
		var key := "%s:%d" % [game_id, index]
		if not _level_cache.has(key):
			_level_cache[key] = mg.generator_script.make(index + 1, mg.generator_config)
		return _level_cache[key]
	var levels := get_levels(game_id)
	if index >= levels.size():
		return {}
	return levels[index]


func default_appearance() -> Dictionary:
	return {"skin": 1, "hair_style": "bob", "hair_color": "brown"}


static func _read_json(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("Cannot open %s" % path)
		return {}
	var parsed = JSON.parse_string(f.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("Bad JSON in %s" % path)
		return {}
	return parsed
