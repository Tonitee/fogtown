// PS1-style surface: flat colour, no specular, and vertices snapped to a
// coarse screen grid so geometry "wobbles" like late-90s hardware.
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

uniform vec3 albedo : source_color = vec3(0.6, 0.6, 0.6);
// Size of the vertex snapping grid in screen pixels (1 = PS1-style whole-pixel
// wobble). Bigger = chunkier.
uniform float snap_pixels = 1.0;
// Merged city chunks (scripts/world/static_batch.gd): each prop's colour
// comes on its vertices (CUSTOM0) instead of `albedo`.
uniform bool batched = false;
varying vec3 v_albedo;

void vertex() {
	v_albedo = batched ? CUSTOM0.rgb : albedo;
	vec4 clip = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	// Only snap for the camera. The sun's shadow pass uses an orthographic
	// projection that follows the camera, and snapping there made shadows jump
	// around (flicker) every time the view moved.
	if (!IN_SHADOW_PASS) {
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

void fragment() {
	ALBEDO = v_albedo;
}
