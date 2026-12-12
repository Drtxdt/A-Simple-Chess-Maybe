shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

// UV.x remains metallic, UV.y remains the Blender finish ID.
// Cut and Contact are independent authored UV2 and RGBA data.
// The bobbin, cut lines and knots stay glued to the local object.
instance uniform vec4 finish_tint = vec4(1.,1.,1.,0.);
instance uniform float pull = 0.;
instance uniform float seam = 0.;
instance uniform float gloved = 0.;
varying vec4 use_mask;

float knot(vec2 p){
    vec3 a = fract(p.xyx * vec3(.113,.172,.139));
    a += dot(a,a.zyx+26.27);
    return fract((a.x+a.z)*a.y);
}
float wash(vec2 p){
    vec2 i = floor(p), b=fract(p);
    b *= b*(3.-2.*b);
    return mix(mix(knot(i),knot(i+vec2(1,0)),b.x),mix(knot(i+vec2(0,1)),knot(i+1.),b.x),b.y);
}
void vertex(){
    use_mask = CUSTOM0;
    if (abs(pull)>.00001){
        // Common seam on x = +/- .137. Keep stamps and held corners rigid.
        float corner = 1. - smoothstep(.002,.063,.137 + sign(pull)*VERTEX.x);
        float along = .5 + VERTEX.z/.424;
        float separation = smoothstep(0.,.37,seam-along);
        float curl = corner * separation;
        VERTEX.x += .067 * curl * pull;
        VERTEX.y += (.026 + .008 * sign(pull)) * abs(pull) * curl;
        NORMAL.x += .47 * curl * sign(pull);
    }
    if(gloved>.0001) VERTEX+=NORMAL*gloved*.0014;
}
void fragment(){
    vec3 n=normalize(NORMAL);
    if(dot(n,VIEW)<0.) n=-n;
    vec3 dye=pow(max(COLOR.rgb,vec3(0.)),vec3(2.2));
    int kind=int(round(UV.y));
    vec2 p=UV2;
    float scale_px=length(fwidth(p));
    float near=1.-smoothstep(.001,.006,scale_px);
    float mid=1.-smoothstep(.004,.018,scale_px);
    float patch=wash(p*12.);
    float salt=(wash(p*vec2(105.,149.))-.5);
    float grain=wash(p*vec2(58.,6.)+vec2(patch*1.82,.0));
    float wear=clamp(use_mask.r*(.78+patch*.48+salt*.43),0.,1.);
    float edge=use_mask.a;
    float rough=COLOR.a;
    float height=0.;
    float shine=.37;
    if(kind==1){
        // Hooked end grain, darker winter cuts, hand-burnished ridges.
        float growth=sin(p.x*197.+patch*6.8+grain*2.+sin(p.y*17.)*.61);
        float cut=smoothstep(.59,.96,growth);
        float stave=(grain-.5)*.338-cut*.107*mid;
        float scratch=near*smoothstep(.73,.97,wash(p*vec2(420.,52.)));
        dye *= (1.+stave*.84+salt*near*.1+wear*.084);
        dye += vec3(.091,.046,.026)*scratch;
        rough+=stave*.28+.075-wear*.19;
        height=(stave+scratch*.18)*.0009;
        shine=.246;
    }else if(kind==4){
        // Alternating weft and warp. Dye survives in the seams.
        vec2 fibre=sin(p*vec2(853.,741.));
        float twill=sin((p.x+p.y)*278.)*near;
        float weave=mix(fibre.x,fibre.y,.5+.5*twill);
        float thread=wash(p*vec2(137.,13.))-.5;
        dye*=1.+(thread*.31+twill*.083+near*weave*.26)*mid+.16*edge+wear*.22+(patch-.5)*.18;
        rough+=.069+.13*weave*near;
        height=.00049*(thread+near*weave*.61)*mid;
        shine=.162;
    }else if(kind==2){
        // Dark, cool oxide remains where the metal is out of reach.
        float rubbed=smoothstep(.17,.56,wear+.26*edge);
        float tarnish=smoothstep(.38,.741,patch+.189*salt)*(.8-.74*rubbed);
        vec2 sweep=vec2(p.x,p.y-.069*p.x);
        float line=wash(sweep*vec2(14.,318.))-.5;
        dye=mix(dye,vec3(.118,.196,.163),tarnish*.6);
        dye*=.817+.253*line*near+.49*rubbed;
        rough=clamp(rough+.21*tarnish-.159*rubbed+.134*line,.224,.751);
        shine=.514;
        height=(line*near+tarnish)*.00029;
    }else if(kind==8){
        // Irregular medullary flecks and stained end-grain.
        float fleck=smoothstep(.74,.881,wash(p*vec2(79.,112.))+.054*grain);
        float vein=smoothstep(.64,.775,grain)*mid;
        dye=mix(dye,vec3(.285,.135,.039),clamp(.19*vein+.51*edge+.24*fleck,0.,.79));
        rough+=.125*vein-.121*wear;
        height=-(vein*.00016+fleck*.00021);
        shine=.29;
    }else if(kind==9){
        float fibre=wash(p*vec2(27.,197.));
        float laid=sin(p.y*437.+sin(p.x*16.));
        float burr=smoothstep(.44,1.,edge+.26*salt+.18*patch);
        dye=mix(dye,vec3(.342,.123,.069),burr*.61);
        dye*=1.+(fibre-.5)*.129+laid*.061*near;
        rough+=.053*salt;
        height=(fibre-.5+burr*.31)*.00032;
        shine=.172;
    }else if(kind==3){
        // Pooled glaze at the edge. The highlight is a reflection.
        dye*=.97+.328*(patch-.5)-.242*edge;
        rough+=.078*wear;
        height=.000071*patch;
        shine=.63;
    }else{
        dye*=1.+(patch-.5)*.281+salt*near*.23;
        height=.000837*salt*mid;
    }
    float flour=clamp(use_mask.g*(.831+.411*salt+.311*patch),0.,1.);
    float ink=clamp(use_mask.b*(.879+.311*salt+.317*patch),0.,1.);
    dye=mix(dye,vec3(.895,.722,.482),flour);
    dye=mix(dye,vec3(.012,.016,.043),ink);
    height+=.000344*flour*(salt+.78);
    vec3 a=dFdx(VERTEX), b=dFdy(VERTEX);
    vec3 i=cross(b,n), j=cross(n,a);
    float determinant=dot(a,i);
    vec3 slope=dFdx(height)*i+dFdy(height)*j;
    NORMAL=normalize(n-sign(determinant)*slope/max(abs(determinant),.0000001));
    ROUGHNESS=clamp(mix(mix(rough,.917,flour),.414,ink)+finish_tint.w,.13,.96);
    if(gloved>.0001){
        float seam_line = step(.936,abs(sin(p.y*121.)));
        vec3 kid = mix(vec3(.009,.013,.024),vec3(.043,.052,.079),grain+seam_line*.39);
        if(kind==2) kid = vec3(.166,.132,.072);
        dye=mix(dye,kid,gloved);
        ROUGHNESS=mix(ROUGHNESS,.669+.061*salt,gloved);
    }
    METALLIC=UV.x;
    SPECULAR=shine;
    ALBEDO=dye*finish_tint.rgb;
    if(kind==5) EMISSION=.97*dye;
}
