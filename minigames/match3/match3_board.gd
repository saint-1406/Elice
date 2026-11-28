class_name Match3Board
extends RefCounted
## Pure rules of "Три в ряд": grid, swaps, matches, gravity, refill, shuffle.
## No nodes here, so the rules can be tested headless.

const EMPTY := -1

var width := 7
var height := 7
var kinds := 5
var cells: PackedInt32Array = PackedInt32Array()
var rng := RandomNumberGenerator.new()


func _init(w := 7, h := 7, k := 5, seed_value := 0) -> void:
	width = w
	height = h
	kinds = k
	if seed_value != 0:
		rng.seed = seed_value
	else:
		rng.randomize()
	cells.resize(width * height)


func idx(x: int, y: int) -> int:
	return y * width + x


func pos(i: int) -> Vector2i:
	return Vector2i(i % width, i / width)


func at(x: int, y: int) -> int:
	if x < 0 or y < 0 or x >= width or y >= height:
		return EMPTY
	return cells[idx(x, y)]


## Fills the board with no ready matches and at least one possible move.
func fill_initial() -> void:
	for attempt in 200:
		for y in height:
			for x in width:
				var options: Array[int] = []
				for k in kinds:
					var bad := (x >= 2 and at(x - 1, y) == k and at(x - 2, y) == k) \
						or (y >= 2 and at(x, y - 1) == k and at(x, y - 2) == k)
					if not bad:
						options.append(k)
				cells[idx(x, y)] = options[rng.randi_range(0, options.size() - 1)]
		if has_move():
			return


func are_adjacent(a: int, b: int) -> bool:
	var pa := pos(a)
	var pb := pos(b)
	return absi(pa.x - pb.x) + absi(pa.y - pb.y) == 1


func swap(a: int, b: int) -> void:
	var t := cells[a]
	cells[a] = cells[b]
	cells[b] = t


## Returns {cells: Array[int] (unique indices), runs: Array[int] (lengths)}.
func find_matches() -> Dictionary:
	var marked := {}
	var runs: Array[int] = []
	for y in height:
		var x := 0
		while x < width:
			var k := at(x, y)
			var n := 1
			while k != EMPTY and at(x + n, y) == k:
				n += 1
			if k != EMPTY and n >= 3:
				runs.append(n)
				for i in n:
					marked[idx(x + i, y)] = true
			x += n
	for x in width:
		var y := 0
		while y < height:
			var k := at(x, y)
			var n := 1
			while k != EMPTY and at(x, y + n) == k:
				n += 1
			if k != EMPTY and n >= 3:
				runs.append(n)
				for i in n:
					marked[idx(x, y + i)] = true
			y += n
	var out: Array[int] = []
	for key in marked.keys():
		out.append(int(key))
	return {"cells": out, "runs": runs}


func has_matches() -> bool:
	return not find_matches().cells.is_empty()


func swap_makes_match(a: int, b: int) -> bool:
	if not are_adjacent(a, b):
		return false
	swap(a, b)
	var ok := _matches_at(a) or _matches_at(b)
	swap(a, b)
	return ok


func _matches_at(i: int) -> bool:
	var p := pos(i)
	var k := cells[i]
	if k == EMPTY:
		return false
	var h := 1 + _run(p, Vector2i(-1, 0), k) + _run(p, Vector2i(1, 0), k)
	var v := 1 + _run(p, Vector2i(0, -1), k) + _run(p, Vector2i(0, 1), k)
	return h >= 3 or v >= 3


func _run(p: Vector2i, dir: Vector2i, k: int) -> int:
	var n := 0
	var q := p + dir
	while at(q.x, q.y) == k:
		n += 1
		q += dir
	return n


## Returns a pair [a, b] that makes a match, or [] when the board is stuck.
func find_move() -> Array:
	for y in height:
		for x in width:
			var a := idx(x, y)
			if x + 1 < width and swap_makes_match(a, idx(x + 1, y)):
				return [a, idx(x + 1, y)]
			if y + 1 < height and swap_makes_match(a, idx(x, y + 1)):
				return [a, idx(x, y + 1)]
	return []


func has_move() -> bool:
	return not find_move().is_empty()


func clear_cells(list: Array) -> void:
	for i in list:
		cells[i] = EMPTY


## Drops tiles down and spawns new ones on top.
## Returns moves: [{to: int, from_y: int, kind: int, spawned: bool}] for animation;
## spawned tiles start above the board (from_y < 0).
func collapse_and_refill() -> Array:
	var moves: Array = []
	for x in width:
		var write := height - 1
		for y in range(height - 1, -1, -1):
			var k := at(x, y)
			if k != EMPTY:
				if write != y:
					cells[idx(x, write)] = k
					cells[idx(x, y)] = EMPTY
					moves.append({"to": idx(x, write), "from_y": y, "kind": k, "spawned": false})
				write -= 1
		var missing := write + 1
		for y in range(write, -1, -1):
			var k := rng.randi_range(0, kinds - 1)
			cells[idx(x, y)] = k
			moves.append({"to": idx(x, y), "from_y": y - missing, "kind": k, "spawned": true})
	return moves


## Reorders the existing tiles until there are no ready matches and a move exists.
func shuffle() -> void:
	var pool: Array = Array(cells)
	for attempt in 100:
		for i in range(pool.size() - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var t = pool[i]
			pool[i] = pool[j]
			pool[j] = t
		cells = PackedInt32Array(pool)
		if not has_matches() and has_move():
			return
	fill_initial()


## Score for one cascade step: 10 per tile, bonus for long runs, times the chain step.
static func score_for(cleared: int, runs: Array, chain: int) -> int:
	var s := cleared * 10
	for n in runs:
		if n == 4:
			s += 20
		elif n >= 5:
			s += 50
	return s * chain
