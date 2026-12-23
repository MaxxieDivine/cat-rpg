extends RefCounted
## The playtester's route finder: A* on a grid over the area, using the
## world's own collision rules (bounds, solids, barriers that are up) for
## Fern's footprint. The bot only uses it to decide which way to push the
## stick; the game still moves Fern.

const CELL := 4.0

var world
var _cols := 0
var _rows := 0
var _origin := Vector2.ZERO
var _free: PackedByteArray


func _init(w) -> void:
	world = w
	_build()


func _build() -> void:
	var b: Rect2 = world.bounds
	_origin = b.position
	_cols = int(ceil(b.size.x / CELL)) + 1
	_rows = int(ceil(b.size.y / CELL)) + 1
	_free = PackedByteArray()
	_free.resize(_cols * _rows)
	for r in _rows:
		for c in _cols:
			_free[r * _cols + c] = 1 if walkable(_cell_pos(c, r)) else 0


## Whether Fern's feet can stand at `p` (the same tests world.gd's
## _move_axis() makes).
func walkable(p: Vector2) -> bool:
	var r: Rect2 = world.footprint_rect(p, world.player_footprint)
	if not world.bounds.encloses(r):
		return false
	for s: Rect2 in world.solids:
		if s.intersects(r):
			return false
	for b: Dictionary in world.barriers:
		if world.barrier_up(b) and (b["rect"] as Rect2).intersects(r):
			return false
	return true


func _cell_pos(c: int, r: int) -> Vector2:
	return _origin + Vector2(c * CELL, r * CELL)


func _cell_of(p: Vector2) -> Vector2i:
	var q := (p - _origin) / CELL
	return Vector2i(clampi(int(round(q.x)), 0, _cols - 1), clampi(int(round(q.y)), 0, _rows - 1))


func _is_free(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < _cols and c.y < _rows and _free[c.y * _cols + c.x] == 1


## The free cell nearest `p` (searching outward), or (-1, -1).
func _nearest_free(p: Vector2) -> Vector2i:
	var c0 := _cell_of(p)
	if _is_free(c0):
		return c0
	for rad in range(1, 40):
		var best := Vector2i(-1, -1)
		var best_d := INF
		for dy in range(-rad, rad + 1):
			for dx in range(-rad, rad + 1):
				if maxi(absi(dx), absi(dy)) != rad:
					continue
				var c := c0 + Vector2i(dx, dy)
				if _is_free(c):
					var d := _cell_pos(c.x, c.y).distance_to(p)
					if d < best_d:
						best_d = d
						best = c
		if best.x >= 0:
			return best
	return Vector2i(-1, -1)


## Waypoints (world px) from `from` to the walkable spot nearest `to`;
## empty if there is no way.
func route(from: Vector2, to: Vector2) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var start := _nearest_free(from)
	var goal := _nearest_free(to)
	if start.x < 0 or goal.x < 0:
		return out
	var n := _cols * _rows
	var g := PackedFloat32Array()
	g.resize(n)
	g.fill(INF)
	var came := PackedInt32Array()
	came.resize(n)
	came.fill(-1)
	var closed := PackedByteArray()
	closed.resize(n)
	var si := start.y * _cols + start.x
	var gi := goal.y * _cols + goal.x
	g[si] = 0.0
	# A small binary heap of [f, index].
	var heap: Array = [[0.0, si]]
	var dirs := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]
	while not heap.is_empty():
		var top: Array = _pop(heap)
		var i: int = top[1]
		if closed[i] == 1:
			continue
		closed[i] = 1
		if i == gi:
			break
		var c := Vector2i(i % _cols, i / _cols)
		for d: Vector2i in dirs:
			var nc := c + d
			if not _is_free(nc):
				continue
			# No cutting corners past a solid.
			if d.x != 0 and d.y != 0 and (not _is_free(Vector2i(c.x + d.x, c.y)) or not _is_free(Vector2i(c.x, c.y + d.y))):
				continue
			var ni := nc.y * _cols + nc.x
			var step := 1.4142 if d.x != 0 and d.y != 0 else 1.0
			var ng := g[i] + step
			if ng < g[ni]:
				g[ni] = ng
				came[ni] = i
				_push(heap, [ng + Vector2(nc - goal).length(), ni])
	if came[gi] == -1 and gi != si:
		return out
	var cells: Array[int] = []
	var k := gi
	while k != -1:
		cells.push_front(k)
		k = came[k]
	for ci in cells:
		out.append(_cell_pos(ci % _cols, ci / _cols))
	return _smooth(out)


## Drops waypoints that a straight line can skip.
func _smooth(pts: Array[Vector2]) -> Array[Vector2]:
	if pts.size() <= 2:
		return pts
	var out: Array[Vector2] = [pts[0]]
	var i := 0
	while i < pts.size() - 1:
		var j := pts.size() - 1
		while j > i + 1 and not clear_line(pts[i], pts[j]):
			j -= 1
		out.append(pts[j])
		i = j
	return out


func clear_line(a: Vector2, b: Vector2) -> bool:
	var steps := maxi(1, int(a.distance_to(b) / 2.0))
	for s in steps + 1:
		if not walkable(a.lerp(b, float(s) / steps)):
			return false
	return true


func _push(heap: Array, item: Array) -> void:
	heap.append(item)
	var i := heap.size() - 1
	while i > 0:
		var p := (i - 1) / 2
		if heap[p][0] <= heap[i][0]:
			break
		var t = heap[p]
		heap[p] = heap[i]
		heap[i] = t
		i = p


func _pop(heap: Array) -> Array:
	var top: Array = heap[0]
	var last: Array = heap.pop_back()
	if heap.is_empty():
		return top
	heap[0] = last
	var i := 0
	while true:
		var l := i * 2 + 1
		var r := l + 1
		var m := i
		if l < heap.size() and heap[l][0] < heap[m][0]:
			m = l
		if r < heap.size() and heap[r][0] < heap[m][0]:
			m = r
		if m == i:
			break
		var t = heap[m]
		heap[m] = heap[i]
		heap[i] = t
		i = m
	return top
