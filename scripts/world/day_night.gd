class_name DayNight
extends Node
## Day and night on the WorldClock: moves the sun (the moon after dark) and
## blends sun, ambient, fog and sky colours between hand-picked moments of the
## day. Also sets the shader globals the night needs:
##   night_glow   0 by day .. 1 at night (lit windows, street lamps)
##   window_share share of ordinary windows with a light on
##   world_fog    the fog colour now (water reflections, the chimney's own fog)
## Every colour below is a first guess for review: moody and foggy all day,
## a warm dawn and dusk, and a dark blue night that still reads on screen.

## hour, sun/moon colour, its energy, ambient colour, ambient energy,
## fog colour, fog density, sky zenith, sky horizon, sun glow in the sky, night
const KEYS := [
	[0.0,  Color(0.55, 0.65, 0.9),  0.3,  Color(0.26, 0.31, 0.46), 0.72, Color(0.07, 0.085, 0.12), 0.042, Color(0.03, 0.04, 0.07), Color(0.08, 0.095, 0.13), Color(0.5, 0.6, 0.8),   1.0],
	[4.5,  Color(0.55, 0.65, 0.9),  0.3,  Color(0.26, 0.31, 0.46), 0.72, Color(0.07, 0.085, 0.12), 0.042, Color(0.03, 0.04, 0.07), Color(0.08, 0.095, 0.13), Color(0.5, 0.6, 0.8),   1.0],
	[5.5,  Color(0.6, 0.66, 0.85),  0.1,  Color(0.32, 0.34, 0.46), 0.6,  Color(0.2, 0.21, 0.27),   0.045, Color(0.12, 0.13, 0.2),  Color(0.25, 0.24, 0.28),  Color(0.6, 0.5, 0.5),   0.85],
	[6.5,  Color(1.0, 0.66, 0.5),   0.45, Color(0.5, 0.48, 0.56),  0.75, Color(0.48, 0.42, 0.42),  0.044, Color(0.3, 0.33, 0.42),  Color(0.6, 0.5, 0.46),    Color(1.0, 0.62, 0.42), 0.2],
	[8.0,  Color(1.0, 0.86, 0.7),   0.8,  Color(0.55, 0.58, 0.66), 0.85, Color(0.5, 0.51, 0.53),   0.04,  Color(0.38, 0.43, 0.5),  Color(0.52, 0.53, 0.54),  Color(0.95, 0.82, 0.6), 0.0],
	[12.0, Color(1.0, 0.95, 0.86),  1.0,  Color(0.58, 0.6, 0.66),  0.95, Color(0.54, 0.55, 0.56),  0.034, Color(0.42, 0.47, 0.54), Color(0.56, 0.57, 0.58),  Color(0.95, 0.9, 0.8),  0.0],
	[16.0, Color(1.0, 0.86, 0.68),  0.9,  Color(0.55, 0.58, 0.66), 0.9,  Color(0.5, 0.51, 0.53),   0.038, Color(0.38, 0.43, 0.5),  Color(0.52, 0.53, 0.54),  Color(0.95, 0.82, 0.6), 0.0],
	[18.0, Color(1.0, 0.72, 0.45),  0.8,  Color(0.55, 0.5, 0.52),  0.8,  Color(0.56, 0.48, 0.42),  0.038, Color(0.36, 0.38, 0.46), Color(0.66, 0.52, 0.42),  Color(1.0, 0.6, 0.32),  0.05],
	[19.0, Color(0.95, 0.48, 0.32), 0.35, Color(0.44, 0.37, 0.42), 0.72, Color(0.4, 0.29, 0.26),   0.04,  Color(0.16, 0.17, 0.28), Color(0.42, 0.28, 0.27),  Color(0.9, 0.42, 0.25), 0.5],
	[20.0, Color(0.6, 0.7, 0.95),   0.14, Color(0.27, 0.31, 0.45), 0.7,  Color(0.12, 0.14, 0.2),   0.042, Color(0.06, 0.07, 0.13), Color(0.15, 0.16, 0.22),  Color(0.5, 0.55, 0.75), 0.9],
	[21.5, Color(0.55, 0.65, 0.9),  0.3,  Color(0.26, 0.31, 0.46), 0.72, Color(0.07, 0.085, 0.12), 0.042, Color(0.03, 0.04, 0.07), Color(0.08, 0.095, 0.13), Color(0.5, 0.6, 0.8),   1.0],
	[24.0, Color(0.55, 0.65, 0.9),  0.3,  Color(0.26, 0.31, 0.46), 0.72, Color(0.07, 0.085, 0.12), 0.042, Color(0.03, 0.04, 0.07), Color(0.08, 0.095, 0.13), Color(0.5, 0.6, 0.8),   1.0],
]
const SUNRISE := 6.0
const SUNSET := 19.0
## Highest the sun gets (degrees), and the moon.
const SUN_TOP := 50.0
const MOON_TOP := 40.0
## Shadows never come from lower than this (long sliver shadows swim).
const SHADOW_MIN_ELEVATION := 9.0
## How much of the ambient light goes when a raid's power is cut around you.
const BLACKOUT_DIM := 0.8

## How dark it is right now (0 day .. 1 night), the same value as night_glow.
static var night := 0.0
## The player is indoors: no sun/moon shadow pass (player.gd sets it).
static var indoors := false

var env: Environment
var sun: DirectionalLight3D
var sky_mat: ShaderMaterial


func _init(environment: Environment, light: DirectionalLight3D, sky: ShaderMaterial) -> void:
	env = environment
	sun = light
	sky_mat = sky


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS   # pausing must not freeze a half-updated sky
	apply(WorldClock.hour())


func _process(_delta: float) -> void:
	apply(WorldClock.hour())


## Night amount (0..1) at hour h, for anyone else who wants it.
static func night_at(h: float) -> float:
	return _sample(h)[10]


func apply(h: float) -> void:
	var k := _sample(h)
	# the sun from SUNRISE to SUNSET, the moon the rest of the night; each
	# fades out at the horizon so the swap is never seen
	var elev: float
	var yaw: float
	if h >= SUNRISE and h < SUNSET:
		var t := (h - SUNRISE) / (SUNSET - SUNRISE)
		elev = sin(PI * t) * SUN_TOP
		yaw = 150.0 - t * 145.0          # 16:00 lands near the old fixed sun (38 degrees)
	else:
		var t := fposmod(h - SUNSET, 24.0) / (24.0 - SUNSET + SUNRISE)
		elev = sin(PI * t) * MOON_TOP
		yaw = 120.0 - t * 110.0
	sun.rotation_degrees = Vector3(-maxf(elev, SHADOW_MIN_ELEVATION), yaw, 0.0)
	sun.light_color = k[1]
	sun.light_energy = k[2] * smoothstep(0.0, 7.0, elev)
	sun.shadow_enabled = not indoors and Graphics.shadows()   # GRAPHICS LOW: none
	env.ambient_light_color = k[3]
	env.ambient_light_energy = k[4] * (1.0 - BLACKOUT_DIM * Hideout.blackout)
	env.fog_light_color = k[5]
	env.fog_density = k[6]
	sky_mat.set_shader_parameter("zenith", k[7])
	sky_mat.set_shader_parameter("horizon", k[8])
	sky_mat.set_shader_parameter("glow", k[9])
	night = k[10]
	RenderingServer.global_shader_parameter_set("night_glow", night)
	RenderingServer.global_shader_parameter_set("world_fog", k[5])
	# most homes lit in the evening, a few night owls after 1 AM
	var late := fposmod(h - 18.0, 24.0)   # hours since 18:00
	var share := 0.55 if late < 6.0 else lerpf(0.55, 0.18, clampf((late - 6.0) / 3.0, 0.0, 1.0))
	if late > 10.5:
		share = lerpf(0.18, 0.4, clampf((late - 10.5) / 1.0, 0.0, 1.0))   # early risers
	RenderingServer.global_shader_parameter_set("window_share", share)


## Blends the KEYS rows either side of hour h.
static func _sample(h: float) -> Array:
	h = fposmod(h, 24.0)
	for i in range(KEYS.size() - 1):
		var a: Array = KEYS[i]
		var b: Array = KEYS[i + 1]
		if h >= a[0] and h <= b[0]:
			var t := smoothstep(0.0, 1.0, (h - a[0]) / maxf(b[0] - a[0], 0.001))
			var out := [h]
			for j in range(1, a.size()):
				if a[j] is Color:
					out.append((a[j] as Color).lerp(b[j], t))
				else:
					out.append(lerpf(a[j], b[j], t))
			return out
	return KEYS[0]
