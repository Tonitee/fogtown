class_name SkyLight
## Daylight for the foggy city: a low, warm sun that casts soft shadows, a
## cool ambient fill so shadows stay blue-grey, an overcast sky with a hazy
## sun glow, and distance fog that eats everything past ~60 m.
## DayNight (day_night.gd) moves the sun and recolours all of it by the hour.

const SKY_SHADER := preload("res://shaders/sky.gdshader")

const FOG_COLOR := Color(0.5, 0.51, 0.53)
const FOG_DENSITY := 0.038
const SUN_COLOR := Color(1.0, 0.86, 0.68)
const SUN_ENERGY := 0.9
const SUN_ROTATION := Vector3(-34, 38, 0)  # degrees: afternoon sun, low in the sky


static func build(parent: Node) -> DirectionalLight3D:
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = SKY_SHADER
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_32

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.58, 0.66)
	env.ambient_light_energy = 0.9
	env.fog_enabled = true
	env.fog_light_color = FOG_COLOR
	env.fog_density = FOG_DENSITY
	env.fog_sun_scatter = 0.18      # fog glows warm when you look toward the sun
	env.fog_sky_affect = 0.75       # sky fades into the fog near the horizon
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	parent.add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = SUN_ROTATION
	sun.light_color = SUN_COLOR
	sun.light_energy = SUN_ENERGY
	sun.shadow_enabled = true
	sun.shadow_opacity = 0.75
	sun.shadow_blur = 1.5
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 40.0
	sun.shadow_bias = 0.06
	sun.shadow_normal_bias = 1.5
	parent.add_child(sun)
	# the sun, fog and sky then follow the clock (these constants are 16:00)
	parent.add_child(DayNight.new(env, sun, sky_mat))
	parent.add_child(StreetLights.new())
	return sun
