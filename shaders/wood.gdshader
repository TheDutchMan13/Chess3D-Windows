shader_type spatial;
#include "common.gdshaderinc"
uniform vec3 col_a : source_color;
uniform vec3 col_b : source_color;
uniform float rings = 9.0;
uniform float rough = .32;
uniform float coat = .35;
uniform float scale = 1.0;
uniform bool flat_grain = false; // grain runs along the longest world side (frame, table)
varying vec3 pos;
varying vec3 nrm;
void vertex() { pos = VERTEX; nrm = NORMAL; }
void fragment() {
	vec3 p = pos * scale;
	if (flat_grain) {
		if (abs(pos.x) > abs(pos.z)) { p = vec3(p.x - .4, p.z, p.y + .8); } else { p = vec3(p.z + .3, p.x + 20.0, p.y + .7); }
	} else { p.xz += vec2(.17, .06); p.x += p.y * .10; }
	vec2 w = wood(p, rings);
	vec3 c = mix(col_a, col_b, w.x) * (1.0 - .35 * w.y);
	ALBEDO = c;
	ROUGHNESS = rough + .12 * w.x;
	SPECULAR = .5;
	CLEARCOAT = coat;
	CLEARCOAT_ROUGHNESS = .12;
}
