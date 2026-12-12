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
    float cloud=smoothstep(-1.33,.42,wp.y+.52*wash);
    cloud *= .76+.24*smoothstep(.12,.76,noise2d(vec2(wp.x*.15,wp.y*.55)));
    float distance_fade=clamp(.97-layer*.17,.30,.97);
    float grain=noise2d(uv*vec2(2.36,23.53)+dry*.04+wash*.245);
    float strokes=smoothstep(.39,.71,dry)*smoothstep(.41,.67,wash);
    float paint=(.21+.61*wash+.26*dots+.13*dry+.242*strokes)*cloud*distance_fade;
    paint*=.78+.46*grain;
    vec3 paper=vec3(.835,.812,.734);
    vec3 pigment=mix(vec3(.074,.105,.093),vec3(.267,.313,.289),layer/4.);
    if (layer>3.5) {
        // Keep the water and negative space beneath the board quiet.
        vec2 lake=wp.xz;
        float shore=noise2d(lake*.687);
        float mist=smoothstep(-1.61,.63,lake.y+.79*shore);
        float stripe=noise2d(lake*vec2(1.38,33.16)+shore*.313);
        float ripple=smoothstep(.57,.84,stripe)*(1.-smoothstep(.038,.173,fwidth(lake.y)));
        paint=.024+.041*shore+.18*ripple*(.34+.66*mist);
        paint+=.25*smoothstep(.22,.77,shore)*(1.-mist);
        pigment=vec3(.097,.268,.244);
    } else if (layer < -.5) {
        pigment=vec3(.039,.106,.092);
        paint=.33+.367*wash+.137*dry;
    } else if (abs(layer-1.27)<.01) {
        pigment=vec3(.082,.142,.123);
        paint=.272+.38*wash+.11*dry;
    }
    ALBEDO=mix(paper,pigment,clamp(paint,0.,.81))*(.22+.78*smoothstep(.1,.67,ink_blend));
}
