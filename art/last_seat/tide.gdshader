shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;
// Two calm lamp axes, with the original contact ripples still visible through
// the near water. All ornament is below board height.
varying vec3 point;
void vertex(){
	point=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}
void fragment(){
	vec2 p=point.xz;
	float slow=TIME*.074;
	float swell=sin(p.y*24.+sin(7.*p.x)+slow)+.66*sin(p.y*42.-p.x*7.-slow);
	float sheen=smoothstep(.78,1.54,swell);
	float dist=length(p);
	float fade=1.-smoothstep(7.,28.,dist);
	float haze=exp(-abs(p.x)*.34)*smoothstep(1.,9.,-p.y);
	float tail=abs(abs(p.x)-1.76+.065*swell);
	float glow=exp(-tail*6.)*exp(-abs(p.y+1.74)*1.23);
	float ripple=length(vec2(abs(p.x),p.y)-vec2(1.76,-1.74));
	float ring=pow(max(0.,.5+.5*sin(30.*ripple-1.9*slow+.34*swell)),24.)*exp(-ripple*1.55);
	float far_shade=exp(-abs(abs(p.x)-3.21+.03*swell)*3.1)*exp(-abs(p.y+4.5)*1.48);
	vec3 cold=vec3(.26,.68,.89);
	ALBEDO=vec3(.004,.019,.033)+cold*(.039+.059*sheen)*haze+
		cold*(glow*(.029+.44*sheen)+ring*.28+far_shade*(.17*sheen+.012));
	ALPHA=(.26+.49*smoothstep(1.8,6.3,dist)+.14*ring)*fade;
}
