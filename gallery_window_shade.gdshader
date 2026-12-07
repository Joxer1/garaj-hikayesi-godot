shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform float strength : hint_range(0.0, 0.30) = 0.16;

void fragment() {
    // Uses fixed floor UVs: moving meshes and the sun never drive this mask.
    vec2 ground = vec2(UV.x * 12.10, UV.y * 11.25);
    float oblique_z = ground.y + ground.x * 0.62;
    float posts = 1.0 - smoothstep(0.034, 0.125, abs(fract((oblique_z + 0.24) / 1.12) - 0.5) * 1.12);
    float rail = 1.0 - smoothstep(0.045, 0.21, abs(ground.x - 2.15));
    float along_window = smoothstep(0.08, 1.05, ground.y) * (1.0 - smoothstep(8.65, 11.15, ground.y));
    float fade = 1.0 - smoothstep(0.35, 6.15, ground.x);
    ALBEDO = vec3(0.20, 0.22, 0.26);
    ALPHA = max(posts * 0.72, rail * 0.56) * fade * along_window * strength;
}
