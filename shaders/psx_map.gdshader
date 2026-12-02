shader_type canvas_item;
// City map (scripts/ui/city_map.gd): turns the one-pixel-per-metre "kind"
// image into a small retro map. Used by the round HUD minimap (turns with the
// camera) and the full-screen map (north up). Buildings get a light roof edge
// and a drop shadow to the south-east, longer for tall ones; colours are cut
// to 15 bits with an ordered dither, like the PS1's framebuffer.

uniform sampler2D map_tex : filter_nearest, repeat_disable;
uniform vec2 map_size = vec2(256.0);     // image size in pixels (= metres)
uniform vec2 rect_size = vec2(64.0);     // this control's size in HUD pixels
uniform vec2 center = vec2(0.0);         // map metres shown at the middle
uniform vec2 fwd = vec2(0.0, -1.0);      // map direction that points up the screen
uniform float px_per_m = 1.0;
uniform bool circle = false;
uniform float dim = 1.0;                 // fade the colours (behind a panel)

const vec3 C_VOID = vec3(0.075, 0.08, 0.09);
const vec3 C_WATER = vec3(0.13, 0.21, 0.25);
const vec3 C_DECK = vec3(0.36, 0.3, 0.23);
const vec3 C_LOT = vec3(0.23, 0.23, 0.19);
const vec3 C_PAVING = vec3(0.35, 0.34, 0.31);
const vec3 C_ROAD = vec3(0.56, 0.54, 0.48);
const vec3 C_TREE = vec3(0.2, 0.3, 0.17);
const vec3 C_ROOF = vec3(0.47, 0.37, 0.3);
const vec3 C_ROOF_HI = vec3(0.62, 0.52, 0.42);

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
	return C_ROOF;
}

float bayer4(vec2 p) {
	int x = int(mod(p.x, 4.0));
	int y = int(mod(p.y, 4.0));
	int i = x + y * 4;
	int m[16] = int[](0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5);
	return float(m[i]) / 16.0 - 0.5;
}

void fragment() {
	vec2 px = floor(UV * rect_size) + 0.5;       // whole HUD pixels
	vec2 off = px - rect_size * 0.5;
	if (circle && length(off) > rect_size.x * 0.5 - 0.5) {
		discard;
	}
	vec2 right = vec2(-fwd.y, fwd.x);
	vec2 m = center + (right * off.x - fwd * off.y) / px_per_m;
	vec2 cell = floor(m);
	float k = kind_at(m);
	vec3 col = palette(k);

	if (k > 6.5) {
		// roof: light edge on the north-west, dark on the south-east
		float h = height_at(m);
		col = mix(C_ROOF * 0.85, C_ROOF_HI, clamp(h / 24.0, 0.0, 1.0));
		if (kind_at(cell + vec2(-1.0, 0.0) + 0.5) < 6.5 || kind_at(cell + vec2(0.0, -1.0) + 0.5) < 6.5) {
			col = mix(col, vec3(0.86, 0.8, 0.7), 0.35);
		} else if (kind_at(cell + vec2(1.0, 0.0) + 0.5) < 6.5 || kind_at(cell + vec2(0.0, 1.0) + 0.5) < 6.5) {
			col *= 0.62;
		}
	} else {
		// drop shadow from buildings to the north-west (taller casts further)
		for (int i = 1; i <= 3; i++) {
			vec2 c = cell - vec2(float(i)) + 0.5;
			if (kind_at(c) > 6.5 && height_at(c) > float(i - 1) * 7.0) {
				col *= 0.66;
				break;
			}
		}
		// water: faint ripple lines
		if (k > 0.5 && k < 1.5 && mod(cell.y + floor(cell.x / 6.0) * 2.0, 5.0) < 0.5 && mod(cell.x, 6.0) < 3.0) {
			col += vec3(0.04, 0.06, 0.07);
		}
		// road: centre lines show as slightly lighter pixels every few metres
		if (k > 4.5 && k < 5.5) {
			col *= 0.96 + 0.04 * step(0.5, mod(cell.x + cell.y, 2.0));
		}
	}
	col *= dim;
	// 15-bit colour with a 4x4 ordered dither, in screen pixels
	col = floor(col * 31.0 + bayer4(px) + 0.5) / 31.0;
	COLOR = vec4(col, 1.0);
}
