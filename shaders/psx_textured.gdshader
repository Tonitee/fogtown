// PS1-style textured surface for characters and props: nearest-neighbour
// texture, flat lambert lighting, and the same screen-grid vertex snapping
// as psx.gdshader. Works on skinned meshes (skinning runs before vertex()).
shader_type spatial;
render_mode diffuse_lambert, specular_disabled, cull_disabled;

uniform sampler2D albedo_texture : source_color, filter_nearest, repeat_disable;
uniform vec3 tint : source_color = vec3(1.0);
// Hit flash: rgb = colour, a = strength (0 = off). Set per character.
uniform vec4 flash = vec4(1.0, 1.0, 1.0, 0.0);
// Size of the vertex snapping grid in screen pixels (1 = PS1-style whole-pixel
// wobble). Bigger = chunkier.
uniform float snap_pixels = 1.0;
// Merged city chunks (scripts/world/static_batch.gd): each prop's tint
// comes on its vertices (CUSTOM0) instead of `tint`.
uniform bool batched = false;
varying vec3 v_tint;

void vertex() {
	v_tint = batched ? CUSTOM0.rgb : tint;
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
	vec3 base = texture(albedo_texture, UV).rgb * v_tint;
	ALBEDO = mix(base, flash.rgb, flash.a);
	EMISSION = flash.rgb * flash.a * 0.8;
}
