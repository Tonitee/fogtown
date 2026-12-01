// PS1-style surface: flat colour, no specular, and vertices snapped to a
// coarse screen grid so geometry "wobbles" like late-90s hardware.
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

uniform vec3 albedo : source_color = vec3(0.6, 0.6, 0.6);
// Lower = chunkier vertex snapping.
uniform float snap_resolution = 160.0;

void vertex() {
	vec4 clip = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	clip.xy = round(clip.xy / clip.w * snap_resolution) / snap_resolution * clip.w;
	POSITION = clip;
}

void fragment() {
	ALBEDO = albedo;
}
