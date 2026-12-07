shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled;
uniform float intensity : hint_range(0.0,1.0) = 0.54;
void fragment() {
    vec2 p=(UV-vec2(0.5))*2.0;
    float d=dot(p,p);
    ALBEDO=vec3(.033,.022,.015);
    ALPHA=(1.0-smoothstep(.11,1.0,d))*intensity;
}
