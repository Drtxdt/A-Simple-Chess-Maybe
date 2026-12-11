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
// 0 timber, 1 paper/ink, 2 cut stone, 3 cloth, 4 patinated metal.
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
    local_p = VERTEX;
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
    float longgrain = filtered_wave(timber_p.x*91.+timber_p.z*2.1+noise2(timber_p.xz*vec2(3.,.4))*14.);
    float wood = mix(longgrain,endgrain,pow(abs(local_n.y),5.)*carved);
    float pores = smoothstep(.61,.78,noise2(uv*vec2(76.,11.)));
    float surface = .91+.12*patina+grain*(wood-.5)*.17-pores*grain*.055;
    if (material_kind == 2) {
        float cutmarks = filtered_wave(local_p.y*119.+local_p.x*42.+broad*14.);
        surface = .84+.17*patina+.07*cutmarks;
    } else if (material_kind == 3) {
        float warp = filtered_wave(local_p.y*160.);
        float weft = filtered_wave((local_p.x+local_p.z)*149.);
        surface = .87+.10*broad+.075*warp*weft;
    }
    vec2 wave_p = (p-wave_origin)/max(.01,wave_scale);
    float radius = length(wave_p) + (noise2(wave_p*8.)-.5)*.22;
    float t = ink_blend*5.25;
    float reveal = smoothstep(radius-.14,radius+.14,t)*smoothstep(0.,.03,ink_blend);
    reveal = mix(reveal,1.,smoothstep(.72,1.,ink_blend));
    float seam = exp(-abs(t-radius)*12.)*smoothstep(.0,.12,ink_blend)*(1.-smoothstep(.85,1.,ink_blend));
    float fibers = noise2(uv*vec2(17.,109.));
    float feather = noise2(uv*vec2(64.,13.));
    vec3 timber = base_color.rgb*surface;
    vec3 paper = ink_color.rgb*(.92+.055*fibers+.045*broad+.022*feather);
    vec3 bone = ferryman_color.rgb*(.89+.14*patina);
    vec3 hue = mix(mix(timber,paper,reveal),bone,death_blend);
    ALBEDO = hue*(1.-.81*seam);
    // Shape is read by physical bevels; ordinary pieces have no fluorescent outline.
    EMISSION = hue*(reveal*.16+death_blend*.035);
    METALLIC = metallic_amount*(1.-.9*reveal);
    ROUGHNESS = clamp(mix(roughness_amount,.96,reveal)+.075*(patina-.5),.46,1.);
    SPECULAR = material_kind == 4 ? .34 : .2;
}
