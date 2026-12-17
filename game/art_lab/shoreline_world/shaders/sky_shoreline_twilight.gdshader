shader_type sky;

uniform float wind_drift_m = 0.0;
uniform vec3 moon_dir = vec3(-0.21, 0.245, -0.946);
uniform vec3 valley_glow_dir = vec3(0.03, 0.14, 0.990);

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
	return mix(mix(nx00, nx10, f.y), mix(nx01, nx11, f.y), f.z);
}

float fbm3(vec3 p) {
	float v = 0.0;
	float a = 0.52;
	for (int i = 0; i < 5; i++) {
		v += a * vnoise3(p);
		p = vec3(p.x * 1.84 + p.z * 0.72, p.y * 1.92 - p.x * 0.26, -p.x * 0.72 + p.z * 1.84) + vec3(7.3, 19.1, 41.7);
		a *= 0.5;
	}
	return v;
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	float elev = dir.y;
	float lat = asin(clamp(elev, -1.0, 1.0));
	float cos_lat = sqrt(max(0.0, 1.0 - elev * elev));

	vec2 h_norm = (cos_lat > 1e-4) ? normalize(dir.xz) : vec2(0.0, -1.0);
	vec2 v_xz = normalize(valley_glow_dir.xz);
	float valley_align = dot(h_norm, v_xz);
	float seaward_align = max(0.0, -dir.z);

	// Calibrated linear-HDR chiaroscuro dusk corridor (AgX + sRGB lifts linear 0.03 -> ~0.21 sRGB)
	vec3 zenith_col = vec3(0.013, 0.022, 0.056);
	vec3 mid_dome_col = vec3(0.026, 0.036, 0.078);
	vec3 sea_horiz_col = vec3(0.044, 0.064, 0.102);
	vec3 mauve_horiz_col = vec3(0.082, 0.058, 0.092);

	vec3 horiz_col = mix(sea_horiz_col, mauve_horiz_col, 0.44 + 0.56 * smoothstep(-0.2, 0.6, valley_align));
	vec3 sky_col = mix(horiz_col, mid_dome_col, smoothstep(0.0, 0.18, elev));
	sky_col = mix(sky_col, zenith_col, smoothstep(0.16, 0.68, elev));

	// 180 deg Inland mountain canyon twilight amber-rose afterglow (+Z pass above DistantViaduct)
	float pass_band = smoothstep(-0.02, 0.06, elev) * (1.0 - smoothstep(0.11, 0.28, elev));
	float wide_band = smoothstep(-0.05, 0.05, elev) * (1.0 - smoothstep(0.14, 0.38, elev));
	float notch_wide = pow(max(0.0, valley_align * 0.5 + 0.5), 2.4);
	float notch_narrow = pow(max(0.0, valley_align), 4.2);
	float notch_core = pow(max(0.0, valley_align), 11.0);

	vec3 rose_dusk = vec3(0.20, 0.115, 0.145);
	vec3 amber_dusk = vec3(0.46, 0.235, 0.125);
	sky_col = mix(sky_col, rose_dusk, wide_band * notch_wide * 0.54);
	sky_col += amber_dusk * pass_band * (0.40 * notch_narrow + 0.72 * notch_core);

	// 0 deg Seaward horizon subtle dusty mauve mist band
	float sea_band = smoothstep(-0.03, 0.03, elev) * (1.0 - smoothstep(0.05, 0.20, elev));
	sky_col = mix(sky_col, vec3(0.078, 0.064, 0.094), sea_band * seaward_align * 0.38);

	// 0 deg Veiled Warm-Ivory Full Moon & soft atmospheric corona
	vec3 m_dir = normalize(moon_dir);
	float m_cos = dot(dir, m_dir);
	float m_dist = (m_cos > 0.0) ? length(dir - m_dir) : 2.0;

	float lunar_surface = vnoise3(dir * 54.0) * 0.65 + vnoise3(dir * 142.0) * 0.35;
	float moon_disc = 1.0 - smoothstep(0.025, 0.0285, m_dist);
	float moon_tex = mix(0.82, 1.06, lunar_surface);
	float halo_wide = exp(-m_dist * 4.5);
	float halo_inner = exp(-m_dist * 18.0);

	sky_col += vec3(0.12, 0.10, 0.14) * halo_wide + vec3(0.36, 0.25, 0.16) * halo_inner;

	// Seam-free 3D painterly FBM cloud strata driven strictly by external wind_drift_m
	vec3 drift_off = vec3(-wind_drift_m * 0.011, 0.0, wind_drift_m * 0.004);
	vec3 cp = vec3(dir.x * 2.6, lat * 12.5, dir.z * 2.6) + drift_off;
	float warp = fbm3(cp * 0.65 + vec3(3.1, 1.7, 5.4));
	cp.y += (warp - 0.5) * 2.4 + sin(dir.x * 3.8 + dir.z * 2.9 + wind_drift_m * 0.01) * 0.40;

	float n = fbm3(cp) + 0.16 * (fbm3(vec3(cp.x * 2.1, cp.y * 3.1, cp.z * 2.1)) - 0.5);
	float cloud_elev = smoothstep(-0.03, 0.06, elev) * (1.0 - 0.22 * smoothstep(0.45, 0.92, elev));
	float cloud_cov = smoothstep(0.42, 0.72, n) * cloud_elev;
	float cloud_rim = smoothstep(0.43, 0.54, n) * (1.0 - smoothstep(0.54, 0.63, n)) * cloud_elev;

	// Moon veiled softly behind drifting clouds
	sky_col += vec3(0.96, 0.80, 0.56) * moon_disc * moon_tex * (1.0 - cloud_cov * 0.55);

	// Dark indigo-slate cloud mass & dusk-lit undersides catching moon + valley glow
	vec3 cloud_shadow = vec3(0.022, 0.032, 0.070);
	vec3 cloud_lit_base = vec3(0.088, 0.066, 0.096);
	float moon_near = pow(max(0.0, m_cos), 3.6);
	float twi_near = notch_wide * smoothstep(-0.05, 0.04, elev) * (1.0 - smoothstep(0.07, 0.28, elev));
	vec3 cloud_body = mix(cloud_shadow, cloud_lit_base, 0.48 * (1.0 - smoothstep(0.45, 0.72, n)));
	cloud_body = mix(cloud_body, amber_dusk * 0.42, twi_near * 0.55);

	sky_col = mix(sky_col, cloud_body, cloud_cov * 0.86);
	sky_col += vec3(0.38, 0.22, 0.13) * cloud_rim * (0.25 + 0.75 * max(moon_near, twi_near)) * 0.75;

	// Dark slate-indigo horizon mist shelf below elev = 0.012 (never bright grey)
	float below_horiz = 1.0 - smoothstep(-0.08, 0.012, elev);
	sky_col = mix(sky_col, vec3(0.028, 0.044, 0.072), below_horiz * 0.90);

	COLOR = sky_col;
}
