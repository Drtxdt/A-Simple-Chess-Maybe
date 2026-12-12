shader_type spatial;
render_mode unshaded,blend_mix,cull_disabled,depth_draw_never;
varying float depth;
void vertex(){
	depth=VERTEX.y;
	VERTEX.x+=.011*sin(depth*45.+.56*TIME)+.012*sin(depth*19.-.75*TIME);
}
void fragment(){
	vec3 c=pow(max(COLOR.rgb,vec3(.0)),vec3(2.2));
	ALBEDO=(c+.026)*vec3(.34,.57,.68);
	ALPHA=(.43+.2*cos(.73*TIME+depth*85.))*(1.-smoothstep(.316,.516,depth));
}
