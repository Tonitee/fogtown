shader_type canvas_item;
// Blurred, darkened copy of the game picture (GameView.texture) behind the
// pause menu and the map: the frozen city stays visible but quiet.

uniform sampler2D game : filter_linear, repeat_disable;
uniform float radius = 3.0;          // in game pixels
uniform float dark = 0.5;
uniform vec3 tint = vec3(0.03, 0.04, 0.055);

void fragment() {
	vec2 texel = 1.0 / vec2(textureSize(game, 0));
	vec3 sum = vec3(0.0);
	float wsum = 0.0;
	for (int x = -3; x <= 3; x++) {
		for (int y = -3; y <= 3; y++) {
			vec2 o = vec2(float(x), float(y));
			float w = exp(-dot(o, o) / 8.0);
			sum += texture(game, UV + o * texel * radius * 0.5).rgb * w;
			wsum += w;
		}
	}
	vec3 col = sum / wsum;
	COLOR = vec4(mix(col, tint, dark), 1.0);
}
