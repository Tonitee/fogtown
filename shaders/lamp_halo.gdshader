// Night glow round a car lamp: a camera-facing disc added onto the scene in
// a few hard rings (no smooth bloom, to stay with the PS1 look). It shows
// only from the side the lamp faces (the node's +Z) and fades into the fog.
shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

uniform vec3 color : source_color = vec3(1.0);
uniform float strength = 1.0;

varying float fade;

void vertex() {
	vec3 centre = MODEL_MATRIX[3].xyz;
	vec3 to_cam = CAMERA_POSITION_WORLD - centre;
	float dist = length(to_cam);
	float facing = clamp(dot(normalize(MODEL_MATRIX[2].xyz), to_cam / max(dist, 0.001)), 0.0, 1.0);
	fade = smoothstep(0.0, 0.5, facing) * (1.0 - smoothstep(25.0, 70.0, dist));
	// billboard: keep the quad's size, turn it to face the camera
	float sx = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * sx, INV_VIEW_MATRIX[1] * sx, INV_VIEW_MATRIX[2] * sx, MODEL_MATRIX[3]);
}

void fragment() {
	float d = length(UV - 0.5) * 2.0;
	float a = clamp(1.0 - d, 0.0, 1.0);
	a = a * a * a;
	a = floor(a * 5.0 + 0.5) / 5.0;          // stepped rings
	ALBEDO = color * a * strength * fade;
}
