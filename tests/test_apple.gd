extends GdUnitTestSuite

func _make_rng(seed_value: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng

func test_respawn_lands_in_grid() -> void:
	var grid := Vector2i(10, 10)
	var apple := Apple.new()
	var occupied: Array[Vector2i] = []
	assert_bool(apple.respawn(grid, occupied, _make_rng(1))).is_true()
	assert_int(apple.position.x).is_between(0, grid.x - 1)
	assert_int(apple.position.y).is_between(0, grid.y - 1)

func test_respawn_avoids_occupied_cells() -> void:
	var grid := Vector2i(4, 4)
	var apple := Apple.new()
	# Block 15 of 16 cells. The apple MUST land on the one free square.
	var free_cell := Vector2i(2, 1)
	var occupied: Array[Vector2i] = []
	for x in grid.x:
		for y in grid.y:
			var cell := Vector2i(x, y)
			if cell != free_cell:
				occupied.append(cell)
	for trial in 50:
		assert_bool(apple.respawn(grid, occupied, _make_rng(trial + 1))).is_true()
		assert_object(apple.position).is_equal(free_cell)

func test_respawn_sets_golden_flag() -> void:
	var grid := Vector2i(10, 10)
	var apple := Apple.new()
	var occupied: Array[Vector2i] = []
	assert_bool(apple.respawn(grid, occupied, _make_rng(1), true)).is_true()
	assert_bool(apple.is_golden).is_true()
	assert_bool(apple.respawn(grid, occupied, _make_rng(1), false)).is_true()
	assert_bool(apple.is_golden).is_false()

func test_respawn_returns_false_when_grid_full() -> void:
	var grid := Vector2i(2, 2)
	var apple := Apple.new()
	var occupied: Array[Vector2i] = [
		Vector2i(0, 0), Vector2i(0, 1),
		Vector2i(1, 0), Vector2i(1, 1),
	]
	assert_bool(apple.respawn(grid, occupied, _make_rng(1))).is_false()
