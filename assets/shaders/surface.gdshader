shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
global uniform float ink_blend;
global uniform float death_blend;
uniform vec4 base_color : source_color;
uniform vec4 ink_color : source_color;
uniform vec4 ferryman_color : source_color;
uniform float grain = .3;
uniform float metallic_amount = .05;
uniform float roughness_amount = .8;
uniform float carved = 0.0;
// Counter reveal travels through existing geometry; it never covers the board.
uniform float archive_reveal = 1.0;
uniform vec3 archive_origin = vec3(0.0,0.13,1.27);
// 0 timber, 1 paper/ink, 2 cut stone, 3 cloth, 4 patinated metal, 5 lamp glass.
uniform int material_kind = 0;
uniform vec2 wave_origin = vec2(1.35,1.35);
uniform float wave_scale = 1.0;
instance uniform vec3 torso_shift = vec3(0.0);
instance uniform float torso_angle = 0.0;
// Animated actors keep their reveal coordinates from the start of the gesture.
// Four vectors avoid matrix instance uniforms, which Godot does not support.
instance uniform bool wave_rest_enabled = false;
instance uniform vec3 wave_rest_origin = vec3(0.0);
instance uniform vec3 wave_rest_x = vec3(1.0,0.0,0.0);
instance uniform vec3 wave_rest_y = vec3(0.0,1.0,0.0);
instance uniform vec3 wave_rest_z = vec3(0.0,0.0,1.0);
varying vec3 world_p;
varying vec3 wave_world_p;
varying vec3 local_p;
varying vec3 local_n;
float hash21(vec2 p) {
    vec3 h = fract(p.xyx*vec3(.1031,.1030,.0973));
    h += dot(h,h.yzx+33.33);
    return fract((h.x+h.y)*h.z);
}
float noise2(vec2 p) {
    vec2 i = floor(p), f = fract(p);
    f = f*f*(3.-2.*f);
    return mix(mix(hash21(i),hash21(i+vec2(1,0)),f.x),
        mix(hash21(i+vec2(0,1)),hash21(i+vec2(1)),f.x),f.y);
}
float filtered_wave(float phase) {
    return .5+.5*sin(phase)*clamp(1.-fwidth(phase)*.32,0.,1.);
}
void vertex() {
    vec3 rest_vertex = VERTEX;
    // Cloth bends above the waist; the hem keeps its weight beside the chair.
    float torso_weight = smoothstep(.42,1.22,VERTEX.y);
    vec3 relative = VERTEX-vec3(0.,.55,0.);
    float ct=cos(torso_angle), st=sin(torso_angle);
    vec3 bent=vec3(relative.x,relative.y*ct-relative.z*st,relative.y*st+relative.z*ct)+vec3(0.,.55,0.)+torso_shift;
    VERTEX=mix(VERTEX,bent,torso_weight);
    float nc=cos(torso_angle*torso_weight), ns=sin(torso_angle*torso_weight);
    NORMAL=normalize(vec3(NORMAL.x,NORMAL.y*nc-NORMAL.z*ns,NORMAL.y*ns+NORMAL.z*nc));
    local_p = rest_vertex;
    local_n = NORMAL;
    world_p = (MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
    wave_world_p = wave_rest_enabled
        ? wave_rest_origin+wave_rest_x*rest_vertex.x+wave_rest_y*rest_vertex.y+wave_rest_z*rest_vertex.z
        : world_p;
}
void fragment() {
    vec2 uv = local_p.xz + vec2(.32,.57)*local_p.y;
    vec2 p = wave_world_p.xz;
    float broad = noise2(uv*5.7);
    float patina = noise2(uv*20.)*.65+noise2(uv*41.)*.35;
    vec3 timber_p = mix(world_p,local_p,carved);
    float endgrain = filtered_wave(length(timber_p.xz+vec2(.027,-.019))*175.+broad*8.);
    vec2 oat = vec2(timber_p.x+.34*timber_p.y,timber_p.z+timber_p.y);
    float longgrain = filtered_wave(oat.x*89.+oat.y*2.2+noise2(oat*vec2(4.,.73))*22.+patina*3.);
    float wood = mix(longgrain,endgrain,pow(abs(local_n.y),5.)*carved);
    float pores = smoothstep(.61,.78,noise2(uv*vec2(76.,11.)));
    float surface = .85+.13*patina+.133*broad+grain*(wood-.5)*.272-pores*grain*.103;
    float facing = max(0.,abs(dot(normalize(NORMAL),VIEW)));
    float worn = smoothstep(.44,.87,patina + .31*max(0.,local_n.y));
    if (material_kind == 2) {
        float cutmarks = filtered_wave(local_p.y*119.+local_p.x*42.+broad*14.);
        surface = .84+.17*patina+.07*cutmarks;
    } else if (material_kind == 3) {
        float warp = filtered_wave(local_p.y*160.);
        float weft = filtered_wave((local_p.x+local_p.z)*149.);
        surface = .84+.13*broad+.116*warp*weft+.075*patina;
    } else if (material_kind == 4) {
        surface = .77+.32*patina+.16*worn;
    } else if (material_kind == 5) {
        surface = .68+.35*patina+.21*broad;
    }
    // retouch.finish writes brush direction and contact in the old OBJ UVs.
    // Zero and the 0..1 image range on other meshes are left untouched.
    int zone = int(floor(UV.y));
    float burnish = 0.;
    float pore = 0.;
    float ox = 0.;
    if(zone>=2 && zone<=8){
        burnish = clamp(UV.x*(.69+.48*patina+.31*broad),0.,1.);
        vec2 cut = vec2(local_p.x+.39*local_p.z,fract(UV.y)*3.861);
        if(zone==4 || zone==8) cut.x=local_p.x+.57*local_p.y;
        float fade = 1.-smoothstep(.003,.016,length(fwidth(cut)));
        float line = noise2(cut*vec2(66.,8.)+vec2(broad*1.09,0.))-.5;
        pore = smoothstep(.23,.49,line)*fade;
        if(zone==5 || zone==6){
            float twill = filtered_wave((cut.x+cut.y)*352.);
            surface *= .921+line*.32+twill*.119+burnish*.181;
        } else if(zone==7 || zone==8){
            ox = smoothstep(.48,.74,broad+.22*line)*(.93-.74*burnish);
            surface *= .82+.31*burnish+.33*line-.26*pore;
        } else {
            float scratch = filtered_wave(cut.x*181.+line*4.);
            surface *= .79+scratch*.179+.282*line+.311*burnish-.103*pore;
        }
    }
    vec2 wave_p = (p-wave_origin)/max(.01,wave_scale);
    float radius = length(wave_p) + (noise2(wave_p*8.)-.5)*.22;
    float t = ink_blend*5.25;
    float reveal = smoothstep(radius-.14,radius+.14,t)*smoothstep(0.,.03,ink_blend);
    reveal = mix(reveal,1.,smoothstep(.72,1.,ink_blend));
    float fibers = noise2(uv*vec2(17.,109.));
    float feather = noise2(uv*vec2(64.,13.));
    float soak = abs(t-radius+(fibers-.5)*.085);
    float seam = (.66*exp(-soak*14.)+.45*exp(-soak*4.)*feather)
        *smoothstep(.0,.12,ink_blend)*(1.-smoothstep(.85,1.,ink_blend));
    vec3 timber = base_color.rgb*surface;
    vec3 paper = ink_color.rgb*(.92+.055*fibers+.045*broad+.022*feather);
    vec3 bone = ferryman_color.rgb*(.89+.14*patina);
    if(zone>=2 && zone<=8){
        bone *= surface;
        if(zone==7 || zone==8){
            vec3 age = material_kind==2 ? vec3(.247,.186,.139) : vec3(.063,.149,.138);
            bone = mix(bone,age,.44*ox);
        }
        if(zone==2 && material_kind==4)
            timber = mix(timber,vec3(.093,.104,.049),.45*(1.-burnish)*patina);
    }
    // Only the last guest animates this uniform. At either endpoint all
    // materials (including the ferry and the old audience) are unchanged.
    float tide = death_blend;
    if (tide>0.0 && tide<1.0) {
        float reach = length(p-vec2(-1.308,-.612))+.055*(broad-.5);
        tide = smoothstep(-.24,.24,death_blend*4.07-.26-reach);
    }
    vec3 hue = mix(mix(timber,paper,reveal),bone,tide);
    float press = 0.;
    if (archive_reveal < .99999) {
        // Two irregular advancing lines, the bleached pressure line and the
        // blue-black edge of the carbon copy. Fixed in the room while held.
        vec3 delta = world_p-archive_origin;
        float d = length(delta*vec3(.74,.83,1.))+.097*(patina-.5)+.047*(feather-.5);
        float front = archive_reveal*5.83-.06;
        float weight = smoothstep(d-.18,d+.12,front);
        float luma = dot(hue,vec3(.2126,.7152,.0722));
        float grain_mark = smoothstep(.16,.88,fibers+.26*feather);
        vec3 carbon_trace = vec3(.013,.037,.064)*(.49+.65*grain_mark)+luma*vec3(.396,.555,.673);
        carbon_trace *= .67+.42*smoothstep(.03,.82,facing);
        hue = mix(carbon_trace,hue,weight);
        press = exp(-abs(front-d+.05)*22.)*(.72+.28*fibers);
        hue *= 1.-.64*exp(-abs(front-d-.037)*24.);
    }
    ALBEDO = hue*(1.-.81*seam);
    // Shape is read by physical bevels; ordinary pieces have no fluorescent outline.
    float glancing = (1.-smoothstep(.08,.62,facing))*(.42+.58*patina);
    float polished = carved*glancing*(1.-reveal);
    vec3 reflection = mix(vec3(.113,.137,.151),vec3(.193,.126,.061),worn);
    EMISSION = hue*(reveal*.16+tide*.035)+polished*reflection*.78;
    EMISSION += vec3(.13,.267,.287)*press;
    if (material_kind == 3) {
        EMISSION += glancing*vec3(.026,.031,.036)*(1.-.61*reveal);
    } else if (material_kind == 4) {
        EMISSION += hue*(.057+.16*glancing)*(1.-reveal);
    } else if (material_kind == 5) {
        EMISSION += hue*(1.07+.13*broad)*(1.-.83*reveal);
    }
    METALLIC = metallic_amount*(1.-.9*reveal);
    ROUGHNESS = clamp(mix(roughness_amount-carved*worn*.31,.96,reveal)+.124*(patina-.5),.39,1.);
    if(zone>=2 && zone<=8){
        // Highlights on carved faces and cloth belong to the light source.
        // Preserve lamps, the ink pass and the inspection counter's paper edge.
        if(material_kind!=5) EMISSION = hue*reveal*.103 + vec3(.13,.267,.287)*press;
        ROUGHNESS = clamp(ROUGHNESS + .129*ox + .071*pore - .132*burnish,.33,.969);
    }
    SPECULAR = material_kind == 4 ? .43 : .19+.128*carved;
}
