class_name GameSettings
## Player settings from the pause menu, saved to user://settings.cfg
## (browser builds keep this in the page's local storage).

const PATH := "user://settings.cfg"

static var mouse_sensitivity := 1.0   # multiplier, 0.25 to 2.5
static var invert_y := false
static var volume := 0.8              # 0 to 1, master bus
## On-foot movement style being compared (scripts/player.gd):
## 0 responsive, 1 planted, 2 fluid. F7 cycles it in game.
const MOVE_STYLES := ["A RESPONSIVE", "B PLANTED", "C FLUID"]
static var movement := 0
static var effects := 1.0             # 0 to 1, sound effects bus
static var ambience := 0.8            # 0 to 1, city background bus
static var speed_kmh := true          # speedometer in km/h (false: mph)
static var show_fps := false          # frames per second in the top corner

static var _loaded := false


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
	apply()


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
	cfg.save(PATH)


static func apply() -> void:
	AudioServer.set_bus_mute(0, volume <= 0.001)
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(volume, 0.001)))
	Mixer.set_volume(Mixer.SFX, effects)
	Mixer.set_volume(Mixer.AMBIENCE, ambience)


## A speed in metres per second as the number and unit the speedometer shows.
static func speed_text(mps: float) -> Array:
	if speed_kmh:
		return ["%d" % roundi(absf(mps) * 3.6), "KM/H"]
	return ["%d" % roundi(absf(mps) * 2.237), "MPH"]
