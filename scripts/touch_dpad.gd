extends Control
## Reusable on-screen D-pad. Four TouchScreenButton-equivalents arranged
## in a + shape; emits direction_pressed(Vector2i) when any is tapped.
##
## We use Buttons (not TouchScreenButton nodes) so a normal mouse click
## also fires for desktop debugging — saves us a parallel input path.

signal direction_pressed(direction: Vector2i)

@onready var up_btn: BaseButton = $Up
@onready var down_btn: BaseButton = $Down
@onready var left_btn: BaseButton = $Left
@onready var right_btn: BaseButton = $Right

func _ready() -> void:
	up_btn.pressed.connect(func(): direction_pressed.emit(Snake.UP))
	down_btn.pressed.connect(func(): direction_pressed.emit(Snake.DOWN))
	left_btn.pressed.connect(func(): direction_pressed.emit(Snake.LEFT))
	right_btn.pressed.connect(func(): direction_pressed.emit(Snake.RIGHT))
