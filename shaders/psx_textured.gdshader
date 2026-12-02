// PS1-style textured surface for characters and props: nearest-neighbour
// texture, flat lambert lighting, and the same screen-grid vertex snapping
// as psx.gdshader. Works on skinned meshes (skinning runs before vertex()).
shader_type spatial;
render_mode diffuse_lambert, specular_disabled, cull_disabled;

uniform sampler2D albedo_texture : source_color, filter_nearest, repeat_disable;
uniform vec3 tint : source_color = vec3(1.0);
// Hit flash: rgb = colour, a = strength (0 = off). Set per character.
uniform vec4 flash = vec4(1.0, 1.0, 1.0, 0.0);
// Lower = chunkier vertex snapping.
uniform float snap_resolution = 160.0;

void vertex() {
	vec4 clip = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	clip.xy = round(clip.xy / clip.w * snap_resolution) / snap_resolution * clip.w;
	POSITION = clip;
}

void fragment() {
	vec3 base = texture(albedo_texture, UV).rgb * tint;
	ALBEDO = mix(base, flash.rgb, flash.a);
	EMISSION = flash.rgb * flash.a * 0.8;
}
