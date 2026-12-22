class_name GameSettings
## Player settings from the pause menu, saved to user://settings.cfg
## (browser builds keep this in the page's local storage).

const PATH := "user://settings.cfg"

static var mouse_sensitivity := 1.0   # multiplier, 0.25 to 2.5
static var invert_y := false
static var volume := 0.8              # 0 to 1, master bus
## On-foot movement style being compared (scripts/player.gd):
## 0 responsive, 1 planted, 2 fluid. F7 cycles it in game.
const MOVE_STYLES := ["A QUICK", "B PLANTED", "C FLUID"]
static var movement := 0
static var effects := 1.0             # 0 to 1, sound effects bus
static var ambience := 0.8            # 0 to 1, city background bus
static var speed_kmh := true          # speedometer in km/h (false: mph)
static var show_fps := false          # frames per second in the top corner
static var fullscreen := false        # whole screen instead of a window / browser tab
static var graphics_low := false      # GRAPHICS LOW: lighter drawing for phones and weak laptops (Graphics)
static var graphics_picked := false   # the player chose GRAPHICS himself; until then phones get LOW, the rest HIGH

static var _loaded := false
static var _fs_available := -1           # browser can go fullscreen: -1 not asked yet
static var _fullscreen_tried := false   # browser: the saved choice was applied on a click


static func load_settings() -> void:
	if _loaded:
		return
	_loaded = true
	var cfg := ConfigFile.new()
	if cfg.load(PATH) == OK:
		mouse_sensitivity = clampf(cfg.get_value("input", "mouse_sensitivity", 1.0), 0.25, 2.5)
		invert_y = cfg.get_value("input", "invert_y", false)
		volume = clampf(cfg.get_value("audio", "volume", 0.8), 0.0, 1.0)
		movement = clampi(cfg.get_value("input", "movement", 0), 0, 2)
		effects = clampf(cfg.get_value("audio", "effects", 1.0), 0.0, 1.0)
		ambience = clampf(cfg.get_value("audio", "ambience", 0.8), 0.0, 1.0)
		speed_kmh = cfg.get_value("hud", "speed_kmh", true)
		show_fps = cfg.get_value("hud", "show_fps", false)
		fullscreen = cfg.get_value("display", "fullscreen", false)
		# Older saves wrote graphics_low = false even when nobody had touched it,
		# so without graphics_picked only a true counts as a choice.
		graphics_low = cfg.get_value("display", "graphics_low", false)
		graphics_picked = cfg.get_value("display", "graphics_picked", graphics_low)
	if not graphics_picked:
		graphics_low = on_phone()
	apply()
	# A desktop window can go fullscreen right away. A browser only allows it
	# during a click or key press, so there start_fullscreen() does it on the
	# first click of the game.
	if not OS.has_feature("web"):
		start_fullscreen()


## A phone or tablet, in the browser or as an app (FOG_TOUCH=1 pretends, for tests).
static func on_phone() -> bool:
	return OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios") \
			or OS.get_environment("FOG_TOUCH") == "1"


static func save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("input", "mouse_sensitivity", mouse_sensitivity)
	cfg.set_value("input", "invert_y", invert_y)
	cfg.set_value("audio", "volume", volume)
	cfg.set_value("input", "movement", movement)
	cfg.set_value("audio", "effects", effects)
	cfg.set_value("audio", "ambience", ambience)
	cfg.set_value("hud", "speed_kmh", speed_kmh)
	cfg.set_value("hud", "show_fps", show_fps)
	cfg.set_value("display", "fullscreen", fullscreen)
	cfg.set_value("display", "graphics_low", graphics_low)
	cfg.set_value("display", "graphics_picked", graphics_picked)
	cfg.save(PATH)


static func apply() -> void:
	AudioServer.set_bus_mute(0, volume <= 0.001)
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(volume, 0.001)))
	Mixer.set_volume(Mixer.SFX, effects)
	Mixer.set_volume(Mixer.AMBIENCE, ambience)


## Puts the saved fullscreen choice into effect, once. Call it from inside a
## click, tap or key handler, because browsers refuse fullscreen otherwise.
static func start_fullscreen() -> void:
	if _fullscreen_tried:
		return
	_fullscreen_tried = true
	if fullscreen and fullscreen_available():
		set_fullscreen(true)


## False on browsers that cannot fill the screen (iPhone Safari).
static func fullscreen_available() -> bool:
	if not OS.has_feature("web"):
		return true
	if _fs_available < 0:
		var ok = JavaScriptBridge.eval("(document.fullscreenEnabled || document.webkitFullscreenEnabled) ? 1 : 0", true)
		_fs_available = 1 if typeof(ok) in [TYPE_INT, TYPE_FLOAT] and int(ok) == 1 else 0
	return _fs_available == 1


static func is_fullscreen() -> bool:
	var m := DisplayServer.window_get_mode()
	return m == DisplayServer.WINDOW_MODE_FULLSCREEN or m == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN


## Switches the screen mode. In a browser this must run inside a click or key
## handler. While fullscreen in Chrome and Edge, Esc is kept for the game
## (it pauses instead of leaving fullscreen); holding Esc still leaves.
static func set_fullscreen(on: bool) -> void:
	if on == is_fullscreen():
		return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if on else DisplayServer.WINDOW_MODE_WINDOWED)
	if OS.has_feature("web"):
		JavaScriptBridge.eval("""
			if (navigator.keyboard && navigator.keyboard.lock) {
				if (%s) { navigator.keyboard.lock(['Escape']).catch(function () {}); }
				else { navigator.keyboard.unlock(); }
			}""" % ("true" if on else "false"), true)


## A speed in metres per second as the number and unit the speedometer shows.
static func speed_text(mps: float) -> Array:
	if speed_kmh:
		return ["%d" % roundi(absf(mps) * 3.6), "KM/H"]
	return ["%d" % roundi(absf(mps) * 2.237), "MPH"]
