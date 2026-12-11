shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;
uniform float progress : hint_range(0.0,1.0) = .0;
uniform vec4 color : source_color = vec4(.09,.12,.11,1.);
float grit(vec2 xy) {
	vec3 p=fract(vec3(xy.xyx)*.1031);
	p+=dot(p,p.yzx+33.33);
	return fract((p.x+p.y)*p.z);
}
void fragment(){
	float t=UV.y;
	float spread=.19+.07*sin(5.8*t)+.036*sin(17.*t)-.08*t;
	float fiber=grit(floor(UV*vec2(96.,3.)));
	float dry=grit(floor(UV*vec2(140.,88.)));
	float u=abs(UV.x-.48-.043*sin(t*4.2));
	float trail=1.-smoothstep(spread-.07,spread+.07,u-.07*fiber-.04*dry);
	float advance=1.-smoothstep(progress-.085,progress+.03,t+.07*(.65-fiber));
	float fleck=step(.95,grit(floor(UV*vec2(37.,25.))))*step(.35,dry);
	ALBEDO=color.rgb;
	ALPHA=clamp(trail+fleck*.62,0.,1.)*advance*(.64+.24*dry+.11*fiber)*(1.-smoothstep(.82,1.,progress));
}
