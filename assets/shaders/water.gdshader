shader_type spatial;
render_mode unshaded, cull_disabled;
uniform float clock = 0.;
uniform float touch_age = 100.;
uniform vec2 touch_point = vec2(0.,-3.3);
varying vec3 wp;
void vertex() { wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz; }
void fragment() {
    vec2 p=wp.xz;
    float tide=.025*sin(p.x*2.4+clock*.21)+.012*sin(p.y*6.+p.x*3.);
    float moon=exp(-abs(p.x+tide*3.)*.65)*exp(-abs(p.y+6.5)*.26);
    float distant=smoothstep(2.7,5.8,length(p));
    float stroke=pow(.5+.5*sin(24.*p.y+1.8*sin(p.x*1.4)+clock*.19),12.);
    float ring=exp(-pow((length(p-touch_point)-touch_age*.48)*20.,2.));
    ring *= exp(-touch_age*1.2)*step(0.,touch_age);
    vec3 light=vec3(.105,.225,.249);
    ALBEDO=vec3(.004,.010,.015)+light*(moon*(.12+.23*stroke)*distant+.2*ring);
}
