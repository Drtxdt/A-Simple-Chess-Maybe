shader_type canvas_item;
render_mode unshaded;
uniform bool paper = false;
uniform bool counter = false;
uniform bool title_page = false;
void fragment() {
	float edge = abs(UV.x - .5);
	float sides = smoothstep(counter ? .275 : .255, .446, edge);
	float ends = smoothstep(.364,.504,abs(UV.y-.5));
	float fade = max(sides,ends);
	// Let light fall away sooner behind the labels, leaving the board,
	// the two trays and the hand in a single uninterrupted pool of light.
	float caption = smoothstep(.83,.965,UV.y) * (1.-smoothstep(.24,.475,UV.x));
	float gutter = counter ? smoothstep(.225,.35,edge)*.74 : 0.;
	float title = title_page ? (1.-smoothstep(.12,.435,UV.x))*.79 : 0.;
	float opacity = max(max(fade*(paper?.89:.81),gutter), max(caption*.68,title));
	vec3 ink = counter ? vec3(.018,.033,.051) : vec3(.014,.017,.024);
	COLOR = vec4(paper ? vec3(.963,.938,.858) : ink, opacity);
}
