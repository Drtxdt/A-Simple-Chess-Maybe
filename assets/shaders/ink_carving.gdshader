shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;

// The coordinates travel with the figurine. A broad diluted wash and a
// narrower split stroke share an edge. No dependence on screen pixels or time.
uniform bool light_piece = true;
uniform bool inlay = false;
uniform bool vermilion = false;
varying vec3 paper;
varying vec3 key_in_view;

float pulp_hash(vec2 cell) {
	vec3 p = fract(cell.xyx * vec3(.1031, .1030, .0973));
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float pulp(vec2 uv) {
	vec2 corner = floor(uv);
	vec2 u = fract(uv);
	u = u*u*(3.0 - 2.0*u);
	float a = mix(pulp_hash(corner), pulp_hash(corner + vec2(1, 0)), u.x);
	float b = mix(pulp_hash(corner + vec2(0, 1)), pulp_hash(corner + vec2(1)), u.x);
	return mix(a, b, u.y);
}

void vertex() {
	paper = VERTEX;
	key_in_view = mat3(VIEW_MATRIX) * normalize(vec3(-0.65, 0.85, 0.36));
}

void fragment() {
	vec3 n = normalize(NORMAL);
	n *= dot(n, VIEW) < 0.0 ? -1.0 : 1.0;
	vec2 point = paper.xz + vec2(0.25, 0.74) * paper.y;
	float pool = pulp(point * 8.0);
	vec2 brush = vec2(point.x + 0.36 * point.y, point.y - 0.36 * point.x);
	brush.y += (pool - 0.5) * 0.052;
	float fade = 1.0 - smoothstep(0.006, 0.021, length(fwidth(brush)));
	float tooth = (pulp(brush * vec2(23., 117.)) - 0.5) * fade;
	float stroke = pulp(brush * vec2(7., 31.)) + 0.55 * tooth;
	float bleeding = smoothstep(0.34, 0.62, stroke + 0.52 * (pool - 0.5));
	float facing = max(0.0, dot(n, VIEW));
	float lit = dot(n, key_in_view) + 0.09 * tooth;
	float tone = 0.19 + 0.34 * smoothstep(-0.49, 0.19, lit)
		+ 0.31 * smoothstep(0.33, 0.62, lit) + 0.34 * (bleeding - 0.5);
	// Interior ridge shadows and a dark contour on the pale side. For black
	// wood leave a pale broken reserve, much as a nearly dry brush would.
	float edge = 1.0 - smoothstep(0.13, 0.45 + 0.11 * tooth, facing);
	float foot = 1.0 - smoothstep(0.002, 0.108, paper.y);
	float tide = 1.0 - smoothstep(0.04, 0.285, paper.y + 0.10 * (pool - 0.5)
		+ 0.052 * tooth + 0.064 * (stroke - 0.5));
	tone = clamp(tone * (1.0 - 0.36 * tide) + 0.049 * tooth, 0.0, 1.0);
	vec3 pigment;
	if (light_piece) {
		pigment = mix(vec3(.049, .089, .082), vec3(1., .96, .82), clamp(tone,0.0,1.0));
		pigment *= 1.0 - 0.55 * foot;
		pigment = mix(pigment, vec3(.011, .022, .021), edge * 0.91);
		if (inlay) pigment = mix(vec3(.005, .010, .012), vec3(.074, .122, .108), tone);
	} else {
		pigment = mix(vec3(.001, .004, .006), vec3(.047, .094, .101), tone*tone*tone);
		pigment *= 1.0 - 0.69 * foot;
		pigment += vec3(.106, .119, .096) * edge * (0.26 + 0.74 * bleeding);
		if (inlay) pigment = mix(vec3(.067, .125, .112), vec3(.729, .735, .644), tone);
	}
	if (vermilion) {
		pigment = mix(vec3(.202, .013, .005), vec3(.927, .132, .028), tone);
	}
	// A vertical dry stroke lifts at the upper cut. Wet ink accumulates
	// against the plinth. The red seal keeps its separate painting.
	if (!vermilion && floor(UV.y) == 2.) {
		vec2 drag = vec2(paper.x + paper.z * .47 + paper.y * .083, fract(UV.y) * 3.861);
		float streak = pulp(drag*vec2(53., 7.) + point.y*.247);
		float dry = smoothstep(.27,.55,paper.y+.142*pool) * smoothstep(.41,.76,streak);
		float wick = smoothstep(.54,.81,stroke) * smoothstep(.43,.79,tide);
		pigment *= 1.-.36*wick + .112*UV.x;
		vec3 reserve = light_piece ? vec3(.981,.896,.724) : vec3(.158,.237,.206);
		if(!inlay) pigment = mix(pigment,reserve,.32*dry*(.21+.79*facing));
	}
	// Small paper fill preserves the ink reserve on unlit faces.
	ALBEDO = pigment * (vermilion ? .36 : .693);
	EMISSION = pigment * (vermilion ? .68 : .246);
	SPECULAR = 0.0;
	ROUGHNESS = 1.0;
}
