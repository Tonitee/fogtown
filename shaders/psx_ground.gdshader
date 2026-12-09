// PS1-style street surfaces (asphalt, sidewalk, kerb, dirt). The texture is
// repeated in world space from the X/Z position, so any slab of any size
// tiles seamlessly without UVs. Same vertex snapping as psx.gdshader.
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

uniform sampler2D albedo_texture : source_color, filter_nearest_mipmap, repeat_enable;
// Metres covered by one repeat of the texture (u across, v along).
uniform vec2 tile_size = vec2(4.0, 4.0);
// Shifts the pattern, in repeats (e.g. 0.5 centres a road texture on x = 0).
uniform vec2 offset = vec2(0.0);
// false: u follows world X, v follows Z (north-south). true: swapped (east-west).
uniform bool swap_axes = false;
uniform vec3 tint : source_color = vec3(1.0);
// Size of the vertex snapping grid in screen pixels (1 = PS1-style whole-pixel
// wobble). Bigger = chunkier.
uniform float snap_pixels = 1.0;

// Merged city chunks (scripts/world/static_batch.gd): each slab's tile_size
// and offset come on its vertices (CUSTOM0), tint and swap_axes in CUSTOM1.
uniform bool batched = false;

varying vec2 world_xz;
varying vec4 v_lay;      // tile_size, offset
varying vec4 v_tint;     // tint, swap_axes

void vertex() {
	world_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	v_lay = batched ? CUSTOM0 : vec4(tile_size, offset);
	v_tint = batched ? CUSTOM1 : vec4(tint, swap_axes ? 1.0 : 0.0);
	vec4 clip = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	// Same rules as psx.gdshader: no snapping in the shadow pass, and none for
	// vertices far off-screen or behind the camera.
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
	vec2 p = v_tint.a > 0.5 ? world_xz.yx : world_xz;
	ALBEDO = texture(albedo_texture, p / v_lay.xy + v_lay.zw).rgb * v_tint.rgb;
}
