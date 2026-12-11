shader_type spatial;
render_mode unshaded, cull_disabled;
varying vec3 wp;
void vertex(){wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}
void fragment(){
	vec2 p=wp.xz;
	float d=length(p-vec2(0.,-3.3));
	float tide=.05*sin(p.x*4.+TIME*.26)+.024*sin(p.y*14.+p.x*6.);
	float moon=exp(-abs(p.x+tide*4.)*.85)*exp(-abs(p.y+5.)*.25);
	float ripple=pow(.5+.5*sin(26.*(d+tide)-TIME*1.2),13.);
	float stroke=pow(.5+.5*sin(46.*p.y+3.*sin(p.x*1.72)+2.1*sin(p.x*12.+TIME*.5)),7.);
	vec3 light=vec3(.17,.38,.44);
	ALBEDO=vec3(.004,.010,.017)+light*(moon*(.29+.52*stroke)+.13*ripple*exp(-.16*d));
}
