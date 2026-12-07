shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

// Single transparent pane: more reflection-like sheen only at grazing angles.
// No screen readback, scene pass or additional texture sampler.
uniform vec4 cool_glass : source_color = vec4(.42,.52,.54,1.0);
uniform vec4 warm_edge : source_color = vec4(.76,.80,.77,1.0);
uniform float sheen_scale : hint_range(0.0, 1.2) = 1.0;
void fragment() {
    float facing = max(.0,min(1.0,abs(dot(normalize(NORMAL),normalize(VIEW)))));
    float grazing = 1.0-facing;
    float sheen = grazing*grazing*grazing;
    float top_fade = smoothstep(.58,1.0,1.0-UV.y);
    ALBEDO = mix(cool_glass.rgb,warm_edge.rgb,sheen*(.45+.37*top_fade));
    ALPHA = .024 + (sheen*.135 + top_fade*sheen*.035) * sheen_scale;
}
