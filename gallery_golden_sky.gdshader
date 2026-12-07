shader_type sky;

// Reuse the licensed HDR cloud panorama. The sun follows the same direction
// used by the directional light; nothing here changes from frame to frame.
uniform sampler2D panorama : filter_linear, repeat_enable;
uniform vec3 sun_direction = vec3(-0.89, 0.39, -0.29);
uniform float sun_strength : hint_range(0.0, 1.0) = 0.78;
uniform bool daytime = true;

void sky() {
    vec3 source = texture(panorama, SKY_COORDS).rgb;
    float altitude = max(EYEDIR.y, 0.0);
    float horizon = 1.0 - smoothstep(0.04, 0.60, altitude);
    vec3 dusk = mix(vec3(0.59, 0.69, 0.87), vec3(1.11, 0.55, 0.31), horizon);
    vec3 gold = mix(vec3(0.87, 0.96, 1.04), vec3(1.44, 0.87, 0.48), horizon);
    // Roll off the baked sun/highlights so the directional sun reads clearly.
    source /= (1.0 + max(max(source.r, source.g), source.b) * 0.37);
    float alignment = max(0.0, dot(EYEDIR, sun_direction));
    float disk = smoothstep(0.99983, 0.99996, alignment);
    float haze = pow(alignment, 28.0) * (0.20 + 0.13 * horizon);
    float exposure = daytime ? 0.83 : 0.51;
    COLOR = source * (daytime ? gold : dusk) * exposure
           + vec3(1.0, 0.65, 0.37) * (haze + 2.25 * disk) * sun_strength;
}
