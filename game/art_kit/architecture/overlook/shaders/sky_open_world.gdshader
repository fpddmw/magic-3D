shader_type sky;

uniform float drift_m = 0.0;
uniform vec3 twilight_dir = vec3(0.28, 0.04, -0.96);
uniform vec3 moon_dir = vec3(-0.10, 0.25, -0.96);

float hash3(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}

float vnoise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);

	float n000 = hash3(i + vec3(0.0, 0.0, 0.0));
	float n100 = hash3(i + vec3(1.0, 0.0, 0.0));
	float n010 = hash3(i + vec3(0.0, 1.0, 0.0));
	float n110 = hash3(i + vec3(1.0, 1.0, 0.0));
	float n001 = hash3(i + vec3(0.0, 0.0, 1.0));
	float n101 = hash3(i + vec3(1.0, 0.0, 1.0));
	float n011 = hash3(i + vec3(0.0, 1.0, 1.0));
	float n111 = hash3(i + vec3(1.0, 1.0, 1.0));

	float nx00 = mix(n000, n100, f.x);
	float nx10 = mix(n010, n110, f.x);
	float nx01 = mix(n001, n101, f.x);
	float nx11 = mix(n011, n111, f.x);

	float nxy0 = mix(nx00, nx10, f.y);
	float nxy1 = mix(nx01, nx11, f.y);
	return mix(nxy0, nxy1, f.z);
}

float fbm3(vec3 p) {
	float v = 0.0;
	float a = 0.52;
	for (int i = 0; i < 5; i++) {
		v += a * vnoise3(p);
		p = vec3(
			p.x * 1.84 + p.z * 0.72,
			p.y * 1.92 - p.x * 0.26,
			-p.x * 0.72 + p.z * 1.84
		) + vec3(7.3, 19.1, 41.7);
		a *= 0.5;
	}
	return v;
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	float elev = dir.y;
	float lat = asin(clamp(elev, -1.0, 1.0));
	float cos_lat = sqrt(max(0.0, 1.0 - elev * elev));
	float az = (cos_lat > 1e-4) ? atan(dir.x, -dir.z) : 0.0;

	// Seam-free horizontal unit vector on equator, smoothly guarded at poles
	vec2 h_dir = vec2(sin(az), -cos(az)) * cos_lat;
	float h_len = length(h_dir);
	vec2 h_norm = (h_len > 1e-4) ? (h_dir / h_len) : vec2(0.0, -1.0);
	vec2 twi_xz = normalize(twilight_dir.xz);
	float twi_align = dot(h_norm, twi_xz);

	// Base night dome: deep chiaroscuro indigo-teal (#060c14 -> #0f1f30)
	vec3 zenith_col = vec3(0.0235, 0.0471, 0.0784);
	vec3 mid_dome_col = vec3(0.0588, 0.1216, 0.1882);
	vec3 slate_horiz_col = vec3(0.068, 0.115, 0.185);
	vec3 valley_chasm_col = vec3(0.030, 0.054, 0.098);

	vec3 sky_col = mix(slate_horiz_col, mid_dome_col, smoothstep(0.0, 0.24, elev));
	sky_col = mix(sky_col, zenith_col, smoothstep(0.22, 0.88, elev));

	// Narrow warm amber/burnt-gold twilight glow concentrated toward canyon notch (-Z/+X)
	float elev_band = smoothstep(-0.08, 0.015, elev) * (1.0 - smoothstep(0.04, 0.24, elev));
	float wide_elev = smoothstep(-0.12, 0.01, elev) * (1.0 - smoothstep(0.08, 0.36, elev));
	float notch_wide = pow(max(0.0, twi_align * 0.5 + 0.5), 3.0);
	float notch_narrow = pow(max(0.0, twi_align), 5.0);
	float notch_core = pow(max(0.0, twi_align), 14.0);

	vec3 dusk_shoulder = vec3(0.24, 0.145, 0.185);
	sky_col = mix(sky_col, dusk_shoulder, wide_elev * notch_wide * 0.65);

	vec3 amber_glow = vec3(0.96, 0.48, 0.21);
	sky_col += amber_glow * elev_band * (0.42 * notch_narrow + 0.88 * notch_core);

	// Subtle cold circular pinpoint stars in clear upper dome gaps
	vec3 sp = dir * 240.0;
	float sc = hash3(floor(sp));
	float sd = length(fract(sp) - 0.5);
	float star_mask = smoothstep(0.996, 0.9995, sc) * (1.0 - smoothstep(0.08, 0.24, sd)) * smoothstep(0.14, 0.42, elev);

	// Cool silver moon & atmospheric halo
	vec3 m_dir = normalize(moon_dir);
	float m_cos = dot(dir, m_dir);
	float m_dist = (m_cos > 0.0) ? length(dir - m_dir) : 2.0;

	float lunar_paint = vnoise3(dir * 52.0) * 0.65 + vnoise3(dir * 148.0) * 0.35;
	float moon_disc = 1.0 - smoothstep(0.028, 0.032, m_dist);
	float moon_texture = mix(0.76, 1.08, lunar_paint);
	float halo_wide = exp(-m_dist * 6.5) * 0.22;
	float halo_inner = exp(-m_dist * 26.0) * 0.42;

	sky_col += vec3(0.36, 0.50, 0.72) * halo_wide + vec3(0.68, 0.80, 0.98) * halo_inner;

	// Seam-free 3D spherical painterly FBM cloud strata (no pole pinch, no az=+-PI seam)
	vec3 drift_off = vec3(-drift_m * 0.011, 0.0, drift_m * 0.004);
	vec3 cp = vec3(dir.x * 2.8, lat * 13.5, dir.z * 2.8) + drift_off;
	float warp = fbm3(cp * 0.65 + vec3(3.1, 1.7, 5.4));
	cp.y += (warp - 0.5) * 2.5 + sin(dir.x * 4.0 + dir.z * 3.0 + drift_m * 0.01) * 0.42;

	float n = fbm3(cp) + 0.16 * (fbm3(vec3(cp.x * 2.1, cp.y * 3.1, cp.z * 2.1)) - 0.5);
	float cloud_elev = smoothstep(-0.08, 0.06, elev) * (1.0 - 0.25 * smoothstep(0.45, 0.95, elev));
	float cloud_cov = smoothstep(0.42, 0.72, n) * cloud_elev;
	float cloud_rim = smoothstep(0.43, 0.54, n) * (1.0 - smoothstep(0.54, 0.63, n)) * cloud_elev;

	sky_col += vec3(0.78, 0.86, 1.0) * star_mask * (1.0 - cloud_cov) * 0.65;

	// Moon disc softly veiled where thick clouds pass in front
	sky_col += vec3(0.92, 0.96, 1.0) * moon_disc * moon_texture * (1.0 - cloud_cov * 0.70) * 1.10;

	// Cloud body & undersides catching twilight amber + moon silver rim
	vec3 cloud_shadow = vec3(0.024, 0.042, 0.078);
	float twi_cloud_catch = notch_wide * smoothstep(-0.06, 0.02, elev) * (1.0 - smoothstep(0.06, 0.28, elev));
	vec3 cloud_body = mix(cloud_shadow, amber_glow * 0.48, twi_cloud_catch * (1.0 - smoothstep(0.48, 0.72, n)));
	float moon_near = pow(max(0.0, m_cos), 4.5);

	sky_col = mix(sky_col, cloud_body, cloud_cov * 0.88);
	sky_col += amber_glow * cloud_rim * twi_cloud_catch * 0.62;
	sky_col += vec3(0.62, 0.76, 0.96) * cloud_rim * moon_near * 0.68;

	// Smoothly fade below horizon (elev < 0) into deep misty valley indigo (zero seam)
	float below_horiz = 1.0 - smoothstep(-0.26, 0.04, elev);
	sky_col = mix(sky_col, valley_chasm_col, below_horiz);

	COLOR = sky_col;
}
