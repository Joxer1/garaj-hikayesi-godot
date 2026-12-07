shader_type sky;

// The light transform points toward the sun on its +Z axis.
uniform vec3 sun_dir = vec3(-0.56, 0.29, -0.78);
uniform bool daytime = true;
uniform float sun_strength : hint_range(0.0, 2.0) = 1.0;
uniform sampler2D cloud_mask : hint_default_black, repeat_enable, filter_linear_mipmap;

void sky() {
	vec3 view = EYEDIR;
	float altitude = max(view.y, 0.0);
	float face_sun = max(dot(view, normalize(sun_dir)), 0.0);
	float sun_energy = clamp(sun_strength, 0.0, 1.3);
	float sky_falloff = sqrt(altitude);
	vec3 top = daytime ? vec3(0.19, 0.42, 0.67) : vec3(0.035, 0.067, 0.15);
	vec3 edge = daytime ? vec3(0.67, 0.69, 0.69) : vec3(0.16, 0.20, 0.31);
	vec3 soil_haze = daytime ? vec3(0.43, 0.39, 0.36) : vec3(0.09, 0.11, 0.16);
	vec3 color = mix(edge, top, sky_falloff);
	color = mix(color, soil_haze, smoothstep(0.0, 0.30, -view.y));

	// Broad scattering remains present even when there is no need to draw a sun disk.
	vec3 warmth = daytime ? vec3(0.34, 0.145, 0.047) : vec3(0.37, 0.13, 0.050);
	float glow = face_sun * face_sun * face_sun;
	float horizon_glow = 1.0 - smoothstep(0.025, 0.60, abs(view.y));
	color += warmth * (glow * horizon_glow * 0.84 + glow * glow * 0.12) * sun_energy;

	if (!AT_CUBEMAP_PASS) {
		// An original, cloud-only density field on a virtual flat layer. This is
		// one texture sample: no march, animated sky, or photographic landscape.
		if (view.y > 0.035) {
			vec2 cloud_uv = view.xz * vec2(0.29, 0.41) / (altitude + 0.14) + vec2(0.08, 0.21);
			float density = texture(cloud_mask, cloud_uv).r;
			float opacity = density * smoothstep(0.035, 0.27, altitude);
			vec3 cloud_shadow = daytime ? vec3(0.63, 0.70, 0.78) : vec3(0.19, 0.25, 0.37);
			vec3 cloud_light = daytime ? vec3(0.94, 0.92, 0.86) : vec3(0.52, 0.41, 0.46);
			vec3 cloud_color = mix(cloud_shadow, cloud_light, clamp(density * 0.59 + glow * 0.45, 0.0, 1.0));
			color = mix(color, cloud_color, opacity * (daytime ? 0.79 : 0.57));
		}

		// Analytic disk and glare; both follow exactly the scene light direction.
		float disk = smoothstep(0.99986, 0.99994, face_sun);
		float halo = smoothstep(0.982, 0.99986, face_sun);
		vec3 sun_tint = daytime ? vec3(1.0, 0.87, 0.64) : vec3(1.0, 0.53, 0.28);
		color += sun_tint * (halo * halo * 0.24 + disk * 0.72) * sun_energy;
	}
	COLOR = color;
}
