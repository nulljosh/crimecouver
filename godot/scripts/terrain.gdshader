shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled, ambient_light_disabled;
// The real mountains (tools/terrain.py: heights of the whole Lower Mainland, 150 m a pixel). The mesh is a flat grid the
// vertex shader bends into rings round the camera, 2 to 120 km out, lifted by the height map: true size, true place.
// All of it is far past the camera's far plane, so it is drawn at one depth behind the city. The grid's first row is the
// nearest ring and the last the farthest, and the depth falls a hair with distance, so near ridges hide the ones behind.
#include "res://scripts/light.gdshaderinc"
uniform sampler2D heights : filter_linear, repeat_disable;
uniform vec2 uv_at; uniform vec2 uv_per_m;   // map metres to the height map
uniform float k = 1.0;                       // the map's scale (the corridor is half size)
uniform vec3 sun_dir = vec3(0.4, 0.6, 0.3); uniform vec3 sun_col = vec3(1.0); uniform vec3 haze = vec3(0.77, 0.83, 0.89);
uniform float clear_km = 45.0;               // how far you can see today
varying vec2 at; varying float far_m;

vec2 uv_of(vec2 p) { return uv_at + p * uv_per_m; }
void vertex() {
	float r = 2000.0 * pow(60.0, UV.y) * k; float a = UV.x * TAU;
	vec2 mid = MODEL_MATRIX[3].xz; at = mid + vec2(sin(a), cos(a)) * r;
	float base = textureLod(heights, uv_of(mid), 0.0).r; float h = textureLod(heights, uv_of(at), 0.0).r;
	far_m = distance(at, CAMERA_POSITION_WORLD.xz) / k;
	float drop = far_m * far_m / 14.6e6;     // the Earth curves away: 680 m at 100 km
	vec3 w = vec3(at.x, (h - base - drop) * k, at.y);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(w, 1.0); POSITION.z = POSITION.w * mix(CLIP_SPACE_FAR, 1.0, 4e-6 / (1.0 + far_m / 3000.0));  // far is 0 on a computer, -1 in a browser: 0 there painted the mountains over the street
}
float h2(vec2 p) { vec3 q = fract(p.xyx * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float vnoise(vec2 p) {
	vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h2(i), h2(i + vec2(1, 0)), f.x), mix(h2(i + vec2(0, 1)), h2(i + vec2(1, 1)), f.x), f.y);
}
float run(vec2 p, vec2 a, vec2 b) { vec2 d = b - a; return length(p - a - d * clamp(dot(p - a, d) / dot(d, d), 0.0, 1.0)); }
void fragment() {
	vec2 uv = uv_of(at); vec2 px = 1.0 / vec2(textureSize(heights, 0)); vec2 m = px / abs(uv_per_m) / k * 2.0;
	float h = texture(heights, uv).r; vec2 real = at / k;
	float gx = (texture(heights, uv + vec2(px.x, 0.0)).r - texture(heights, uv - vec2(px.x, 0.0)).r) / m.x;
	float gz = (texture(heights, uv + vec2(0.0, px.y)).r - texture(heights, uv - vec2(0.0, px.y)).r) / m.y;
	float n1 = vnoise(real / 210.0), n2 = vnoise(real / 60.0); float near = 1.0 - smoothstep(8000.0, 25000.0, far_m);
	vec3 n = normalize(vec3(-gx + (n1 - 0.5) * 0.35 + (n2 - 0.5) * 0.5 * near, 1.0, -gz + (vnoise(real / 190.0 + 9.0) - 0.5) * 0.35));
	float steep = 1.0 - n.y;
	vec3 c = mix(lin(vec3(0.17, 0.25, 0.20)), lin(vec3(0.25, 0.33, 0.24)), n1 * 0.6 + n2 * 0.4);                    // fir and cedar
	c = mix(c, lin(vec3(0.40, 0.40, 0.40)), smoothstep(0.28, 0.45, steep) * smoothstep(500.0, 1100.0, h));           // bare rock
	float snow = smoothstep(980.0, 1330.0, h + (n1 - 0.5) * 420.0 + (n2 - 0.5) * 160.0 - n.z * 260.0) * (1.0 - 0.75 * smoothstep(0.32, 0.55, steep));
	c = mix(c, vec3(0.80, 0.85, 0.92), snow);
	c = mix(c, lin(vec3(0.30, 0.40, 0.48)), 1.0 - step(2.5, h));                                                     // salt water
	float sun = max(dot(n, sun_dir), 0.0);
	vec3 air = lin(haze);
	c = c * (mix(vec3(dot(sun_col, vec3(0.3, 0.5, 0.2))), sun_col, 0.55) * sun * 0.7 + mix(vec3(0.42), air, 0.5) * mix(0.55, 0.16, night) * (0.6 + 0.4 * n.y));
	c = mix(c, air * mix(1.0, 0.9, night), 1.0 - exp(-far_m / (clear_km * 1000.0)));
	// The ski hills stay lit after dark: the Cut on Grouse, Cypress and Seymour. You steer by them.
	if (night > 0.05) {
		float lit = 0.0;
		vec2 u = uv * vec2(177900.0, 122300.0);   // metres from the height map's north-west corner
		lit = max(lit, 1.0 - smoothstep(60.0, 190.0, run(u, vec2(48651.0, 41200.0), vec2(47889.0, 42201.0))));
		lit = max(lit, 1.0 - smoothstep(60.0, 170.0, run(u, vec2(39647.0, 39365.0), vec2(39357.0, 39976.0))));
		lit = max(lit, 1.0 - smoothstep(50.0, 150.0, run(u, vec2(58527.0, 41811.0), vec2(58164.0, 42757.0))));
		c += vec3(1.0, 0.93, 0.78) * lit * night * 0.55 * exp(-far_m / (clear_km * 1000.0)) * step(300.0, h);
	}
	ALBEDO = c;
}
