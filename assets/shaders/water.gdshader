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
    float moon=exp(-abs(p.x+tide*3.)*.56)*exp(-abs(p.y+6.5)*.26);
    float distant=smoothstep(2.7,5.8,length(p));
    float stroke=pow(.5+.5*sin(24.*p.y+1.8*sin(p.x*1.4)+clock*.19),12.);
    float chop=.53+.28*sin(p.y*9.+p.x*8.12+clock*.063)+.19*cos(p.x*17.-clock*.117+p.y*1.42);
    float shimmer=smoothstep(.37,.88,chop)*smoothstep(.32,.92,stroke);
    float rings=abs(sin(14.*length(p-vec2(0.,-.54))-.267*clock+5.*tide));
    float local=smoothstep(.85,.999,rings)*smoothstep(.39,.96,chop)*(1.-distant);
    float delta=(length(p-touch_point)-touch_age*.93)*21.;
    float ring=exp(-delta*delta);
    ring *= exp(-touch_age*1.2)*step(0.,touch_age);
    vec3 light=vec3(.128,.302,.359);
    ALBEDO=vec3(.003,.011,.021)+light*(moon*(.117+.088*stroke+.46*shimmer)*distant+.43*ring+.047*local);
}
