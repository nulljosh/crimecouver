shader_type spatial;
// Trunks and limbs: scanned bark (assets/bark.jpg). `shy` hides one the camera is nearly inside of.
#include "res://scripts/light.gdshaderinc"
uniform sampler2D tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float shy = 0.0;
void vertex() { if (shy > 0.0 && distance(CAMERA_POSITION_WORLD.xz, MODEL_MATRIX[3].xz) < shy) VERTEX = vec3(0.0); }
void fragment() {
	vec3 c = toned(lin(texture(tex, UV).rgb) * vec3(0.95, 0.88, 0.80));
	ALBEDO = c; EMISSION = bounced(c, 0.6) * 0.8; ROUGHNESS = 0.95; SPECULAR = 0.15;
}
