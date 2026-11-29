extends Node
## Player progress: character, wardrobe, XP, unlocked levels and claimed mini-game runs.
##
## Mini-games never touch this state directly. They get a run from start_run() and report
## the outcome through submit_result(); this layer grants XP, rolls the item drop, unlocks
## the next level and saves everything in one atomic write. A run id can be claimed only once,
## so showing the result again or restarting the app never grants the same reward twice.

signal changed

const SAVE_VERSION := 1
const MAX_CLAIMED_RUNS := 200

var data: Node                       # GameData (injected for tests)
var save_path := "user://save.json"
var state: Dictionary = {}
var rng := RandomNumberGenerator.new()
var drop_override := ""              # "", "always", "never" (QA only)
var _open_runs: Dictionary = {}      # run_id -> run (only runs started in this session)


func _ready() -> void:
	rng.randomize()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--profile="):
			save_path = "user://save_%s.json" % arg.get_slice("=", 1)
		elif arg.begins_with("--drop="):
			drop_override = arg.get_slice("=", 1)
	setup(get_node("/root/GameData"), save_path)


func setup(game_data: Node, path: String) -> void:
	data = game_data
	save_path = path
	load_state()


# ------------------------------------------------------------------ character
func has_character() -> bool:
	return state.character != null


func get_character() -> Dictionary:
	return state.character if state.character != null else {}


func create_character(appearance: Dictionary) -> void:
	state.character = _clean_appearance(appearance)
	for id in data.starter_items():
		_grant_item(id, false)
		state.equipped[data.get_item(id).slot] = id
	save()


func update_appearance(appearance: Dictionary) -> void:
	state.character = _clean_appearance(appearance)
	save()


func _clean_appearance(a: Dictionary) -> Dictionary:
	var name := String(a.get("name", "")).strip_edges().left(16)
	if name.is_empty():
		name = "Элис"
	return {
		"name": name,
		"skin": int(a.get("skin", 1)),
		"hair_style": String(a.get("hair_style", "bob")),
		"hair_color": String(a.get("hair_color", "brown")),
	}


# ------------------------------------------------------------------ wardrobe
func get_equipped() -> Dictionary:
	return state.equipped.duplicate()


func owns(item_id: String) -> bool:
	return state.inventory.has(item_id)


func owned_for_slot(slot: String) -> Array[String]:
	var out: Array[String] = []
	for id in data.items_for_slot(slot):
		if owns(id):
			out.append(id)
	return out


func equip(item_id: String) -> bool:
	var item: Dictionary = data.get_item(item_id)
	if item.is_empty() or not owns(item_id):
		return false
	state.equipped[item.slot] = item_id
	state.new_items.erase(item_id)
	save()
	return true


func unequip(slot: String) -> void:
	if state.equipped.get(slot, "") != "":
		state.equipped[slot] = ""
		save()


func is_new(item_id: String) -> bool:
	return state.new_items.has(item_id)


func _grant_item(item_id: String, mark_new := true) -> void:
	if not state.inventory.has(item_id):
		state.inventory.append(item_id)
		if mark_new:
			state.new_items.append(item_id)


# ------------------------------------------------------------------ xp
func get_xp() -> int:
	return int(state.xp)


func level_info() -> Dictionary:
	return Rewards.level_info(get_xp())


# ------------------------------------------------------------------ mini-game progress
func _game_state(game_id: String) -> Dictionary:
	if not state.minigames.has(game_id):
		state.minigames[game_id] = {"unlocked": 1, "best": {}, "wins": {}}
	return state.minigames[game_id]


func unlocked_count(game_id: String) -> int:
	return int(_game_state(game_id).unlocked)


func is_level_unlocked(game_id: String, index: int) -> bool:
	return index < unlocked_count(game_id)


func best_score(game_id: String, level_id: String) -> int:
	return int(_game_state(game_id).best.get(level_id, 0))


func is_level_completed(game_id: String, level_id: String) -> bool:
	return int(_game_state(game_id).wins.get(level_id, 0)) > 0


func completed_count(game_id: String) -> int:
	return _game_state(game_id).wins.size()


## The next level to play (0-based): the first one not unlocked past.
func current_level(game_id: String) -> int:
	var n := unlocked_count(game_id) - 1
	var total: int = data.level_count(game_id)
	if total > 0:
		n = mini(n, total - 1)
	return n


## Starts a run of a mini-game level. The returned run is passed to the game scene and
## must come back in the result dictionary.
func start_run(game_id: String, level_index: int) -> Dictionary:
	var lvl: Dictionary = data.get_level(game_id, level_index)
	if lvl.is_empty() or not is_level_unlocked(game_id, level_index):
		return {}
	var run := {
		"run_id": "%s-%d-%d" % [game_id, Time.get_ticks_usec() + int(Time.get_unix_time_from_system() * 1000.0), rng.randi()],
		"game_id": game_id,
		"level_index": level_index,
		"level_id": lvl.id,
	}
	_open_runs[run.run_id] = run
	return run


## Single entry point for every mini-game outcome.
## result: {run_id, won: bool, score: int, ...game specific stats}
## Returns the reward record. Submitting the same run again returns the stored record
## with "repeat": true and changes nothing.
func submit_result(result: Dictionary) -> Dictionary:
	var run_id := String(result.get("run_id", ""))
	if state.claimed_runs.has(run_id):
		var old: Dictionary = state.claimed_runs[run_id].duplicate(true)
		old["repeat"] = true
		return old
	if not _open_runs.has(run_id):
		push_warning("Unknown run %s" % run_id)
		return {}
	var run: Dictionary = _open_runs[run_id]
	var game_id: String = run.game_id
	var idx: int = run.level_index
	var lvl: Dictionary = data.get_level(game_id, idx)
	var gs := _game_state(game_id)
	var won := bool(result.get("won", false))
	var score := int(result.get("score", 0))
	var before := level_info()
	var record := {
		"run_id": run_id, "game_id": game_id, "level_index": idx, "level_id": lvl.id,
		"won": won, "score": score, "xp": 0, "item": "", "drop_chance": 0.0,
		"pool_exhausted": false, "unlocked_next": false, "first_win": false,
		"level_before": before.level, "level_after": before.level, "repeat": false,
		"time": int(Time.get_unix_time_from_system()),
		"summary": String(result.get("summary", "")),
	}
	if won:
		var reward := Rewards.roll(lvl, state.inventory, rng, drop_override)
		state.xp = int(state.xp) + reward.xp
		record.xp = reward.xp
		record.drop_chance = reward.drop_chance
		record.pool_exhausted = reward.pool_exhausted
		if reward.item != "":
			_grant_item(reward.item)
			record.item = reward.item
		record.first_win = int(gs.wins.get(lvl.id, 0)) == 0
		gs.wins[lvl.id] = int(gs.wins.get(lvl.id, 0)) + 1
		gs.best[lvl.id] = max(int(gs.best.get(lvl.id, 0)), score)
		var levels_total: int = data.level_count(game_id)   # -1 = endless
		if (levels_total < 0 or idx + 1 < levels_total) and int(gs.unlocked) < idx + 2:
			gs.unlocked = idx + 2
			record.unlocked_next = true
		record.level_after = level_info().level
	state.claimed_runs[run_id] = record
	state.claimed_order.append(run_id)
	while state.claimed_order.size() > MAX_CLAIMED_RUNS:
		state.claimed_runs.erase(state.claimed_order.pop_front())
	_open_runs.erase(run_id)
	save()   # result, XP, unlock and item are persisted together
	return record.duplicate(true)


## Abandoning a run (leaving the game screen) gives nothing.
func abandon_run(run_id: String) -> void:
	_open_runs.erase(run_id)


# ------------------------------------------------------------------ small UI prefs
func get_pref(key: String, default_value: Variant = null) -> Variant:
	return state.prefs.get(key, default_value)


func set_pref(key: String, value: Variant) -> void:
	if state.prefs.get(key) != value:
		state.prefs[key] = value
		save()


# ------------------------------------------------------------------ persistence
func _empty_state() -> Dictionary:
	return {
		"version": SAVE_VERSION,
		"character": null,
		"equipped": {"head": "", "top": "", "bottom": "", "shoes": ""},
		"inventory": [],
		"new_items": [],
		"xp": 0,
		"minigames": {},
		"claimed_runs": {},
		"claimed_order": [],
		"prefs": {},
	}


func load_state() -> void:
	state = _empty_state()
	var loaded = null
	# main file first; a finished .tmp is newer than .bak if the app died mid-rename
	for path in [save_path, save_path + ".tmp", save_path + ".bak"]:
		if FileAccess.file_exists(path):
			var f := FileAccess.open(path, FileAccess.READ)
			if f:
				loaded = JSON.parse_string(f.get_as_text())
				if typeof(loaded) == TYPE_DICTIONARY:
					break
				loaded = null
	if loaded != null:
		loaded = _intify(loaded)
		for key in state.keys():
			if loaded.has(key):
				state[key] = loaded[key]
	_sanitize()
	changed.emit()


## JSON has only floats; bring whole numbers back to int so saved state round-trips exactly.
static func _intify(v: Variant) -> Variant:
	match typeof(v):
		TYPE_FLOAT:
			return int(v) if v == floor(v) and absf(v) < 1e15 else v
		TYPE_ARRAY:
			return v.map(_intify)
		TYPE_DICTIONARY:
			var out := {}
			for k in v:
				out[k] = _intify(v[k])
			return out
	return v


func _sanitize() -> void:
	state.xp = int(state.xp)
	for slot in ["head", "top", "bottom", "shoes"]:
		var id := String(state.equipped.get(slot, ""))
		var item: Dictionary = data.get_item(id) if id != "" else {}
		if id != "" and (item.is_empty() or item.slot != slot or not state.inventory.has(id)):
			id = ""
		state.equipped[slot] = id
	for game_id in state.minigames.keys():
		var gs: Dictionary = state.minigames[game_id]
		gs.unlocked = int(gs.get("unlocked", 1))
		if not gs.has("best"): gs.best = {}
		if not gs.has("wins"): gs.wins = {}


func save() -> void:
	var text := JSON.stringify(state, "\t")
	var tmp := save_path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		push_error("Cannot write save: %s" % FileAccess.get_open_error())
		return
	f.store_string(text)
	f.close()
	var abs_main := ProjectSettings.globalize_path(save_path)
	var abs_tmp := ProjectSettings.globalize_path(tmp)
	var abs_bak := abs_main + ".bak"
	if FileAccess.file_exists(save_path):
		DirAccess.remove_absolute(abs_bak)
		DirAccess.rename_absolute(abs_main, abs_bak)
	var err := DirAccess.rename_absolute(abs_tmp, abs_main)
	if err != OK:
		push_error("Save rename failed: %s" % err)
	changed.emit()


func reset_all() -> void:
	for p in [save_path, save_path + ".bak", save_path + ".tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	_open_runs.clear()
	load_state()
