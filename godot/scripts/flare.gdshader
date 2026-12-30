shader_type canvas_item;
// The camera's lens: sun glare, an anamorphic streak and ghosts, plus a soft vignette. It only adds and darkens
// (premultiplied alpha), never reads the screen, so it runs in the browser too.
render_mode blend_premul_alpha, unshaded;
uniform vec2 sun = vec2(0.5);        // the sun on screen, 0..1
uniform float power = 0.0;           // 0 hidden .. 1 looking right at it
uniform vec3 tint = vec3(1.0, 0.9, 0.75);
uniform float aspect = 1.78;

float disc(vec2 p, vec2 c, float r) { return smoothstep(r, r * 0.6, length(p - c)); }

void fragment() {
	vec2 k = vec2(aspect, 1.0); vec2 p = (UV - 0.5) * k; vec2 s = (sun - 0.5) * k; float d = length(p - s);
	vec3 add = tint * (exp(-d * 9.0) * 0.55 + exp(-d * 2.2) * 0.14);                       // core and veil
	add += tint * exp(-abs(p.y - s.y) * 140.0) * exp(-abs(p.x - s.x) * 1.8) * 0.35;        // streak
	float ray = pow(abs(sin(atan(p.y - s.y, p.x - s.x) * 6.0)), 14.0);
	add += tint * ray * exp(-d * 7.0) * 0.25;
	add += vec3(0.45, 0.75, 1.0) * disc(p, -s * 0.35, 0.045) * 0.10;                        // ghosts, mirrored through the middle
	add += vec3(1.0, 0.6, 0.35) * disc(p, -s * 0.7, 0.085) * 0.07;
	add += vec3(0.6, 1.0, 0.7) * disc(p, s * 0.4, 0.022) * 0.14;
	add += vec3(0.7, 0.5, 1.0) * smoothstep(0.022, 0.0, abs(length(p + s) - 0.17)) * 0.05;
	COLOR = vec4(add * power, smoothstep(0.45, 1.05, length(UV - 0.5) * 1.42) * 0.38);
}
