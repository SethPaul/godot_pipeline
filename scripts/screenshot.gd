extends Node
## Headless screenshot helper. Loaded as an autoload (or referenced from a
## scene) when SCREENSHOT_PATH and SCREENSHOT_AFTER_FRAMES env vars are set.
##
## Workflow:
##   SCREENSHOT_PATH=/tmp/snap.png SCREENSHOT_AFTER_FRAMES=120 \
##     godot --headless --path . --quit-after 130
##
## After SCREENSHOT_AFTER_FRAMES rendered frames the script grabs the
## viewport texture, saves it to SCREENSHOT_PATH, and is done. The
## --quit-after value should be a few frames more than _AFTER_FRAMES to
## ensure save completes before shutdown.

var _frames_remaining: int = -1
var _path: String = ""

func _ready() -> void:
	_path = OS.get_environment("SCREENSHOT_PATH")
	if _path.is_empty():
		return
	var after_str: String = OS.get_environment("SCREENSHOT_AFTER_FRAMES")
	_frames_remaining = after_str.to_int() if after_str.is_valid_int() else 60
	print("[screenshot] capture in %d frames -> %s" % [_frames_remaining, _path])

func _process(_delta: float) -> void:
	if _frames_remaining < 0:
		return
	_frames_remaining -= 1
	if _frames_remaining > 0:
		return
	var img: Image = get_viewport().get_texture().get_image()
	var err: Error = img.save_png(_path)
	if err == OK:
		print("[screenshot] saved %dx%d to %s" % [img.get_width(), img.get_height(), _path])
	else:
		push_error("[screenshot] save_png failed: %d" % err)
	_frames_remaining = -1
