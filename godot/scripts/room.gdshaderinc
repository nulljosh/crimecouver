// building.gdshader's helpers: hashes, the soft box, the room behind a window, and what the glass mirrors.
float h1(float x) { float y = fract(x * 0.1031); y *= y + 33.33; y *= y + y; return fract(y); }
float h2(vec2 p) { vec3 q = fract(p.xyx * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }  // sin-free: sin() hash streaks 30+ km out (Langley)
// Anti-aliased box: 1 inside [a, b], 0 outside, edges softened by the pixel footprint.
float band(float x, float a, float b, float fw) {
	return smoothstep(a - fw, a + fw, x) * (1.0 - smoothstep(b - fw, b + fw, x));
}

// Interior mapping: trace the view ray into a box room behind the glass (no geometry). p is where the ray enters,
// in metres across and up the opening; size is the room's width and height; r is the ray in facade space (z < 0 goes in).
vec3 room(vec3 r, vec2 p, vec2 size, float depth, float rs, float lit, float office, float goods) {
	goods *= step(0.42, h1(rs + 60.0));   // the rest are cafes, salons and offices: bare walls, furniture, art
	vec3 inv = 1.0 / max(abs(r), vec3(1e-4)) * sign(r + vec3(1e-6));
	float tx = ((r.x > 0.0 ? size.x : 0.0) - p.x) * inv.x;
	float ty = ((r.y > 0.0 ? size.y : 0.0) - p.y) * inv.y;
	float tz = -depth * inv.z;
	float t = min(tx, min(ty, tz));
	vec3 hit = vec3(p, 0.0) + r * t;
	vec3 wallc = mix(vec3(0.52, 0.55, 0.58), mix(vec3(0.36, 0.45, 0.5), vec3(0.45, 0.38, 0.42), h1(rs + 2.0)), step(0.6, h1(rs + 1.0)));
	vec3 floorc = mix(vec3(0.2, 0.13, 0.08), vec3(0.22, 0.23, 0.25), step(0.5, h1(rs + 3.0)) + office);
	vec3 ceilc = vec3(0.5, 0.52, 0.54);
	vec3 c;
	if (tz <= tx && tz <= ty) {
		c = wallc;
		vec2 uv = hit.xy / size;
		float furn = step(uv.y, mix(0.22, 0.38, h1(rs + 4.0))) * step(abs(uv.x - h1(rs + 5.0)), 0.3);  // a sofa, desk or shelf
		c = mix(c, mix(vec3(0.12, 0.13, 0.16), vec3(0.3, 0.16, 0.12), h1(rs + 6.0)), furn);
		float art = step(abs(uv.x - 0.5), 0.12) * step(abs(uv.y - 0.62), 0.1) * step(0.5, h1(rs + 7.0)) * (1.0 - office);
		c = mix(c, vec3(0.6, 0.3, 0.2) * h1(rs + 8.0) + 0.15, art);
		if (goods > 0.5) {  // a shop's back wall: shelves of stock, a counter in front
			vec2 g = vec2(hit.x / 0.42, hit.y / 0.45); float k = h2(floor(g) + rs);
			vec3 stock = mix(mix(vec3(0.34, 0.12, 0.09), vec3(0.08, 0.17, 0.26), step(0.33, k)), mix(vec3(0.42, 0.42, 0.40), vec3(0.12, 0.24, 0.15), step(0.8, k)), step(0.55, k)); stock = mix(vec3(dot(stock, vec3(0.33))), stock, mix(0.12, 0.7, h1(rs + 61.0)));
			float on = step(0.12, fract(g.y)) * step(fract(g.y), 0.25 + 0.65 * h1(k * 91.0)) * step(0.06, fract(g.x)) * step(uv.y, 0.8);
			c = mix(c, mix(wallc * 0.45, stock, on), step(uv.y, 0.82));
		}
	} else if (ty <= tx) {
		c = r.y > 0.0 ? ceilc : floorc;
		if (r.y > 0.0 && office > 0.5) c += step(0.82, fract(hit.x * 0.5)) * step(0.7, fract(hit.z * 0.4)) * 0.5;  // ceiling light panels
	} else {
		c = wallc * 0.85;
		if (goods > 0.5) {  // stock down the side walls too: from the sidewalk that's mostly what you see
			vec2 g = vec2(hit.z / 0.42, hit.y / 0.45); float k = h2(floor(g) + rs + 40.0);
			vec3 stock = mix(mix(vec3(0.34, 0.12, 0.09), vec3(0.08, 0.17, 0.26), step(0.33, k)), mix(vec3(0.42, 0.42, 0.40), vec3(0.12, 0.24, 0.15), step(0.8, k)), step(0.55, k)); stock = mix(vec3(dot(stock, vec3(0.33))), stock, mix(0.12, 0.7, h1(rs + 61.0)));
			float on = step(0.12, fract(g.y)) * step(fract(g.y), 0.25 + 0.65 * h1(k * 91.0)) * step(0.06, fract(g.x));
			c = mix(c, mix(wallc * 0.45, stock, on), step(hit.y / size.y, 0.66) * step(0.6, -hit.z));
		}
	}
	float deep = clamp(-hit.z / depth, 0.0, 1.0);
	vec3 light = mix(vec3(1.0, 0.84, 0.62), vec3(0.92, 0.97, 1.0), max(office, goods * 0.6));
	return c * mix(1.0, 0.5, deep) * mix(0.62, 1.1, lit) * mix(vec3(1.0), light, lit);  // daylight reaches unlit rooms too
}

// What a pane mirrors: the sky going up, and below it the uneven roof line of whatever stands across the street.
vec3 mirrored(vec3 r, float soft) {
	float a = atan(r.x, r.z) * 5.0; float i = floor(a); float f = fract(a);
	float roof = mix(h1(i), h1(i + 1.0), smoothstep(0.96 - soft, 1.0, f)) * 0.34 + 0.05;
	vec3 sky = mix(vec3(0.50, 0.58, 0.66), vec3(0.13, 0.25, 0.42), smoothstep(0.0, 0.75, r.y));
	vec3 block = mix(vec3(0.055, 0.065, 0.078), vec3(0.13, 0.14, 0.15), h1(i + 7.0));
	return mix(block, sky, smoothstep(roof - 0.01 - soft, roof + 0.01 + soft, r.y)) * mix(1.0, 0.07, night);
}
