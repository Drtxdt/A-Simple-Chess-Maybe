shader_type canvas_item;
render_mode unshaded;
uniform bool paper = false;
void fragment(){
	float sides=smoothstep(.269,.455,abs(UV.x-.5));
	float end=smoothstep(.368,.503,abs(UV.y-.5));
	float fade=max(sides,end);
	vec3 col=paper?vec3(.963,.938,.858):vec3(.012,.017,.024);
	COLOR=vec4(col,fade*(paper?.89:.82));
}
