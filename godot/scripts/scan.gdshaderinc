// Photo-scanned detail (tools/scans.py): our shaders pick a surface's colour, the scan gives it grain, chips and bumps.
// `scans` is 0 where the sheets aren't loaded (the browser, the low preset): then this costs nothing and changes nothing.
uniform sampler2DArray scan_tint : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2DArray scan_bump : repeat_enable, filter_linear_mipmap_anisotropic;
uniform float scans = 0.0;
const float ASPHALT = 0.0, PAVING = 1.0, BRICK = 2.0, CONCRETE = 3.0, GRASS = 4.0, GRAVEL = 5.0;
// Returns the tint to multiply by; `bump` gets the slope (xy) and roughness (z).
vec3 scan(vec2 uv, float layer, out vec3 bump) {
	vec3 t = texture(scan_tint, vec3(uv, layer)).rgb; bump = texture(scan_bump, vec3(uv, layer)).rgb; bump.xy = bump.xy * 2.0 - 1.0;
	return t * t * 4.0;
}
// The same, laid twice at two sizes and angles and mixed by `m`, so you never see it repeat.
vec3 scan2(vec2 uv, float layer, float m, out vec3 bump) {
	vec3 b1, b2; vec3 a = scan(uv, layer, b1); vec3 b = scan(mat2(vec2(0.62, 0.55), vec2(-0.55, 0.62)) * uv + 0.37, layer, b2);
	b2.xy = b2.xy * mat2(vec2(0.75, 0.66), vec2(-0.66, 0.75)); bump = mix(b1, b2, m); return mix(a, b, m);
}
