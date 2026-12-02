// Textured version of ghost.gdshader for the yurei: atlas colours plus a
// cold glow, screen-door (dithered) transparency, and a hem that dissolves
// into nothing below `fade_high` (she has no feet). Same vertex snapping as
// psx.gdshader.
shader_type spatial;
render_mode unshaded, cull_disabled;

uniform sampler2D albedo_texture : source_color, filter_nearest;
uniform vec3 glow : source_color = vec3(0.10, 0.18, 0.22);
// 0 = invisible, 1 = solid.
uniform float opacity = 1.0;
uniform vec4 flash = vec4(1.0, 1.0, 1.0, 0.0);
// Local mesh height (m) where the dither fade starts and ends.
uniform float fade_low = -10.0;
uniform float fade_high = -9.0;
// How much the slow vertical shimmer eats into opacity.
uniform float shimmer = 0.15;
// Vertex snapping grid in screen pixels, as in psx.gdshader.
uniform float snap_pixels = 1.0;

varying float height;

void vertex() {
	height = VERTEX.y;
	vec4 clip = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	if (!IN_SHADOW_PASS) {  // camera only, never the shadow pass
		vec2 ndc = clip.xy / clip.w;
		if (clip.w > 0.0 && max(abs(ndc.x), abs(ndc.y)) < 1.5) {
			vec2 grid = VIEWPORT_SIZE * 0.5 / snap_pixels;
			clip.xy = round(ndc * grid) / grid * clip.w;
		}
	}
	POSITION = clip;
}

float bayer4(vec2 p) {
	ivec2 i = ivec2(mod(p, 4.0));
	int idx = i.x + i.y * 4;
	const float m[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0,
		3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
	return (m[idx] + 0.5) / 16.0;
}

void fragment() {
	float s = 1.0 - shimmer + shimmer * sin(FRAGCOORD.y * 0.35 + TIME * 6.0);
	float a = opacity * s * smoothstep(fade_low, fade_high, height);
	if (a < bayer4(FRAGCOORD.xy)) {
		discard;
	}
	vec3 tex = texture(albedo_texture, UV).rgb;
	vec3 col = tex * 0.9 + glow * (0.7 + 0.3 * sin(TIME * 3.0));
	ALBEDO = mix(col, flash.rgb, flash.a);
}
