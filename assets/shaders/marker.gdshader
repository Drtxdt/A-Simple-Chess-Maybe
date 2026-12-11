shader_type spatial;
render_mode unshaded, cull_disabled;
uniform vec4 color : source_color = vec4(0.7,0.56,0.25,0.7);
uniform bool ring = false;
void fragment(){
	float d = length(UV-vec2(0.5));
	float mask = (1.0-smoothstep(0.43,0.49,d));
	if(ring) mask *= smoothstep(0.31,0.36,d);
	ALBEDO=color.rgb;
	ALPHA=color.a*mask;
}
