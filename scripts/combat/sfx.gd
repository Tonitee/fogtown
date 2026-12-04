class_name Sfx
## Sound effects. Most are real recordings (res://audio/sfx, cut from CC0
## Freesound uploads by tools/audio/build_sounds.py, credits in
## audio/CREDITS.md), several takes each, one picked at random per play so a
## repeated sound never comes out identical. The few without recordings yet
## (spirit wails, the looping engine and tyre squeal, the bike's freewheel
## tick, menu clicks) are still synthesised here at runtime.

const RATE := 11025

static var _cache := {}


static func play(parent: Node, sound: String, pos: Variant = null, volume_db := 0.0, pitch_jitter := 0.08) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var player: Node
	if pos is Vector3:
		var p3 := AudioStreamPlayer3D.new()
		p3.unit_size = 10.0
		p3.max_distance = 80.0
		p3.volume_db = volume_db
		p3.pitch_scale = 1.0 + randf_range(-pitch_jitter, pitch_jitter)
		p3.stream = stream(sound)
		player = p3
	else:
		var p2 := AudioStreamPlayer.new()
		p2.volume_db = volume_db
		p2.pitch_scale = 1.0 + randf_range(-pitch_jitter, pitch_jitter)
		p2.stream = stream(sound)
		player = p2
	parent.get_tree().current_scene.add_child(player)
	if pos is Vector3:
		(player as Node3D).global_position = pos
	player.finished.connect(player.queue_free)
	player.play()


## Sounds that loop seamlessly (the car's engine and tyre squeal).
const LOOPS := ["engine", "skid"]


static func stream(sound: String) -> AudioStream:
	var takes: int = SoundBank.TAKES.get(sound, 0)
	if takes > 0:
		var key := "%s_%d" % [sound, randi() % takes]
		if not _cache.has(key):
			_cache[key] = load("res://audio/sfx/%s.ogg" % key)
		return _cache[key]
	if not _cache.has(sound):
		var wav := _make(_samples(sound))
		if sound in LOOPS:
			wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
			wav.loop_begin = 0
			wav.loop_end = wav.data.size() / 2
		_cache[sound] = wav
	return _cache[sound]


static func _make(samples: PackedFloat32Array) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(clamp(samples[i], -1.0, 1.0) * 32000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.stereo = false
	wav.data = data
	return wav


static func _samples(sound: String) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(sound)
	match sound:
		"pistol":
			return _shot(rng, 0.22, 0.55, 140.0, 0.9)
		"shotgun":
			return _shot(rng, 0.45, 0.35, 85.0, 1.0)
		"smg":
			return _shot(rng, 0.12, 0.5, 160.0, 0.7)
		"sniper":
			return _concat([_shot(rng, 0.6, 0.65, 70.0, 1.0)])
		"bolt":
			return _concat([_click(rng, 0.04), _silence(0.12), _tone(260.0, 0.03, 0.2, false), _click(rng, 0.05)])
		"punch":
			return _shot(rng, 0.1, 0.08, 75.0, 0.9)
		"whiff":
			return _whoosh(rng, 0.14)
		"bandage":
			return _concat([_click(rng, 0.03), _whoosh(rng, 0.2)])
		"enemy_gun":
			return _shot(rng, 0.25, 0.3, 110.0, 0.8)
		"hit":
			return _tone(1500.0, 0.05, 0.5, true)
		"headshot":
			return _concat([_tone(1900.0, 0.04, 0.5, true), _tone(2500.0, 0.05, 0.45, true)])
		"kill":
			return _concat([_tone(900.0, 0.06, 0.5, true), _tone(600.0, 0.12, 0.5, true)])
		"click":
			return _click(rng, 0.03)
		"reload":
			return _concat([_click(rng, 0.03), _silence(0.18), _click(rng, 0.05)])
		"mag_out":
			return _concat([_click(rng, 0.03), _silence(0.02), _tone(180.0, 0.04, 0.25, false)])
		"mag_in":
			return _concat([_click(rng, 0.02), _click(rng, 0.05)])
		"rack":
			return _concat([_click(rng, 0.04), _silence(0.07), _click(rng, 0.06)])
		"shell":
			return _concat([_tone(320.0, 0.02, 0.2, false), _click(rng, 0.04)])
		"pump":
			return _concat([_shot(rng, 0.08, 0.2, 90.0, 0.5), _silence(0.1), _shot(rng, 0.08, 0.25, 110.0, 0.6)])
		"swap":
			return _click(rng, 0.05)
		"hurt":
			return _shot(rng, 0.18, 0.12, 60.0, 0.9)
		"pickup":
			return _concat([_tone(700.0, 0.05, 0.4, false), _tone(1050.0, 0.08, 0.4, false)])
		"cash":
			return _concat([_click(rng, 0.02), _tone(1320.0, 0.04, 0.3, false), _tone(1760.0, 0.09, 0.3, false)])
		"register":
			return _concat([_click(rng, 0.04), _silence(0.05), _tone(2100.0, 0.25, 0.35, false)])
		"bite":
			return _concat([_click(rng, 0.03), _silence(0.03), _click(rng, 0.04)])
		"sip":
			return _whoosh(rng, 0.25)
		"drop":
			return _concat([_click(rng, 0.03), _silence(0.06), _click(rng, 0.02)])
		"wail":
			return _wail(rng, 0.9)
		"ghost_hit":
			return _whoosh(rng, 0.35)
		"ghost_phase":
			return _whoosh(rng, 0.5)
		"engine":
			return _engine(rng)
		"skid":
			return _skid(rng)
		"car_door":
			return _concat([_click(rng, 0.02), _shot(rng, 0.14, 0.15, 70.0, 0.7)])
		"door_open":
			return _concat([_click(rng, 0.02), _silence(0.03), _tone(240.0, 0.05, 0.15, false)])
		"car_start":
			return _concat([_starter(rng, 0.5), _shot(rng, 0.2, 0.1, 50.0, 0.6)])
		"crash":
			return _concat([_shot(rng, 0.35, 0.6, 60.0, 1.0), _click(rng, 0.05), _click(rng, 0.04)])
		"crank_fail":     # starter turns over and over, the engine never catches
			return _concat([_starter(rng, 0.45), _silence(0.08), _starter(rng, 0.45), _click(rng, 0.03)])
		"engine_die":     # cough, cough, silence
			return _concat([_shot(rng, 0.12, 0.2, 45.0, 0.6), _silence(0.12), _shot(rng, 0.1, 0.15, 40.0, 0.45),
					_silence(0.2), _shot(rng, 0.25, 0.1, 35.0, 0.35)])
		"fuel":           # nozzle clunk, then gas glugging into the tank
			return _concat([_click(rng, 0.03), _glug(rng, 1.3), _click(rng, 0.03)])
		"explosion":      # bang, then a long low rumble
			return _concat([_shot(rng, 1.4, 0.55, 38.0, 1.5), _shot(rng, 0.6, 0.12, 30.0, 0.5)])
		"bell":           # thumb bell on the handlebar: two bright dings
			return _concat([_bell(1900.0, 0.35), _bell(1900.0, 0.5)])
		"bike_lock":      # dock jaw letting go / snapping shut
			return _concat([_click(rng, 0.02), _silence(0.04), _tone(520.0, 0.04, 0.2, true), _click(rng, 0.03)])
		"kickstand":
			return _concat([_click(rng, 0.02), _tone(900.0, 0.03, 0.12, false)])
		"metal_hit":
			return _concat([_click(rng, 0.02), _tone(1450.0, 0.09, 0.25, false)])
		"horn":           # two short toots, old two-note car horn
			return _concat([_horn(0.18), _silence(0.08), _horn(0.32)])
	return _silence(0.05)


## A struck bell: a bright partial and an inharmonic one, ringing down.
static func _bell(hz: float, length: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var n := int(length * RATE)
	out.resize(n)
	for i in n:
		var t := float(i) / RATE
		var env := exp(-t * 9.0) * minf(1.0, t * 400.0)
		out[i] = (sin(TAU * hz * t) * 0.6 + sin(TAU * hz * 2.4 * t) * 0.25 * exp(-t * 14.0)) * env * 0.35
	return out


## Liquid pouring: low noise with a bubbly wobble.
static func _glug(rng: RandomNumberGenerator, length: float) -> PackedFloat32Array:
	var n := int(RATE * length)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		lp += (rng.randf_range(-1.0, 1.0) - lp) * 0.08
		var bub := 0.55 + 0.45 * sin(TAU * 7.0 * t + sin(TAU * 1.3 * t) * 2.0)
		out[i] = (lp * 2.2 * bub + sin(TAU * (180.0 + 60.0 * bub) * t) * 0.05) * minf(1.0, t * 8.0) * minf(1.0, (length - t) * 8.0)
	return out


static func _shot(rng: RandomNumberGenerator, length: float, brightness: float, thump_hz: float, vol: float) -> PackedFloat32Array:
	var n := int(RATE * length)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		var env := exp(-t * 14.0 / length * 0.35)
		lp += (rng.randf_range(-1.0, 1.0) - lp) * brightness * exp(-t * 6.0)
		var thump := sin(TAU * thump_hz * t * (1.0 - t)) * exp(-t * 22.0)
		out[i] = (lp * 1.6 * env + thump * 0.8) * vol
	return out


static func _tone(hz: float, length: float, vol: float, square: bool) -> PackedFloat32Array:
	var n := int(RATE * length)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / RATE
		var s := sin(TAU * hz * t)
		if square:
			s = signf(s) * 0.6
		out[i] = s * vol * (1.0 - t / length)
	return out


static func _click(rng: RandomNumberGenerator, length: float) -> PackedFloat32Array:
	var n := int(RATE * length)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / RATE
		out[i] = rng.randf_range(-1.0, 1.0) * exp(-t * 120.0) * 0.7
	return out


static func _wail(rng: RandomNumberGenerator, length: float) -> PackedFloat32Array:
	var n := int(RATE * length)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	for i in n:
		var t := float(i) / RATE
		var hz := 420.0 + 180.0 * sin(t * 3.0) + 25.0 * sin(t * 40.0)
		phase += TAU * hz / RATE
		var env := sin(PI * t / length)
		out[i] = (sin(phase) * 0.35 + sin(phase * 1.5) * 0.15 + rng.randf_range(-0.08, 0.08)) * env
	return out


static func _whoosh(rng: RandomNumberGenerator, length: float) -> PackedFloat32Array:
	var n := int(RATE * length)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		var env := sin(PI * t / length)
		lp += (rng.randf_range(-1.0, 1.0) - lp) * (0.05 + 0.25 * env)
		out[i] = lp * 2.2 * env
	return out


## Idling straight-six: a low pulse train with a little rasp, 0.5 s long
## and a whole number of cycles at every component so the loop has no seam.
## Played back faster or slower (pitch_scale) for the revs.
static func _engine(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var n := RATE / 2
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		var phase := fmod(t * 60.0, 1.0)              # 60 Hz firing pulses
		var pulse := exp(-phase * 7.0) * 2.0 - 0.45
		var hum := sin(TAU * 30.0 * t) * 0.5 + sin(TAU * 120.0 * t) * 0.15
		lp += (rng.randf_range(-1.0, 1.0) - lp) * 0.3
		out[i] = (pulse * 0.32 + hum * 0.35 + lp * 0.12 * (0.5 + pulse * 0.5)) * 0.8
	return out


static func _skid(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var n := RATE / 2
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		lp += (rng.randf_range(-1.0, 1.0) - lp) * 0.6
		out[i] = (lp * 0.4 + sin(TAU * 880.0 * t) * 0.12 + sin(TAU * 1320.0 * t) * 0.06) * 0.8
	return out


## Starter motor whirring before the engine catches.
static func _starter(rng: RandomNumberGenerator, length: float) -> PackedFloat32Array:
	var n := int(RATE * length)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / RATE
		var wob := 0.6 + 0.4 * sin(TAU * 9.0 * t)
		out[i] = (signf(sin(TAU * 95.0 * t)) * 0.25 + rng.randf_range(-0.15, 0.15)) * wob * 0.7
	return out


## Car horn: two detuned notes a third apart, squared off, steady (no decay).
static func _horn(length: float) -> PackedFloat32Array:
	var n := int(RATE * length)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / RATE
		var s := signf(sin(TAU * 392.0 * t)) + signf(sin(TAU * 494.0 * t))
		var env := minf(1.0, t / 0.01) * minf(1.0, (length - t) / 0.02)
		out[i] = s * 0.16 * env
	return out


static func _silence(length: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(int(RATE * length))
	return out


static func _concat(parts: Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for p in parts:
		out.append_array(p)
	return out
