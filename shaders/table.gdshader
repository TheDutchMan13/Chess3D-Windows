shader_type spatial;
#include "common.gdshaderinc"
uniform int style = 0;
uniform vec3 col_a : source_color;
uniform vec3 col_b : source_color;
uniform vec3 far : source_color;
varying vec3 pos;
void vertex() { pos = VERTEX; }
void fragment() {
	float d = length(pos.xz);
	float fade = smoothstep(7.0, 24.0, d);
	vec3 c;
	if (style == 0) {
		float plank = floor(pos.z / 2.2);
		vec3 p = vec3(mod(pos.z, 2.2) * .5 + plank * 3.7, pos.x * .5 + plank * 17.0, .9);
		vec2 w = wood(p, 5.0);
		c = mix(col_a, col_b, .25 + .5 * w.x) * (1.0 - .25 * w.y);
		c *= .5 + .5 * smoothstep(0.0, .03, min(mod(pos.z, 2.2), 2.2 - mod(pos.z, 2.2)));
		ROUGHNESS = .42 + .1 * w.x;
	} else {
		c = mix(col_a, col_b, fbm(pos * .5));
		ROUGHNESS = .16;
	}
	ALBEDO = c * (1.0 - fade);
	EMISSION = far * fade;
	SPECULAR = .5 * (1.0 - fade);
}
