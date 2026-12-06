shader_type canvas_item;
// City map (scripts/ui/city_map.gd): turns the one-pixel-per-metre "kind"
// image into a flat, dark modern map (the clean UI style). Used by the round HUD minimap (turns with the
// camera) and the full-screen map (north up). Buildings get a light roof edge
// and a soft drop shadow to the south-east, longer for tall ones. Outside the
// city is transparent, and the round minimap fades out at its rim.

uniform sampler2D map_tex : filter_nearest, repeat_disable;
uniform vec2 map_size = vec2(256.0);     // image size in pixels (= metres)
uniform vec2 rect_size = vec2(64.0);     // this control's size in HUD pixels
uniform vec2 center = vec2(0.0);         // map metres shown at the middle
uniform vec2 fwd = vec2(0.0, -1.0);      // map direction that points up the screen
uniform float px_per_m = 1.0;
uniform bool circle = false;
uniform float dim = 1.0;                 // fade the colours (behind a panel)
uniform float alpha = 0.92;

const vec3 C_VOID = vec3(0.055, 0.063, 0.075);
const vec3 C_WATER = vec3(0.094, 0.133, 0.172);
const vec3 C_DECK = vec3(0.2, 0.196, 0.18);
const vec3 C_LOT = vec3(0.118, 0.125, 0.133);
const vec3 C_PAVING = vec3(0.172, 0.18, 0.192);
const vec3 C_ROAD = vec3(0.243, 0.251, 0.267);
const vec3 C_TREE = vec3(0.133, 0.172, 0.141);
const vec3 C_GRASS = vec3(0.118, 0.145, 0.122);
const vec3 C_BIKE = vec3(0.42, 0.17, 0.15);
const vec3 C_ROOF = vec3(0.29, 0.298, 0.314);
const vec3 C_ROOF_HI = vec3(0.42, 0.43, 0.45);

float kind_at(vec2 m) {
	if (m.x < 0.0 || m.y < 0.0 || m.x >= map_size.x || m.y >= map_size.y) {
		return 0.0;
	}
	return floor(texture(map_tex, (floor(m) + 0.5) / map_size).r * 255.0 / 16.0 + 0.5);
}

float height_at(vec2 m) {
	if (m.x < 0.0 || m.y < 0.0 || m.x >= map_size.x || m.y >= map_size.y) {
		return 0.0;
	}
	return texture(map_tex, (floor(m) + 0.5) / map_size).g * 255.0 / 5.0;
}

vec3 palette(float k) {
	if (k < 0.5) return C_VOID;
	if (k < 1.5) return C_WATER;
	if (k < 2.5) return C_DECK;
	if (k < 3.5) return C_LOT;
	if (k < 4.5) return C_PAVING;
	if (k < 5.5) return C_ROAD;
	if (k < 6.5) return C_TREE;
	if (k > 7.5 && k < 8.5) return C_GRASS;
	if (k > 8.5 && k < 9.5) return C_BIKE;
	return C_ROOF;
}

bool is_roof(float k) {
	return k > 6.5 && k < 7.5;
}

float bayer4(vec2 p) {
	int x = int(mod(p.x, 4.0));
	int y = int(mod(p.y, 4.0));
	int i = x + y * 4;
	int m[16] = int[](0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5);
	return float(m[i]) / 16.0 - 0.5;
}

void fragment() {
	vec2 px = UV * rect_size;                    // smooth: drawn at screen resolution
	vec2 off = px - rect_size * 0.5;
	float edge = 1.0;
	if (circle) {
		float r = rect_size.x * 0.5;
		float d = length(off);
		if (d > r) {
			discard;
		}
		edge = clamp((r - d) / (r * 0.16), 0.0, 1.0);
	}
	vec2 right = vec2(-fwd.y, fwd.x);
	vec2 m = center + (right * off.x - fwd * off.y) / px_per_m;
	vec2 cell = floor(m);
	float k = kind_at(m);
	vec3 col = palette(k);
	float a = alpha * edge;
	if (k < 0.5) {
		a *= circle ? 0.6 : 0.0;                 // outside the city: see-through
	}

	if (is_roof(k)) {
		// roof: brighter for taller buildings, a faint light edge on the north-west
		float h = height_at(m);
		col = mix(C_ROOF, C_ROOF_HI, clamp(h / 30.0, 0.0, 1.0));
		if (!is_roof(kind_at(cell + vec2(-1.0, 0.0) + 0.5)) || !is_roof(kind_at(cell + vec2(0.0, -1.0) + 0.5))) {
			col = mix(col, vec3(0.75), 0.12);
		}
	} else {
		// soft drop shadow from buildings to the north-west (taller casts further)
		for (int i = 1; i <= 3; i++) {
			vec2 c = cell - vec2(float(i)) + 0.5;
			if (is_roof(kind_at(c)) && height_at(c) > float(i - 1) * 7.0) {
				col *= 0.55 + 0.1 * float(i);
				break;
			}
		}
	}
	col *= dim;
	COLOR = vec4(col, a);
}
