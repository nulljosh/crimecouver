shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, cull_disabled;
// The light a street lamp throws on the ground: one flat square under each lamp, brighter in the middle, only at night.
// On a wet street it tightens and brightens, the way asphalt shines back.
global uniform float night;
global uniform float wet;
void fragment() {
	float d = length(UV - 0.5) * 2.0;                       // 0 under the lamp, 1 at the edge, 15 m out
	float lit = 1.0 / pow(1.0 + d * d * 3.4, 2.0) * (1.0 - smoothstep(0.55, 1.0, d));
	ALBEDO = vec3(1.0, 0.72, 0.42) * lit * mix(0.34, 0.46, wet) * smoothstep(0.25, 0.9, max(night, wet * 0.35));
}
