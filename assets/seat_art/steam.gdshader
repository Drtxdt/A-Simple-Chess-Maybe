shader_type spatial;
render_mode blend_mix,unshaded,cull_disabled,depth_draw_never;
instance uniform float age = 0.;
instance uniform float strength = 0.;
instance uniform float phase = 0.;
void fragment() {
	float y=1.-UV.y;
	float drift=.14*sin(y*8.+phase-age*6.)+.063*sin(y*17.+phase*2.1-age*9.);
	float x=abs(UV.x-.5-drift*(.25+.75*y));
	float falloff=(1.-smoothstep(.0,.045+y*.29,x))*(1.-smoothstep(.4,.99,y))*smoothstep(0.,.12,y);
	ALBEDO=vec3(.925,.87,.77);
	ALPHA=falloff*strength*(.22+.135*sin(y*8.-age*6.+phase));
}
