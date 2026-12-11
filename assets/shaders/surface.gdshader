shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
global uniform float ink_blend;
global uniform float death_blend;
uniform vec4 base_color : source_color;
uniform vec4 ink_color : source_color;
uniform vec4 ferryman_color : source_color;
uniform float grain = .3;
uniform float metallic_amount = .05;
uniform float roughness_amount = .8;
uniform float carved = 0.0;
varying vec3 world_p;
varying vec3 local_p;
float hash21(vec2 p) {
	vec3 h = fract(p.xyx*vec3(.1031,.1030,.0973));
	h += dot(h,h.yzx+33.33);
	return fract((h.x+h.y)*h.z);
}
float value_noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f*f*(3.-2.*f);
	return mix(mix(hash21(i),hash21(i+vec2(1,0)),f.x),
			mix(hash21(i+vec2(0,1)),hash21(i+vec2(1)),f.x),f.y);
}
void vertex(){
	local_p = VERTEX;
	world_p = (MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}
void fragment(){
	vec2 uv = local_p.xz + vec2(.32,.57)*local_p.y;
	vec2 p = world_p.xz;
	float dry = value_noise(uv*vec2(81.,138.));
	float bark = value_noise(uv*vec2(4.,86.)+2.*value_noise(uv*7.));
	float patina = value_noise(uv*24.)*.7+dry*.3;
	float radius = length(p-vec2(1.35,1.35)) + (value_noise(p*8.)-.5)*.22;
	float t = ink_blend*5.25;
	float reveal = smoothstep(radius-.14,radius+.14,t)*smoothstep(0.,.03,ink_blend);
	reveal = mix(reveal,1.,smoothstep(.72,1.,ink_blend));
	float seam = exp(-abs(t-radius)*12.)*smoothstep(.0,.12,ink_blend)*(1.-smoothstep(.85,1.,ink_blend));
	float fibers = value_noise(p*vec2(14.,184.)+vec2(0.,1.7)*value_noise(p*3.));
	vec3 timber = base_color.rgb*(.84+.24*patina+grain*(bark-.4)*.42);
	vec3 paper = ink_color.rgb*(.8+.15*patina+.15*fibers+.12*value_noise(p*3.));
	vec3 bone = ferryman_color.rgb*(.82+.3*patina+.07*dry);
	float edge = pow(1.-clamp(abs(dot(normalize(NORMAL),normalize(VIEW))),0.,1.),3.);
	vec3 hue = mix(mix(timber,paper,reveal),bone,death_blend);
	ALBEDO = hue*(1.-.85*seam);
	EMISSION = hue*(reveal*.39+death_blend*.17)+carved*edge*mix(vec3(.084,.062,.034),vec3(.04,.16,.20),death_blend);
	METALLIC = metallic_amount*(1.-.86*reveal);
	ROUGHNESS = clamp(mix(roughness_amount,.94,reveal)+.14*(dry-.5),.32,1.);
	SPECULAR = .26;
}
