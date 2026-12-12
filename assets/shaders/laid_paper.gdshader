shader_type spatial;
// Short fibres along the mould and a dent where the slip was folded.
varying vec3 sheet;
void vertex() { sheet = VERTEX; }
float fleck(vec2 cell) {
	vec3 p = fract(vec3(cell.xyx)*vec3(.1031,.1030,.0973));
	p += dot(p,p.yzx+33.33);
	return fract((p.x+p.y)*p.z);
}
void fragment() {
	vec2 p = sheet.xz;
	float fold = abs(p.x+.073+.006*p.y);
	float f = fleck(floor(p*vec2(120.,356.)));
	float thread = fleck(floor(p*vec2(33.,186.)));
	float groove = smoothstep(.0,.008,fold);
	vec3 tint = mix(vec3(.61,.373,.153),vec3(.82,.62,.358),.62*f+.38*thread);
	ALBEDO = tint*(.75+.25*groove)*(.98+.02*cos(p.y*502.));
	ROUGHNESS = .88+.11*f;
	SPECULAR = .18;
}
