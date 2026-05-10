class_name Apple
extends RefCounted
## Apple position holder. RefCounted so it can be unit-tested without
## a scene. Rendering lives in SnakeGame.

var position: Vector2i = Vector2i.ZERO
var is_golden: bool = false

func _init(initial: Vector2i = Vector2i.ZERO) -> void:
	position = initial

## Place the apple on a random cell that is NOT in `occupied`.
## Returns true on success, false if the grid is full.
## `rng` lets tests inject a deterministic RandomNumberGenerator.
func respawn(grid_size: Vector2i, occupied: Array[Vector2i], rng: RandomNumberGenerator = null, golden: bool = false) -> bool:
	var total: int = grid_size.x * grid_size.y
	if occupied.size() >= total:
		return false
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.randomize()
	# Build a list of free cells, then pick one. O(grid_size) but the
	# grid is tiny (24x36 = 864 cells) and this avoids unbounded retry
	# loops when the snake has eaten most of the map.
	var free: Array[Vector2i] = []
	for x in grid_size.x:
		for y in grid_size.y:
			var cell := Vector2i(x, y)
			if not occupied.has(cell):
				free.append(cell)
	position = free[rng.randi_range(0, free.size() - 1)]
	is_golden = golden
	return true
