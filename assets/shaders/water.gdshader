shader_type spatial;
render_mode blend_mix, cull_disabled;
uniform vec4 tint : source_color = vec4(0.018,0.035,0.044,1.0);
void fragment(){
	float wave = sin(UV.x*180.0+TIME*0.18)*sin(UV.y*140.0-TIME*0.12);
	ALBEDO = tint.rgb+vec3(wave*0.004);
	METALLIC=0.7;
	ROUGHNESS=0.22;
}
