shader_type spatial;
global uniform float ink_blend;
uniform vec4 base_color : source_color = vec4(0.2,0.1,0.04,1.0);
uniform vec4 ink_color : source_color = vec4(0.82,0.81,0.73,1.0);
uniform float grain = 1.0;
uniform float metallic_amount = 0.0;
uniform float roughness_amount = 0.60;
varying vec3 world_position;
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f*f*(3.0-2.0*f);
	vec4 n = fract(sin(vec4(dot(i,vec2(127.1,311.7)),dot(i+vec2(1,0),vec2(127.1,311.7)),dot(i+vec2(0,1),vec2(127.1,311.7)),dot(i+vec2(1,1),vec2(127.1,311.7))))*43758.5453);
	return mix(mix(n.x,n.y,f.x),mix(n.z,n.w,f.x),f.y);
}
void vertex(){ world_position = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz; }
void fragment(){
	vec2 p = world_position.xz;
	float grain_lines = sin(p.x*110.0 + noise(p*3.0)*14.0 + p.y*4.0);
	float mottling = noise(p*75.0)*0.15 + noise(p*6.0)*0.12;
	float reveal = smoothstep(length(p-vec2(1.35,1.35))*0.13, length(p-vec2(1.35,1.35))*0.13+0.23, ink_blend*1.7);
	vec3 wood = base_color.rgb*(0.94 + grain_lines*0.065*grain + mottling);
	vec3 paper = ink_color.rgb*(0.89+noise(p*125.0)*0.10+noise(p*12.0)*0.06);
	ALBEDO = mix(wood,paper,reveal);
	ROUGHNESS = mix(roughness_amount,0.94,reveal);
	METALLIC = metallic_amount*(1.0-reveal*0.8);
}
