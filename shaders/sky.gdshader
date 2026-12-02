// Overcast sky for the foggy city: a grey-blue gradient that melts into the
// fog at the horizon, with a soft hazy glow where the sun burns through.
shader_type sky;

uniform vec3 zenith : source_color = vec3(0.38, 0.43, 0.50);
uniform vec3 horizon : source_color = vec3(0.52, 0.53, 0.54);
uniform vec3 glow : source_color = vec3(0.95, 0.82, 0.60);
// Size of the hazy halo and of the brighter core around the sun.
uniform float halo = 6.0;
uniform float core = 120.0;

void sky() {
	float up = clamp(EYEDIR.y, 0.0, 1.0);
	vec3 c = mix(horizon, zenith, pow(up, 0.6));
	if (EYEDIR.y < 0.0) {
		c = horizon;
	}
	float d = max(dot(EYEDIR, LIGHT0_DIRECTION), 0.0);
	c += glow * (pow(d, halo) * 0.35 + pow(d, core) * 0.9) * LIGHT0_ENERGY;
	COLOR = c;
}
