// psx_env for landmarks (the power station chimney): same look, but with its
// own thinner fog so its silhouette still reads through the haze from across
// the district, where the scene fog would have swallowed it whole.
shader_type spatial;
render_mode diffuse_lambert, specular_disabled, fog_disabled;

uniform sampler2D albedo_texture : source_color, filter_nearest, repeat_disable;
uniform vec3 paint : source_color = vec3(1.0);
uniform vec3 tint : source_color = vec3(1.0);
uniform float snap_pixels = 1.0;
// The scene fog colour of the moment (scripts/world/day_night.gd).
global uniform vec4 world_fog;
// Scene fog is 0.038; this keeps the chimney a faint shape out to ~150 m.
uniform float fog_density = 0.012;
// Never quite let the shape disappear into the haze.
uniform float max_fog = 0.88;

void vertex() {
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
	vec4 t = texture(albedo_texture, UV);
	vec3 c = t.rgb;
	if (t.a < 0.5) {
		c = t.rgb / 0.588 * paint;
	}
	// Own fog (the Compatibility renderer has no FOG output): fade the lit
	// colour out and add the fog colour back as emission.
	float f = min(1.0 - exp(-fog_density * length(VERTEX)), max_fog);
	ALBEDO = c * tint * (1.0 - f);
	EMISSION = world_fog.rgb * f;
}
