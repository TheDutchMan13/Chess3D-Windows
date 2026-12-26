shader_type spatial;
render_mode depth_draw_always, cull_back;
// Tinted glass: bends the picture behind it, darkens towards the edges like
// thick glass does, and keeps a little solid colour so pieces stay readable.
uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform vec3 tint : source_color;
uniform vec3 body : source_color;
uniform float milk = .25;
uniform float bend = .09;
uniform float opacity = .9;
uniform float edge = 1.0;
void fragment() {
	vec3 n = normalize(NORMAL);
	float ndv = clamp(dot(n, normalize(VIEW)), 0.0, 1.0);
	float dist = max(-VERTEX.z, .1);
	vec2 off = -n.xy * vec2(1.0, -1.0) * (1.0 - ndv * .55) * bend * 14.0 / dist;
	vec3 behind = vec3(0.0);
	behind.r = textureLod(screen, SCREEN_UV + off * .96, 1.2).r;
	behind.g = textureLod(screen, SCREEN_UV + off, 1.2).g;
	behind.b = textureLod(screen, SCREEN_UV + off * 1.04, 1.2).b;
	float thick = mix(1.0, .35, pow(1.0 - ndv, 1.5)) ;
	vec3 through = behind * mix(vec3(1.0), tint, .55 + .45 * thick) * mix(1.0, .5, pow(1.0 - ndv, 1.6));
	float fres = pow(1.0 - ndv, 4.0);
	ALBEDO = body * milk;
	EMISSION = through * (1.0 - milk) * (1.0 - fres * .7) + body * (.10 * milk + edge * .22 * pow(1.0 - ndv, 2.5));
	ROUGHNESS = .04;
	SPECULAR = .85;
	METALLIC = 0.0;
	ALPHA = opacity;
}
