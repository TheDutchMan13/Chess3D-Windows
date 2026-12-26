float hash31(vec3 p) { p = fract(p * .1031); p += dot(p, p.zyx + 31.32); return fract((p.x + p.y) * p.z); }
float hash21(vec2 p) { return hash31(vec3(p, 7.7)); }
float noise3(vec3 p) {
	vec3 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash31(i), hash31(i + vec3(1,0,0)), f.x), mix(hash31(i + vec3(0,1,0)), hash31(i + vec3(1,1,0)), f.x), f.y),
		mix(mix(hash31(i + vec3(0,0,1)), hash31(i + vec3(1,0,1)), f.x), mix(hash31(i + vec3(0,1,1)), hash31(i + vec3(1,1,1)), f.x), f.y), f.z);
}
float fbm(vec3 p) {
	float a = .5, s = 0.0;
	for (int i = 0; i < 5; i++) { s += a * noise3(p); p = p * 2.03 + 11.7; a *= .5; }
	return s;
}
// Wood with the grain running along y. x = colour mix, y = pores.
vec2 wood(vec3 p, float rings) {
	p.xz += .10 * vec2(noise3(p * vec3(2, .7, 2)), noise3(p * vec3(2, .7, 2) + 9.0));
	float d = length(p.xz) * rings;
	float r = fract(d + .35 * noise3(p * vec3(5, 1.2, 5)));
	float ring = smoothstep(0.0, .75, r) * smoothstep(1.0, .86, r);
	float fade = clamp(1.0 - fwidth(d) * 1.6, 0.0, 1.0);
	ring = mix(.45, ring, fade);
	float fibre = noise3(p * vec3(60, 3, 60));
	float pores = smoothstep(.72, .95, noise3(p * vec3(95, 7, 95)));
	return vec2(clamp(ring * .7 + fibre * .3, 0.0, 1.0), pores);
}
float veins(vec3 p, float sharp) {
	vec3 q = p + 1.5 * vec3(fbm(p * 1.1), fbm(p * 1.1 + 5.2), fbm(p * 1.1 + 9.1));
	float v = 1.0 - abs(2.0 * fbm(q * 1.3 + 3.0) - 1.0);
	return pow(clamp(v, 0.0, 1.0), sharp);
}
