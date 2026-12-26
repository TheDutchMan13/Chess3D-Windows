shader_type sky;
// A dark room with soft window lights. Mostly seen as reflections.
uniform vec3 low : source_color;
uniform vec3 high : source_color;
uniform vec3 lamp : source_color;
uniform float power = 5.0;
float box(vec3 d, vec3 c, vec3 up, vec2 size) {
	vec3 n = normalize(c), r = normalize(cross(up, n)), u = cross(n, r);
	float k = dot(d, n);
	vec2 p = vec2(dot(d, r), dot(d, u)) / max(k, .001);
	vec2 q = smoothstep(size, size * .82, abs(p));
	return k > 0.0 ? q.x * q.y : 0.0;
}
void sky() {
	vec3 d = EYEDIR;
	vec3 c = mix(low, high, smoothstep(-.1, .7, d.y));
	float b = box(d, vec3(-.8, .75, .5), vec3(0, 1, 0), vec2(.35, .5));
	b += .7 * box(d, vec3(.95, .5, -.35), vec3(0, 1, 0), vec2(.16, .6));
	b += .35 * box(d, vec3(.1, 1.0, -.55), vec3(0, 0, 1), vec2(.7, .16));
	COLOR = c + lamp * b * power;
}
