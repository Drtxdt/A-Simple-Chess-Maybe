shader_type spatial;
render_mode cull_disabled, unshaded;
varying vec2 paper;
void vertex() { paper = VERTEX.xz; }
float fleck(vec2 p) {
	vec3 n = fract(vec3(p.xyx) * vec3(.1031,.1030,.0973));
	n += dot(n,n.yzx + 33.33);
	return fract((n.x + n.y) * n.z);
}
float velvet(vec2 p) {
	vec2 i=floor(p), f=fract(p);
	f *= f*(3.-2.*f);
	return mix(mix(fleck(i),fleck(i+vec2(1,0)),f.x),mix(fleck(i+vec2(0,1)),fleck(i+1.),f.x),f.y);
}
void fragment() {
	vec2 p = paper;
	float speckle = .11*(velvet(p*440.)-.5)+.055*(velvet(p*vec2(171.,37.))-.5);
	float stain = .045*velvet(p*9.)+.018*velvet(p*37.);
	float inside = abs(p.x);
	float light = .98 - .31*exp(-inside*9.) - .09*inside - .11*p.y;
	float edge = max(inside/1.87,abs(p.y)/1.04);
	light -= .17*smoothstep(.82,1.03,edge)+.1*smoothstep(.975,1.01,edge);
	vec3 shade = mix(vec3(.51,.338,.193),vec3(.93,.755,.477),clamp(light,0.,1.));
	vec2 stamp = (p-vec2(1.355,.26));
	float ring = length(stamp)+.013*velvet(stamp*59.);
	float trace = 1.-smoothstep(0.,.014,abs(ring-.37));
	ALBEDO = shade*(light+speckle-stain-.072*trace*velvet(p*23.));
}
