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
// Size of the vertex snapping grid in screen pixels (1 = PS1-style whole-pixel
// wobble). Bigger = chunkier.
uniform float snap_pixels = 1.0;
// 1 = a rusty barn-find car (scripts/vehicles/car.gd set_rusty): the paint
// sun-faded and dusty, eaten through in patches of rust that stay put on the
// body (blocky 7 cm cells in model space, the PS1 way), trim and glass dull.
uniform float rust = 0.0;
// Merged city chunks (scripts/world/static_batch.gd): each prop's tint and
// paint come on its vertices (CUSTOM0, CUSTOM1) instead of these uniforms.
uniform bool batched = false;
varying vec3 v_tint;
varying vec3 v_paint;
varying vec3 local_pos;
// Night windows (tools/env/make_glow.py): R = glass (140 sometimes lit, 255
// always lit at night), G/B = offset to the window's centre in pixels + 128.
uniform sampler2D glow_texture : filter_nearest, repeat_disable, hint_default_black;
// 0 by day, 1 at night (scripts/world/day_night.gd), and the share of
// ordinary windows with the light on (fewer in the small hours).
global uniform float night_glow;
global uniform float window_share;
// Car lamps (tools/env/make_lamps.py): R = headlight, G = red tail/brake lamp,
// B = reverse lamp. scripts/vehicles/car.gd sets how bright each burns
// (0 = off; tail 1 = running light, 2.5 = brakes on).
uniform sampler2D lamp_texture : filter_nearest, repeat_disable, hint_default_black;
uniform float head_lamps = 0.0;
uniform float tail_lamps = 0.0;
uniform float reverse_lamps = 0.0;

varying vec3 world_pos;

void vertex() {
	local_pos = VERTEX;
	v_tint = batched ? CUSTOM0.rgb : tint;
	v_paint = batched ? CUSTOM1.rgb : paint;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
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
	vec4 t = texture(albedo_texture, UV);
	vec3 c = t.rgb;
	if (cutout) {
		if (t.a < 0.5) {
			discard;
		}
	} else if (t.a < 0.5) {
		// Paint pixels are neutral grey (150/255 = 0.588; the Compatibility renderer
		// samples it unconverted), so dividing maps base grey to the paint colour.
		c = t.rgb / 0.588 * v_paint;
	}
	if (rust > 0.0) {
		vec3 cell = floor(local_pos / 0.07);
		float n1 = fract(sin(dot(cell, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
		vec3 big = floor(local_pos / 0.28);
		float n2 = fract(sin(dot(big, vec3(39.346, 11.135, 83.155))) * 24634.6345);
		float rot = n2 * 0.65 + n1 * 0.35;
		// lower panels, arches and sills rot first
		rot += clamp(0.55 - local_pos.y, 0.0, 0.55) * 0.6;
		vec3 dust = vec3(0.50, 0.45, 0.38);
		if (t.a < 0.5) {
			vec3 faded = mix(c, vec3(dot(c, vec3(0.33))), 0.55) * 0.9 + vec3(0.06, 0.05, 0.03);
			vec3 rust_col = mix(vec3(0.36, 0.16, 0.07), vec3(0.52, 0.27, 0.11), n1);
			c = rot > 0.62 ? rust_col : mix(faded, dust, 0.28);
		} else {
			c = mix(c * vec3(0.8, 0.7, 0.6), dust * 0.55, 0.35);
			if (rot > 0.8) {
				c = mix(c, vec3(0.38, 0.19, 0.09), 0.6);
			}
		}
		c = mix(t.a < 0.5 ? (t.rgb / 0.588 * v_paint) : t.rgb, c, rust);
	}
	ALBEDO = c * v_tint;

	if (head_lamps + tail_lamps + reverse_lamps > 0.0) {
		vec3 l = texture(lamp_texture, UV).rgb;
		// Flat, unbloomed glow: the lens burns at its own colour, the way the
		// old consoles drew a lit lamp (no halo in the surface itself).
		vec3 e = l.r * head_lamps * vec3(1.0, 0.93, 0.74)
				+ l.g * tail_lamps * vec3(0.95, 0.10, 0.06)
				+ l.b * reverse_lamps * vec3(0.95, 0.95, 0.9);
		// a burning lens shows its light, not the sunlit glass
		ALBEDO *= 1.0 - 0.85 * clamp(l.r * head_lamps + l.g * tail_lamps + l.b * reverse_lamps, 0.0, 1.0);
		EMISSION = e;
	}

	vec4 g = texture(glow_texture, UV);
	if (g.r > 0.1 && night_glow > 0.001) {
		// Find the window's centre in world space, so every window gets its
		// own dice roll: map the pixel offset back through the UV -> world
		// derivatives of this face.
		vec2 off = (floor(g.gb * 255.0 + 0.5) - 128.0) / vec2(textureSize(glow_texture, 0));
		vec3 centre = world_pos;
		vec2 ux = dFdx(UV);
		vec2 uy = dFdy(UV);
		float det = ux.x * uy.y - ux.y * uy.x;
		if (abs(det) > 1e-14) {
			float a = (off.x * uy.y - off.y * uy.x) / det;
			float b = (ux.x * off.y - ux.y * off.x) / det;
			centre += a * dFdx(world_pos) + b * dFdy(world_pos);
		}
		vec3 cell = floor(centre * 0.8 + vec3(0.37, 0.21, 0.43));
		float h = fract(sin(dot(cell, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
		float h2 = fract(h * 91.7);
		float share = window_share + (g.r > 0.9 ? 0.4 : 0.0);
		if (h < share) {
			// mostly warm bulbs, now and then a cold fluorescent or a TV
			vec3 lamp = h2 < 0.8 ? vec3(1.0, 0.7, 0.36) : (h2 < 0.92 ? vec3(0.75, 0.85, 0.9) : vec3(0.45, 0.55, 0.95));
			float bright = 0.75 + 0.5 * fract(h * 37.1);
			ALBEDO *= 1.0 - night_glow * 0.6;
			EMISSION = lamp * bright * night_glow * (0.55 + 0.45 * c.r);
		}
	}
}
