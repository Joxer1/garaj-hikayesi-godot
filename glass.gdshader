shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
void fragment() {
    float edge = pow(1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))), 3.0);
    ALBEDO = mix(vec3(0.32, 0.49, 0.43), vec3(0.88, 0.81, 0.59), edge);
    ALPHA = 0.035 + edge * 0.095;
}
