shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
global uniform float ink_blend;
uniform float layer = 0.;
varying vec3 wp;
float hash21(vec2 p) {
    vec3 q=fract(p.xyx*.1031);
    q+=dot(q,q.yzx+33.33);
    return fract((q.x+q.y)*q.z);
}
float noise2d(vec2 p) {
    vec2 u=fract(p),i=floor(p);
    u=u*u*(3.-2.*u);
    return mix(mix(hash21(i),hash21(i+vec2(1,0)),u.x),
        mix(hash21(i+vec2(0,1)),hash21(i+vec2(1)),u.x),u.y);
}
void vertex() { wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz; }
void fragment() {
    vec2 uv=vec2(wp.x+wp.z*.28,wp.y-.08*wp.x+wp.z*.13);
    float wash=noise2d(uv*1.3)*.65+noise2d(uv*3.4)*.35;
    float dots=smoothstep(.35,.76,noise2d(uv*vec2(8.1,6.2)+wash));
    float dry=noise2d(uv*vec2(34.,13.));
    // Horizontal banks of cloud interrupt each ridge in world space.
    float cloud=smoothstep(-1.38,.65,wp.y+.52*wash);
    cloud *= .76+.24*smoothstep(.12,.76,noise2d(vec2(wp.x*.15,wp.y*.55)));
    float distance_fade=clamp(.97-layer*.17,.30,.97);
    float paint=(.25+.62*wash+.31*dots+.07*dry)*cloud*distance_fade;
    vec3 paper=vec3(.835,.812,.734);
    vec3 pigment=mix(vec3(.074,.105,.093),vec3(.267,.313,.289),layer/4.);
    if (layer>3.5) {
        // Keep the water and negative space beneath the board quiet.
        paint=.016+.027*noise2d(wp.xz*.43);
    }
    ALBEDO=mix(paper,pigment,clamp(paint,0.,.81))*(.22+.78*smoothstep(.1,.67,ink_blend));
}
