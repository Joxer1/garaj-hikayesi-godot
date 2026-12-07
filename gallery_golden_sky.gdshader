shader_type sky;

// Poly Haven: Kloppenheim 06 (Greg Zaal, CC0). One HDR panorama fetch.
// The photographed sun, not an extra synthetic disk, aligns with the 3D light.
uniform sampler2D panorama : filter_linear_mipmap, repeat_enable;
uniform vec2 sun_uv = vec2(0.80, 0.39444);
uniform float sun_strength : hint_range(0.0, 1.0) = 0.78;
uniform bool daytime = true;

void sky() {
    const vec2 photographed_sun = vec2(0.61304, 0.47412);
    vec2 uv = SKY_COORDS;
    uv.x = fract(uv.x + photographed_sun.x - sun_uv.x);
    // Piecewise altitude remap keeps the horizon horizontal and zenith stable
    // when the game uses a lower lighting angle.
    if (uv.y < 0.5) {
        float above = uv.y * photographed_sun.y / sun_uv.y;
        float below = mix(photographed_sun.y, 0.5, (uv.y - sun_uv.y) / (0.5 - sun_uv.y));
        uv.y = uv.y < sun_uv.y ? above : below;
    }
    vec3 sky_hdr = texture(panorama, uv).rgb;
    // Gentle warm horizon over blue air; keep cloud relief rather than clipping
    // the bright sky to white or coating the entire scene orange.
    float horizon = 1.0 - smoothstep(0.015, 0.58, abs(EYEDIR.y));
    vec3 warm_haze = mix(vec3(1.0), vec3(1.08, 1.005, 0.94), horizon);
    vec3 afterglow = mix(vec3(0.60, 0.68, 0.87), vec3(1.0, 0.68, 0.46), horizon);
    float peak = max(max(sky_hdr.r, sky_hdr.g), sky_hdr.b);
    sky_hdr /= 1.0 + peak * (daytime ? 0.42 : 0.48);
    COLOR = sky_hdr * (daytime ? warm_haze : afterglow)
            * (daytime ? mix(0.49, 0.88, sun_strength) : mix(0.25, 0.57, sun_strength));
}
