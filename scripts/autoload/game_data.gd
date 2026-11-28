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
var minigames: Array = []           # registry entries (with "levels_data" loaded)
var _minigame_by_id: Dictionary = {}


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
	for mg in _read_json("res://data/minigames.json").get("minigames", []):
		mg["levels_data"] = _read_json(mg.levels).get("levels", [])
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


func get_levels(game_id: String) -> Array:
	return get_minigame(game_id).get("levels_data", [])


func get_level(game_id: String, index: int) -> Dictionary:
	var levels := get_levels(game_id)
	if index < 0 or index >= levels.size():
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
