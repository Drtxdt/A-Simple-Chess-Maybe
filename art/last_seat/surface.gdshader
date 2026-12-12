shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

// Colour is stored as sRGB in the packed Blender vertex attributes. Keeping
// the albedo, finish, metallic and roughness per vertex also keeps joins on
// sleeves and adjoining plates exactly aligned with the carved geometry.
// Independent dye and roughness for individual props cast from the same mould.
instance uniform vec4 finish_tint = vec4(1.,1.,1.,0.);
varying vec3 local;
float fleck(vec2 a) {
	vec3 p=fract(a.xyx*vec3(.1031,.103,.0973));
	p+=dot(p,p.yzx+33.33);
	return fract((p.x+p.y)*p.z);
}
float cloud(vec2 p) {
	vec2 a=floor(p);
	vec2 b=fract(p);
	b=b*b*(3.-2.*b);
	return mix(mix(fleck(a),fleck(a+vec2(1,0)),b.x),mix(fleck(a+vec2(0,1)),fleck(a+1.),b.x),b.y);
}
void vertex() {
	local=VERTEX;
}
void fragment() {
	vec3 n=normalize(NORMAL);
	if(dot(n,VIEW)<0.) n=-n;
	vec3 pigment=pow(max(COLOR.rgb,vec3(0.)),vec3(2.2));
	float roughness=COLOR.a;
	int finish=int(round(UV.y));
	vec2 p=local.xy+local.z*vec2(.59,.83);
	float ortho=length(fwidth(p));
	float tooth=1.-smoothstep(.001,.007,ortho);
	float stain=cloud(p*8.);
	float dust=cloud(p*vec2(119.,122.));
	float stroke=cloud(p*vec2(13.,68.)+stain*1.9);
	float bump=.00012;
	float grit=tooth*(dust-.5);
	float wear=(stroke-.5)*.16;
	if(finish==1) { // Warm carved wood, rubbed lacquer
		float grain=sin(203.*p.y+stain*6.3+stroke*3.);
		wear+=(.047*grain+.28*grit)*tooth;
	} else if(finish==2){ // Scratches across hammered metal
		wear+=grit*.34;
		bump=.0002;
	} else if(finish==3){ // Indigo slate or glazed porcelain
		wear+=(stain-.5)*.21;
	} else if(finish==4){ // Linen weave
		grit+=sin(p.x*720.)*cos(p.y*715.)*.45*tooth;
		wear+=grit*.39;
		bump=.00045;
	} else if(finish==6){ // Flour
		wear+=(stain-.5)*.17+grit*.4;
		bump=.00072;
	} else if(finish==7) { // Ferry stone
		wear+=smoothstep(.4,.9,stroke)*.14+grit*.27;
		bump=.00021;
	}
	// Surface derivatives displace only the shading normal. The texture
	// lives in local coordinates so moving the head cannot slide its grain.
	float relief=(.28*stroke+grit)*bump;
	vec3 s=dFdx(VERTEX),t=dFdy(VERTEX);
	vec3 a=cross(t,n),b=cross(n,s);
	float det=dot(s,a);
	vec3 slope=dFdx(relief)*a+dFdy(relief)*b;
	NORMAL=normalize(n-sign(det)*slope/max(abs(det),.0000001));
	METALLIC=UV.x;
	ROUGHNESS=clamp(roughness+wear*.17+grit*.18+finish_tint.w,.12,.94);
	ALBEDO=pigment*(1.+wear)*finish_tint.rgb;
	float rim=pow(1.-clamp(dot(n,VIEW),.0,1.),4.);
	EMISSION=(finish==5 ? .97 : .044+rim*.134+UV.x*.11)*pigment;
}
