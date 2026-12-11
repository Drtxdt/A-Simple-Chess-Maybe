shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
global uniform float ink_blend;
uniform float layer = 0.;
varying vec3 wp;
float hash21(vec2 p){
	vec3 q=fract(p.xyx*.1031);
	q+=dot(q,q.yzx+33.33);
	return fract((q.x+q.y)*q.z);
}
float noise2d(vec2 p){
	vec2 u=fract(p),i=floor(p);
	u=u*u*(3.-2.*u);
	return mix(mix(hash21(i),hash21(i+vec2(1,0)),u.x),
		mix(hash21(i+vec2(0,1)),hash21(i+vec2(1)),u.x),u.y);
}
void vertex(){wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}
void fragment(){
	vec2 uv=vec2(wp.x+wp.z*.38,wp.y-.18*wp.x+wp.z*.16);
	float fiber=noise2d(uv*vec2(143.,97.));
	float stain=noise2d(uv*1.6);
	float brush=noise2d(uv*vec2(17.,2.)+stain*4.);
	float fleck=noise2d(uv*vec2(43.,16.)+brush*1.86);
	float pool=noise2d(wp.xz*.57+vec2(0.,.018*TIME));
	float fog=smoothstep(-1.35,1.85,wp.y+.8*pool+.22*stain);
	float depth=(.82-layer*.165)*fog;
	vec3 paper=vec3(.839,.801,.688)*(.96+.08*fiber);
	vec3 pigment=vec3(.048,.094,.086);
	float paint=clamp((.28+.43*brush+.22*stain+.26*fleck)*depth,0.,.94);
	if(layer>3.5){
		paint=.036+pool*.082+.033*noise2d(wp.xz*vec2(1.4,21.));
	}
	ALBEDO=mix(paper,pigment,paint)*(.22+.78*smoothstep(.1,.67,ink_blend));
}
