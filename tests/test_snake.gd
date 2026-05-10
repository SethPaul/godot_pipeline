extends GdUnitTestSuite

func test_initial_length() -> void:
	var s := Snake.new(Vector2i(5, 5), 4, Snake.RIGHT)
	assert_int(s.length()).is_equal(4)
	# Head + 3 segments behind it, in the opposite of heading.
	assert_array(s.segments).contains_exactly([
		Vector2i(5, 5),
		Vector2i(4, 5),
		Vector2i(3, 5),
		Vector2i(2, 5),
	])

func test_step_advances_head_in_heading() -> void:
	var s := Snake.new(Vector2i(5, 5), 3, Snake.RIGHT)
	var new_head: Vector2i = s.step()
	assert_object(new_head).is_equal(Vector2i(6, 5))
	assert_int(s.length()).is_equal(3)
	assert_array(s.segments).contains_exactly([
		Vector2i(6, 5),
		Vector2i(5, 5),
		Vector2i(4, 5),
	])

func test_grow_increases_length_after_next_step() -> void:
	var s := Snake.new(Vector2i(5, 5), 3, Snake.RIGHT)
	s.grow(1)
	# Length is unchanged until step().
	assert_int(s.length()).is_equal(3)
	s.step()
	assert_int(s.length()).is_equal(4)

func test_self_collision_detected() -> void:
	# Manually construct a snake whose head overlaps a body cell.
	var s := Snake.new(Vector2i(0, 0), 1, Snake.RIGHT)
	s.segments = [Vector2i(2, 2), Vector2i(2, 3), Vector2i(2, 2)]
	assert_bool(s.collides_with_self()).is_true()

func test_no_self_collision_on_normal_path() -> void:
	var s := Snake.new(Vector2i(5, 5), 4, Snake.RIGHT)
	assert_bool(s.collides_with_self()).is_false()

func test_180_turn_is_rejected() -> void:
	var s := Snake.new(Vector2i(5, 5), 3, Snake.RIGHT)
	# Trying to immediately turn LEFT (opposite of RIGHT) is a no-op.
	var accepted: bool = s.set_heading(Snake.LEFT)
	assert_bool(accepted).is_false()
	assert_object(s.pending_heading).is_equal(Snake.RIGHT)

func test_perpendicular_turn_accepted() -> void:
	var s := Snake.new(Vector2i(5, 5), 3, Snake.RIGHT)
	assert_bool(s.set_heading(Snake.UP)).is_true()
	var new_head: Vector2i = s.step()
	assert_object(new_head).is_equal(Vector2i(5, 4))

func test_zero_heading_rejected() -> void:
	var s := Snake.new()
	assert_bool(s.set_heading(Vector2i.ZERO)).is_false()

func test_occupies_reports_membership() -> void:
	var s := Snake.new(Vector2i(5, 5), 3, Snake.RIGHT)
	assert_bool(s.occupies(Vector2i(5, 5))).is_true()
	assert_bool(s.occupies(Vector2i(4, 5))).is_true()
	assert_bool(s.occupies(Vector2i(99, 99))).is_false()
