// PS1-style river water for the harbor: the water texture tiled in world
// space twice, at two scales drifting at different speeds downstream, so the
// repeat never lines up. Toward the horizon it picks up the overcast sky
// (a cheap fresnel), and the surface bobs a few centimetres. Same vertex
// snapping rules as the other PS1 shaders (see rendering-flicker notes).
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

uniform sampler2D albedo_texture : source_color, filter_nearest_mipmap, repeat_enable;
// Metres covered by one repeat of the texture (two layers).
uniform float tile_a = 8.0;
uniform float tile_b = 13.0;
// Drift in metres per second for each layer (x east, y = z south).
uniform vec2 flow_a = vec2(-0.35, 0.12);
uniform vec2 flow_b = vec2(-0.18, 0.28);
// The scene fog colour of the moment (scripts/world/day_night.gd).
global uniform vec4 world_fog;
uniform float sky_amount = 0.3;
uniform float bob = 0.05;
uniform float darkness = 0.8;
uniform float snap_pixels = 1.0;

varying vec2 world_xz;

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_xz = w.xz;
	VERTEX.y += sin(w.x * 0.35 + TIME * 0.9) * bob + sin(w.z * 0.27 + TIME * 0.7) * bob;
	vec4 clip = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	if (!IN_SHADOW_PASS) {
		vec2 ndc = clip.xy / clip.w;
		if (clip.w > 0.0 && max(abs(ndc.x), abs(ndc.y)) < 1.5) {
			vec2 grid = VIEWPORT_SIZE * 0.5 / snap_pixels;
			clip.xy = round(ndc * grid) / grid * clip.w;
		}
	}
	POSITION = clip;
}

void fragment() {
	vec3 a = texture(albedo_texture, (world_xz - flow_a * TIME) / tile_a).rgb;
	vec3 b = texture(albedo_texture, (world_xz.yx * vec2(1.0, -1.0) - flow_b * TIME) / tile_b + vec2(0.37, 0.11)).rgb;
	vec3 c = mix(a, b, 0.4);
	// a touch darker and punchier than the raw texture, so the ripples still
	// read through the scene fog
	c = max((c - 0.18) * 1.35 + 0.18, vec3(0.0)) * darkness;
	// glancing angles reflect the grey sky
	float f = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 5.0) * sky_amount;
	ALBEDO = mix(c, world_fog.rgb, f);
}
