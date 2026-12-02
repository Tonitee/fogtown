// PS1-style surface for city props (plants, cars, buildings): nearest-filtered
// atlas, flat lambert lighting and the same screen-grid vertex snapping as
// psx.gdshader. The atlas alpha channel means one of two things:
//   cutout = true  -> alpha < 0.5 is a hole (leaf cards, weeds, railings)
//   cutout = false -> alpha < 0.5 marks "body colour" pixels that get `paint`
//                     (car paint, brick), so one texture serves many colours.
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

uniform sampler2D albedo_texture : source_color, filter_nearest, repeat_disable;
uniform bool cutout = false;
uniform vec3 paint : source_color = vec3(1.0);
// Whole-model multiplier, for small per-instance variety (e.g. foliage hue).
uniform vec3 tint : source_color = vec3(1.0);
// Lower = chunkier vertex snapping.
uniform float snap_resolution = 160.0;

void vertex() {
	vec4 clip = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	clip.xy = round(clip.xy / clip.w * snap_resolution) / snap_resolution * clip.w;
	POSITION = clip;
}

void fragment() {
	vec4 t = texture(albedo_texture, UV);
	vec3 c = t.rgb;
	if (cutout) {
		if (t.a < 0.5) {
			discard;
		}
	} else if (t.a < 0.5) {
		// Paint pixels are neutral grey (150/255 = 0.588; the Compatibility renderer
		// samples it unconverted), so dividing maps base grey to the paint colour.
		c = t.rgb / 0.588 * paint;
	}
	ALBEDO = c * tint;
}
