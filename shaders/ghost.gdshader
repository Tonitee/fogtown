// Paranormal enemies: glowing, unlit-ish surface with screen-door
// (dithered) transparency, the way late-90s consoles faked see-through
// things without real alpha blending. Same vertex snapping as psx.gdshader.
shader_type spatial;
render_mode unshaded, cull_disabled;

uniform vec3 albedo : source_color = vec3(0.55, 0.75, 0.8);
uniform vec3 glow : source_color = vec3(0.2, 0.45, 0.5);
// 0 = invisible, 1 = solid.
uniform float opacity = 1.0;
uniform vec4 flash = vec4(1.0, 1.0, 1.0, 0.0);
// Vertex snapping grid in screen pixels, as in psx.gdshader.
uniform float snap_pixels = 1.0;

void vertex() {
	vec4 clip = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	if (!IN_SHADOW_PASS) {  // camera only, never the shadow pass
		vec2 ndc = clip.xy / clip.w;
		// Skip vertices far off-screen or behind the camera: snapping those
		// warps big polygons and makes their lighting pop.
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
	// Slow vertical shimmer so the body never looks fully solid.
	float shimmer = 0.85 + 0.15 * sin(FRAGCOORD.y * 0.35 + TIME * 6.0);
	float a = opacity * shimmer;
	if (a < bayer4(FRAGCOORD.xy)) {
		discard;
	}
	vec3 col = albedo * 0.6 + glow * (0.7 + 0.3 * sin(TIME * 3.0));
	ALBEDO = mix(col, flash.rgb, flash.a);
}
