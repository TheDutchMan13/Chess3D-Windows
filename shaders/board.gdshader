shader_type spatial;
#include "common.gdshaderinc"
uniform int style = 0; // 0 wood, 1 marble
uniform vec3 light_a : source_color;
uniform vec3 light_b : source_color;
uniform vec3 dark_a : source_color;
uniform vec3 dark_b : source_color;
uniform vec3 glow : source_color;
uniform vec3 dot_col : source_color;
uniform vec3 last_tint : source_color;
uniform int marks[64]; // 1 last move, 2 selected, 4 can move, 8 can capture, 16 check, 32 hover, 64 hint
varying vec3 pos;
void vertex() { pos = VERTEX; }
void fragment() {
	vec2 g = vec2(pos.x + 4.0, 4.0 - pos.z);
	vec2 cell = clamp(floor(g), 0.0, 7.0);
	vec2 f = g - cell - .5;
	bool lit = mod(cell.x + cell.y, 2.0) > .5;
	float h = hash21(cell);
	vec3 c;
	if (style == 0) {
		vec3 p = vec3(pos.x + h * 13.0, pos.z + h * 40.0, .35 + h * .9);
		vec2 w = wood(p.xyz, lit ? 9.0 : 7.0);
		c = lit ? mix(light_a, light_b, w.x) : mix(dark_a, dark_b, w.x);
		c *= 1.0 - .30 * w.y;
		c *= .93 + .14 * h;
		ROUGHNESS = .30 + .18 * w.x;
		SPECULAR = .5;
	} else {
		vec3 p = vec3(pos.x + h * 17.0, h * 9.0, pos.z + h * 23.0);
		float v = veins(p, lit ? 9.0 : 13.0);
		float cloud = fbm(p * 1.4);
		c = lit ? mix(light_a, light_b, clamp(v * .85 + cloud * .35 - .1, 0.0, 1.0)) : mix(dark_a, dark_b, clamp(v * .8 + (cloud - .5) * .12, 0.0, 1.0));
		ROUGHNESS = .07;
		SPECULAR = .6;
	}
	// fine joint between squares
	float e = .5 - max(abs(f.x), abs(f.y));
	float aa = fwidth(g.x) + fwidth(g.y);
	c *= mix(1.0, .45, (1.0 - smoothstep(.004, .010 + aa, e)) * clamp(1.0 - aa * 14.0, .25, 1.0));
	int m = marks[int(cell.y) * 8 + int(cell.x)];
	float r = length(f);
	vec3 em = vec3(0.0);
	if ((m & 1) != 0) { c = mix(c, last_tint, .42); }
	if ((m & 32) != 0) { em += glow * .10; }
	if ((m & 2) != 0) {
		float k = smoothstep(.10, 0.0, e) * .75 + .22;
		c = mix(c, glow, k); em += glow * k * .55;
	}
	if ((m & 4) != 0) {
		float k = 1.0 - smoothstep(.13 - aa, .13 + aa, r);
		float rim = 1.0 - smoothstep(.17 - aa, .17 + aa, r);
		c = mix(mix(c, dot_col * .35, rim * .8), lit ? dot_col : glow, k); em += (lit ? dot_col * .35 : glow * .5) * k;
	}
	if ((m & 8) != 0) {
		float k = 1.0 - smoothstep(.042, .042 + aa, abs(r - .445));
		c = mix(c, lit ? dot_col : glow, k * .95); em += (lit ? dot_col * .4 : glow * .6) * k;
	}
	if ((m & 16) != 0) {
		float k = exp(-r * r * 6.0);
		c = mix(c, vec3(.8, .03, .02), k * .9); em += vec3(.9, .04, .02) * k * .55;
	}
	if ((m & 64) != 0) {
		vec3 green = vec3(.05, .75, .22);
		float k = max(smoothstep(.13, .07, e), .30);
		c = mix(c, green, k); em += green * k * .45;
	}
	ALBEDO = c;
	EMISSION = em;
}
