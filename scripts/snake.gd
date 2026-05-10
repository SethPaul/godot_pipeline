class_name Snake
extends RefCounted
## Pure data + logic for the snake. No nodes, no rendering — that lives in
## SnakeGame. Keeping it RefCounted (no _process, no scene tree) makes it
## trivial to unit-test under GdUnit4 without instantiating a scene.

const UP    := Vector2i(0, -1)
const DOWN  := Vector2i(0,  1)
const LEFT  := Vector2i(-1, 0)
const RIGHT := Vector2i(1,  0)

var segments: Array[Vector2i] = []
var heading: Vector2i = RIGHT
## Buffered next heading. Applied at the start of step(). Prevents the
## player from turning twice between ticks and reversing into themselves.
var pending_heading: Vector2i = RIGHT

## Length to grow on next steps. Decremented per step until 0 — that way
## the tail "lags" naturally after eating an apple.
var pending_growth: int = 0

func _init(start: Vector2i = Vector2i(5, 5), length: int = 3, initial_heading: Vector2i = RIGHT) -> void:
	heading = initial_heading
	pending_heading = initial_heading
	segments.clear()
	for i in length:
		segments.append(start - initial_heading * i)

func head() -> Vector2i:
	return segments[0]

func tail() -> Vector2i:
	return segments[segments.size() - 1]

## Try to set a new heading. 180° reversals on the current heading are
## ignored (you can't immediately turn back into yourself).
func set_heading(new_heading: Vector2i) -> bool:
	if new_heading == Vector2i.ZERO:
		return false
	if new_heading == -heading:
		return false
	pending_heading = new_heading
	return true

## Advance one cell in the current heading. Returns the new head position.
## Caller is responsible for collision detection vs apple / walls.
func step() -> Vector2i:
	heading = pending_heading
	var new_head: Vector2i = segments[0] + heading
	segments.insert(0, new_head)
	if pending_growth > 0:
		pending_growth -= 1
	else:
		segments.pop_back()
	return new_head

func grow(n: int = 1) -> void:
	pending_growth += n

## True if the head occupies the same cell as any other segment.
## Cheap and correct for snake's size.
func collides_with_self() -> bool:
	for i in range(1, segments.size()):
		if segments[i] == segments[0]:
			return true
	return false

func length() -> int:
	return segments.size()

func occupies(cell: Vector2i) -> bool:
	return segments.has(cell)
