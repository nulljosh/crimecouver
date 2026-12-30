shader_type spatial;
render_mode cull_disabled;
// Leaves: cards cut from photos of real maple twigs and fir boughs (assets/leaves.webp, tools/leaves.py), built into trees by
// trees.gd. A card is lit as part of the crown's round shape, not as a flat sheet, and lets the sun through from behind.
// UV2.x is how deep in the crown the card sits (0 inside, dark), UV2.y a number of its own. The MultiMesh colour picks the
// tree: r over 0.85 is a cherry in blossom, g the kind of green (or a copper beech, or a maple turning).
#include "res://scripts/light.gdshaderinc"
uniform sampler2D tex : filter_linear_mipmap, repeat_disable;
uniform float fir = 0.0;
varying vec3 vn;
varying vec2 kind;

void vertex() {
	kind = COLOR.rg; vn = NORMAL;
	vec3 w = MODEL_MATRIX[3].xyz;
	float gust = sin(TIME * 1.1 + w.x * 0.21 + w.z * 0.17) * 0.6 + sin(TIME * 2.3 + w.z * 0.4) * 0.25;
	VERTEX.xz += vec2(gust, gust * 0.7) * (fir > 0.5 ? VERTEX.y * 0.006 : 0.05 * max(VERTEX.y + 0.5, 0.0) * 0.5);
	VERTEX.y += sin(TIME * 3.1 + UV2.y * 40.0) * 0.018;   // each spray flutters on its own
}

void fragment() {
	float dist = length(VERTEX);
	const float bayer[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
	ivec2 px = ivec2(FRAGCOORD.xy) % 4;
	if (dist < 5.5 && (bayer[px.y * 4 + px.x] + 0.5) / 16.0 > smoothstep(2.0, 5.5, dist)) discard;  // the car camera passes through crowns
	vec4 t = texture(tex, UV);
	// Small on screen, a card's leaves blur into see-through: put back what the blur took, so far trees stay as full as near ones.
	float lod = max(0.0, 0.5 * log2(max(dot(dFdx(UV), dFdx(UV)), dot(dFdy(UV), dFdy(UV))) * 1048576.0));
	if (t.a * (1.0 + lod * 0.28) < 0.45) discard;
	vec3 c = lin(t.rgb);
	float own = 0.82 + 0.36 * UV2.y;
	if (fir > 0.5) c = mix(vec3(dot(c, vec3(0.3, 0.6, 0.1))), c, 0.55) * vec3(0.50, 0.58, 0.55) * own * (0.75 + kind.y);  // Douglas fir: a dark, greyish green, never lime
	else {
		float l = dot(c, vec3(0.3, 0.6, 0.1));
		vec3 hue = kind.y < 0.25 ? vec3(0.62, 0.72, 0.85) : (kind.y < 0.5 ? vec3(0.78, 0.74, 0.70) : (kind.y < 0.75 ? vec3(0.86, 0.72, 0.62) : (kind.y < 0.9 ? vec3(0.68, 0.76, 0.66) : (fract(kind.x * 9.0) < 0.5 ? vec3(1.0, 0.26, 0.55) : vec3(1.9, 0.62, 0.25)))));
		c = kind.x > 0.94 ? mix(vec3(0.42, 0.24, 0.30), vec3(0.82, 0.68, 0.72), smoothstep(0.02, 0.42, l)) * 0.75 : c * hue;
		c = mix(vec3(dot(c, vec3(0.3, 0.6, 0.1))), c, kind.x > 0.94 ? 1.0 : 0.74) * own * (kind.x > 0.94 ? 1.0 : 0.80);  // the leaves were shot on a light table: greener and brighter than on a street
	}
	c *= mix(0.30, 1.0, UV2.x);
	c = toned(c); ALBEDO = c;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(mat3(MODEL_MATRIX) * vn), 0.0)).xyz);
	EMISSION = bounced(c, 0.5) * 0.7;
	ROUGHNESS = 0.62; SPECULAR = 0.3;
	BACKLIGHT = c * 0.55 * UV2.x;
	AO = mix(0.45, 1.0, UV2.x); AO_LIGHT_AFFECT = 0.25;
}
