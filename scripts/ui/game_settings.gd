class_name GameSettings
## Player settings from the pause menu, saved to user://settings.cfg
## (browser builds keep this in the page's local storage).

const PATH := "user://settings.cfg"

static var mouse_sensitivity := 1.0   # multiplier, 0.25 to 2.5
static var invert_y := false
static var volume := 0.8              # 0 to 1, master bus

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
	apply()


static func save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("input", "mouse_sensitivity", mouse_sensitivity)
	cfg.set_value("input", "invert_y", invert_y)
	cfg.set_value("audio", "volume", volume)
	cfg.save(PATH)


static func apply() -> void:
	AudioServer.set_bus_mute(0, volume <= 0.001)
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(volume, 0.001)))
