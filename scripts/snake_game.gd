extends Node2D
## Snake game scene controller. Owns the Snake + Apple data, renders both
## on a fixed grid, ticks on a Timer, and consumes direction input from
## the on-screen D-pad.

const GRID_SIZE := Vector2i(20, 30)
const CELL_PX: int = 48           # 20*48 = 960, 30*48 = 1440 -> centered in 1080x1920
const TICK_START: float = 0.18
const TICK_FLOOR: float = 0.08
const TICK_DECREMENT: float = 0.005
const BG_COLOR := Color(0.10, 0.13, 0.18)
const BOARD_COLOR := Color(0.08, 0.10, 0.13)
const GOLDEN_EVERY: int = 5
const GOLDEN_BONUS: int = 5

@onready var tick_timer: Timer = $TickTimer
@onready var score_label: Label = $HUD/Score
@onready var game_over_panel: Control = $HUD/GameOverPanel
@onready var game_over_score: Label = $HUD/GameOverPanel/Score
@onready var dpad: Control = $HUD/TouchDPad

var snake: Snake
var apple: Apple
var score: int = 0
var alive: bool = true
var board_origin: Vector2
var apples_spawned: int = 0

func _ready() -> void:
	_size_board()
	dpad.direction_pressed.connect(_on_direction_pressed)
	game_over_panel.gui_input.connect(_on_game_over_input)
	_start_new_game()
	tick_timer.timeout.connect(_on_tick)
	tick_timer.wait_time = TICK_START
	tick_timer.start()

func _size_board() -> void:
	var board_w: int = GRID_SIZE.x * CELL_PX
	var board_h: int = GRID_SIZE.y * CELL_PX
	var viewport_size: Vector2 = get_viewport_rect().size
	board_origin = Vector2(
		(viewport_size.x - board_w) / 2.0,
		(viewport_size.y - board_h) / 2.0 - 80.0,  # leave room for HUD below
	)

func _start_new_game() -> void:
	score = 0
	alive = true
	apples_spawned = 0
	snake = Snake.new(Vector2i(GRID_SIZE.x / 2, GRID_SIZE.y / 2), 4, Snake.RIGHT)
	apple = Apple.new()
	_spawn_next_apple()
	game_over_panel.visible = false
	tick_timer.wait_time = TICK_START
	if not tick_timer.is_stopped():
		tick_timer.stop()
	tick_timer.start()
	_update_score()
	queue_redraw()

func _on_tick() -> void:
	if not alive:
		return
	var new_head: Vector2i = snake.step()

	# Wall collision
	if (new_head.x < 0 or new_head.x >= GRID_SIZE.x
			or new_head.y < 0 or new_head.y >= GRID_SIZE.y):
		_game_over()
		return

	# Self collision
	if snake.collides_with_self():
		_game_over()
		return

	# Apple
	if new_head == apple.position:
		score += GOLDEN_BONUS if apple.is_golden else 1
		snake.grow(1)
		_update_score()
		if not _spawn_next_apple():
			# Grid full — instant win, treat as game over.
			_game_over()
			return
		var new_wait: float = max(TICK_FLOOR, tick_timer.wait_time - TICK_DECREMENT)
		tick_timer.wait_time = new_wait

	queue_redraw()

func _spawn_next_apple() -> bool:
	apples_spawned += 1
	var golden: bool = apples_spawned % GOLDEN_EVERY == 0
	return apple.respawn(GRID_SIZE, snake.segments, null, golden)

func _game_over() -> void:
	alive = false
	tick_timer.stop()
	game_over_score.text = "Score: %d" % score
	game_over_panel.visible = true
	queue_redraw()

func _update_score() -> void:
	score_label.text = "Score: %d" % score

func _on_direction_pressed(dir: Vector2i) -> void:
	if alive:
		snake.set_heading(dir)

func _on_game_over_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch and event.pressed:
		_start_new_game()
	elif event is InputEventMouseButton and event.pressed:
		_start_new_game()

func _draw() -> void:
	# Background and board are drawn here (not as ColorRect children) so
	# they're guaranteed to render BEFORE the snake/apple cells. Sibling
	# ColorRects render after the parent's _draw() and would paint over.
	var viewport_size: Vector2 = get_viewport_rect().size
	draw_rect(Rect2(Vector2.ZERO, viewport_size), BG_COLOR, true)
	var board_size := Vector2(GRID_SIZE.x * CELL_PX, GRID_SIZE.y * CELL_PX)
	draw_rect(Rect2(board_origin, board_size), BOARD_COLOR, true)
	if snake == null:
		return
	# Snake: head a bit lighter than body.
	for i in snake.segments.size():
		var cell: Vector2i = snake.segments[i]
		var color := Color(0.55, 0.85, 0.45) if i == 0 else Color(0.30, 0.65, 0.30)
		_draw_cell(cell, color)
	# Apple
	if apple.is_golden:
		_draw_golden_apple(apple.position)
	else:
		_draw_cell(apple.position, Color(0.90, 0.30, 0.30))

func _draw_golden_apple(cell: Vector2i) -> void:
	var center := board_origin + Vector2(cell.x * CELL_PX, cell.y * CELL_PX) + Vector2(CELL_PX, CELL_PX) / 2.0
	# Layered glow: larger, fainter rings fade outward.
	for i in 3:
		var inflate: float = float(i + 1) * 6.0
		var size := Vector2(CELL_PX - 4 + inflate * 2, CELL_PX - 4 + inflate * 2)
		var glow_color := Color(1.0, 0.85, 0.25, 0.22 - i * 0.06)
		draw_rect(Rect2(center - size / 2.0, size), glow_color, true)
	_draw_cell(cell, Color(1.0, 0.84, 0.20))

func _draw_cell(cell: Vector2i, color: Color) -> void:
	var rect := Rect2(
		board_origin + Vector2(cell.x * CELL_PX, cell.y * CELL_PX) + Vector2(2, 2),
		Vector2(CELL_PX - 4, CELL_PX - 4),
	)
	draw_rect(rect, color, true)
