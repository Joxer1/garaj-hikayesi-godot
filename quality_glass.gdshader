shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform vec4 cool_glass : source_color = vec4(.40,.58,.58,1.0);
uniform vec4 amber_rim : source_color = vec4(.83,.68,.48,1.0);
varying vec3 world_pos;
void vertex() {
    world_pos = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
}
void fragment() {
    float f = pow(1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))), 3.0);
    vec2 uv = vec2(world_pos.z+world_pos.x,world_pos.y);
    float grain = sin(uv.x*42.0+sin(uv.y*2.0)*12.0)*sin(uv.y*53.0);
    float subtle = smoothstep(0.3,0.98,grain)*(1.0-smoothstep(.38,1.1,world_pos.y));
    ALBEDO = mix(cool_glass.rgb, amber_rim.rgb, f*.65+subtle*.10);
    ALPHA = .021 + f*.14+subtle*.013;
}
